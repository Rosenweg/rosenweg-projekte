// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../abfrage.dart';
import '../projekte_api.dart';
import 'hinweise.dart';
import 'projekte.dart';

/// Die App nach der Anmeldung. Bereiche, auf dem Handy unten, am Computer links:
///
///  * Projekte: Liste, Projekt mit Uebersicht, Zeitachse, Offerten, Unterlagen
///    und Kommentaren. Wer ein Projekt bearbeiten darf, sieht dazu die
///    Eingaben (die API entscheidet je Projekt).
///  * Meldungen: welche Benachrichtigungen kommen.
///
/// Ohne Push: beim Oeffnen, bei der Rueckkehr in den Vordergrund und alle
/// 5 Minuten fragt die App nach; auf Android/iOS dazu im Hintergrund
/// ([projekteAbfrage]). Auf geteilten Telefonen: lesen und kommentieren.
class Haupt extends StatefulWidget {
  const Haupt({super.key, required this.sitzung, this.speicher, this.hintergrund});
  final RosenwegSitzung sitzung;

  /// Abfrage im Hintergrund beim System anmelden (main.dart); null = nicht.
  final Future<void> Function()? hintergrund;

  /// Fuer Tests; sonst der Speicher der App.
  final AppSpeicher? speicher;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> {
  late final ProjekteApi _api = ProjekteApi(widget.sitzung);

  /// Projekte mit Neuigkeiten seit dem letzten Blick.
  final _neu = ValueNotifier<Set<String>>({});

  /// Projekt, das die Liste gleich oeffnen soll (Benachrichtigung, Link).
  final _oeffnen = ValueNotifier<String?>(null);
  String _bereich = 'Projekte';
  int _runde = 0;
  final _abos = <StreamSubscription<Object>>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.sitzung.rechte.laden().ignore();
      _benachrichtigungen();
    });
    _abos.add(AppVerweise.strom.listen(_verweis));
  }

  Future<AppSpeicher> _speicher() async => widget.speicher ?? await AppSpeicher.app();

  /// Benachrichtigungen einrichten, Abfrage im Hintergrund anmelden, beim
  /// ersten Mal um Erlaubnis fragen; Antippen oeffnet das Projekt.
  Future<void> _benachrichtigungen() async {
    try {
      await Benachrichtigung.einrichten(widget.sitzung.app);
      _abos.add(Benachrichtigung.angetippt.listen(_ziel));
      final z = await Benachrichtigung.startZiel();
      if (z != null) _ziel(z);
      // Auf geteilten Telefonen keine Abfrage im Hintergrund: die Person wechselt
      if (!widget.sitzung.geteiltesTelefon) await widget.hintergrund?.call();
      final sp = await _speicher();
      if (await sp.lesen('erlaubnis-gefragt') != true) {
        await sp.schreiben('erlaubnis-gefragt', true);
        await Benachrichtigung.erlaubnisFragen();
      }
    } catch (e) {
      Protokoll.schreiben('Benachrichtigungen', e);
    }
  }

  /// Ziel einer Benachrichtigung: `projekt/kuerzel`.
  @visibleForTesting
  void oeffneZiel(String ziel) => _ziel(ziel);

  void _ziel(String ziel) {
    final t = ziel.split('/');
    if (t.length >= 2 && t.first == 'projekt' && t[1].isNotEmpty) _projektOeffnen(t[1]);
  }

  /// App-Link: `rosenweg://projekte/kuerzel` (Rosenweg Termine springt hierher zurueck).
  void _verweis(Uri uri) {
    if (uri.scheme == 'rosenweg' && uri.host == 'projekte' && uri.pathSegments.isNotEmpty) {
      _projektOeffnen(uri.pathSegments.first);
    }
  }

  void _projektOeffnen(String slug) {
    if (!mounted) return;
    _oeffnen.value = slug;
    if (_bereich != 'Projekte') {
      setState(() {
        _bereich = 'Projekte';
        _runde++;
      });
    }
  }

  /// Abfrage beim Oeffnen: was ist neu? Meldet es kurz und markiert die Projekte.
  Future<void> _nachfragen() async {
    final sp = await _speicher();
    try {
      final projekte = await _api.projekte();
      // Neu seit dem letzten Blick: anderer Stand oder mehr Kommentare (beim ersten Mal nichts)
      final geaendert = await Neuigkeiten(
        sp,
        'angesehen',
      ).vergleichen({for (final p in projekte) p.slug: '${p.status.wert}|${p.kommentare}'});
      if (geaendert.isNotEmpty) {
        _neu.value = {..._neu.value, ...geaendert};
        if (mounted) {
          zeigeMeldung(
            context,
            geaendert.length == 1
                ? 'Es gibt Neues in einem Projekt.'
                : 'Es gibt Neues in ${geaendert.length} Projekten.',
          );
        }
      }
    } on ApiFehler catch (e) {
      if (e.status != 403) rethrow;
      return;
    }
    // Am Computer gibt es keine Abfrage des Systems: Benachrichtigungen, solange die App laeuft
    if (!HintergrundAbfrage.vomSystem && !widget.sitzung.geteiltesTelefon) {
      await HintergrundAbfrage.einmal(widget.sitzung.app, projekteAbfrage, sitzung: widget.sitzung);
    }
  }

  @override
  void dispose() {
    for (final a in _abos) {
      a.cancel();
    }
    _neu.dispose();
    _oeffnen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sitzung;
    const ziele = ['Projekte', 'Meldungen'];
    return BeimOeffnen(
      pruefen: _nachfragen,
      alle: const Duration(minutes: 5),
      child: RosenwegGeruest(
        key: ValueKey(_runde),
        anfangsZiel: ziele.indexOf(_bereich),
        titel: Text(s.app.name),
        logo: Padding(
          padding: const EdgeInsets.all(10),
          child: FarbLogo(sitzung: s, klein: true),
        ),
        aktionen: [_Menue(sitzung: s)],
        ziele: [
          GeruestZiel(
            titel: 'Projekte',
            symbol: Icons.construction_outlined,
            gewaehltSymbol: Icons.construction,
            seite: (_) => ProjekteSeite(sitzung: s, api: _api, neu: _neu, oeffnen: _oeffnen),
          ),
          GeruestZiel(
            titel: 'Meldungen',
            symbol: Icons.notifications_outlined,
            gewaehltSymbol: Icons.notifications,
            seite: (_) => HinweiseSeite(speicher: widget.speicher),
          ),
        ],
      ),
    );
  }
}

/// Menue oben rechts: Anmeldung (echter Stand, "Nach Updates suchen"),
/// Ueber, Abmelden (nicht auf geteilten Telefonen – dort meldet Rosenweg
/// Geraet ab).
class _Menue extends StatelessWidget {
  const _Menue({required this.sitzung});
  final RosenwegSitzung sitzung;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Mehr',
    onSelected: (w) async {
      switch (w) {
        case 'anmeldung':
          await zeigeAnmeldung(context, sitzung);
        case 'ueber':
          await zeigeUeber(context, sitzung.app);
        case 'abmelden':
          if (await frage(context, 'Abmelden?', 'Danach musst du dich neu anmelden.', ja: 'Abmelden')) {
            await HintergrundAbfrage.abmelden(sitzung.app);
            await sitzung.abmelden();
          }
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: 'anmeldung', child: Text('Anmeldung: ${sitzung.name ?? 'angemeldet'}')),
      PopupMenuItem(value: 'ueber', child: Text('Über ${sitzung.app.name}')),
      if (!sitzung.geteiltesTelefon) const PopupMenuItem(value: 'abmelden', child: Text('Abmelden')),
    ],
  );
}
