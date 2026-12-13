// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../abfrage.dart';
import '../app.dart';
import '../projekte_api.dart';
import 'hinweise.dart';
import 'projekte.dart';

/// Die App nach der Anmeldung:
///
///  * Projekte: Liste, Projekt mit Uebersicht, Zeitachse, Offerten, Unterlagen
///    und Kommentaren. Wer ein Projekt bearbeiten darf, sieht dazu die
///    Eingaben (die API entscheidet je Projekt).
///  * Einstellungen (Konto-Menue der Basis): Meldungen – welche
///    Benachrichtigungen kommen.
///
/// Ohne Push: beim Oeffnen, bei der Rueckkehr in den Vordergrund und alle
/// 5 Minuten fragt die App nach; auf Android/iOS dazu im Hintergrund
/// ([projekteAbfrage]).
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
  final _abos = <StreamSubscription<Object>>[];

  void Function()? _abmeldenAbmelden;

  @override
  void initState() {
    super.initState();
    // Abmelden (Konto-Menue oder Einstellungen): Abfrage im Hintergrund abmelden
    // (nicht in der Vorfuehrung: die echte Anmeldung beim System bleibt)
    if (!vorfuehrungLaeuft) {
      _abmeldenAbmelden = widget.sitzung.vorAbmelden(() => HintergrundAbfrage.abmelden(widget.sitzung.app));
    }
    neueDaten.addListener(_neueDaten);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.sitzung.rechte.laden().ignore();
      _benachrichtigungen();
    });
    _abos.add(AppVerweise.strom.listen(_verweis));
  }

  /// Vorfuehrung: Neuigkeiten und Meldungen nur im Speicher, die echten der Person bleiben.
  late final AppSpeicher? _sp = widget.speicher ?? (vorfuehrungLaeuft ? AppSpeicher.imSpeicher() : null);

  Future<AppSpeicher> _speicher() async => _sp ?? await AppSpeicher.app();

  /// Meldung (FCM oder eigene Verbindung) bei offener App: Liste neu laden, Neues zeigen.
  int _daten = 0;
  void _neueDaten() {
    if (!mounted || vorfuehrungLaeuft) return;
    setState(() => _daten++);
    _nachfragen().catchError((Object e) => Protokoll.schreiben('Neu laden', e));
  }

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
      if (!vorfuehrungLaeuft && await sp.lesen('erlaubnis-gefragt') != true) {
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
    if (!HintergrundAbfrage.vomSystem && !widget.sitzung.geteiltesTelefon && !vorfuehrungLaeuft) {
      await HintergrundAbfrage.einmal(widget.sitzung.app, projekteAbfrage, sitzung: widget.sitzung);
    }
  }

  @override
  void dispose() {
    neueDaten.removeListener(_neueDaten);
    _abmeldenAbmelden?.call();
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
    return BeimOeffnen(
      pruefen: _nachfragen,
      alle: const Duration(minutes: 5),
      child: RosenwegGeruest(
        titel: Text(s.app.name),
        logo: Padding(
          padding: const EdgeInsets.all(10),
          child: FarbLogo(sitzung: s, klein: true),
        ),
        // Konto-Menue der Basis: Einstellungen (Meldungen), Über, Abmelden
        sitzung: s,
        einstellungen: (_) => [HinweiseAbschnitt(speicher: _sp)],
        inhalt: ProjekteSeite(key: ValueKey(_daten), sitzung: s, api: _api, neu: _neu, oeffnen: _oeffnen, speicher: _sp),
      ),
    );
  }
}
