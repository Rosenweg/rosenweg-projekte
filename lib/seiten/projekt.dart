// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import '../daten.dart';
import '../einstellungen.dart';
import '../projekte_api.dart';
import 'bausteine.dart';
import 'dateien.dart';
import 'formulare.dart';

/// Ein Projekt: Uebersicht, Zeitachse, Offerten, Unterlagen, Kommentare.
/// Auf geteilten Telefonen nur lesen und kommentieren (Entscheid P11).
class ProjektSeite extends StatefulWidget {
  const ProjektSeite({super.key, required this.sitzung, required this.api, required this.slug, this.speicher});
  final RosenwegSitzung sitzung;
  final ProjekteApi api;
  final String slug;

  /// Fuer Tests; sonst der Speicher der App.
  final AppSpeicher? speicher;

  @override
  State<ProjektSeite> createState() => _ProjektSeiteState();
}

class _ProjektSeiteState extends State<ProjektSeite> {
  ProjektDetail? _d;
  List<Dokument> _dokumente = const [];
  Object? _fehler;
  bool _laedt = true;
  HinweisEinstellungen? _hinweise;
  AnlegeRechte _rechte = const AnlegeRechte();

  bool get _geteilt => widget.sitzung.geteiltesTelefon;
  bool get _bearbeiten => !_geteilt && (_d?.projekt.darfBearbeiten ?? false);

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<AppSpeicher> _sp() async => widget.speicher ?? await AppSpeicher.app();

  void hinweiseSetzen(HinweisEinstellungen h) => setState(() => _hinweise = h);

  Future<void> _laden() async {
    setState(() => _laedt = _d == null);
    try {
      final d = await widget.api.projekt(widget.slug);
      var doks = _dokumente;
      try {
        doks = await widget.api.dokumente(widget.slug);
      } on ApiFehler catch (e) {
        // aeltere API ohne Dateiliste: die Anhaenge reichen
        Protokoll.schreiben('Dateiliste nicht geladen (${e.status})');
      }
      final h = _hinweise ?? await HinweisEinstellungen.laden(await _sp());
      var r = _rechte;
      if (!_geteilt && d.projekt.darfBearbeiten) r = await widget.api.anlegeRechte();
      if (!mounted) return;
      setState(() {
        _d = d;
        _dokumente = doks;
        _hinweise = h;
        _rechte = r;
        _fehler = null;
        _laedt = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fehler = e;
        _laedt = false;
      });
    }
  }

  Future<void> _aktion(Future<void> Function() tun, {String? gemeldet}) async {
    try {
      await tun();
      if (gemeldet != null && mounted) zeigeMeldung(context, gemeldet);
      await _laden();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _oeffnen(Widget seite) async {
    final r = await Navigator.of(context)
        .push<Object?>(MaterialPageRoute(builder: (_) => seite, fullscreenDialog: true));
    if (r != null) await _laden();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final p = d?.projekt;
    return Scaffold(
      appBar: AppBar(
        title: Text(p?.titel ?? 'Projekt'),
        actions: [if (p != null && !_geteilt) _Menue(zustand: this, projekt: p)],
      ),
      body: SafeArea(
        child: _fehler != null && d == null
            ? FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden)
            : _laedt || d == null
            ? const LadeAnzeige()
            : DefaultTabController(
                length: 5,
                child: Column(
                  children: [
                    TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [
                        const Tab(text: 'Übersicht'),
                        Tab(text: 'Zeitachse (${d.zeitachse.length})'),
                        Tab(text: 'Offerten (${d.kandidaten.length})'),
                        Tab(text: 'Unterlagen (${_dokumente.isNotEmpty ? _dokumente.length : d.anhaenge.length})'),
                        Tab(text: 'Kommentare (${d.kommentare.length})'),
                      ],
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: TabBarView(
                            children: [
                              _Uebersicht(zustand: this, d: d),
                              _Zeitachse(zustand: this, d: d),
                              _Offerten(zustand: this, d: d),
                              _Unterlagen(zustand: this, d: d),
                              _Kommentare(zustand: this, d: d),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Menue oben rechts: bearbeiten, Benachrichtigungen, archivieren, loeschen.
class _Menue extends StatelessWidget {
  const _Menue({required this.zustand, required this.projekt});
  final _ProjektSeiteState zustand;
  final Projekt projekt;

  @override
  Widget build(BuildContext context) {
    final z = zustand;
    final gross = z.widget.sitzung.rechte.stand?.alles ?? false; // Technik/Praesident
    final stumm = z._hinweise?.stumm.contains(projekt.slug) ?? false;
    return PopupMenuButton<String>(
      tooltip: 'Mehr',
      onSelected: (w) async {
        switch (w) {
          case 'bearbeiten':
            await z._oeffnen(ProjektFormular(api: z.widget.api, rechte: z._rechte, projekt: projekt));
          case 'stumm':
            final h = z._hinweise ?? HinweisEinstellungen();
            stumm ? h.stumm.remove(projekt.slug) : h.stumm.add(projekt.slug);
            await h.speichern(await z._sp());
            if (context.mounted) {
              zeigeMeldung(
                context,
                stumm ? 'Meldungen zu diesem Projekt sind wieder an.' : 'Keine Meldungen mehr zu diesem Projekt.',
              );
            }
            z.hinweiseSetzen(h);
          case 'archivieren':
            final an = projekt.status != ProjektStatus.archiviert;
            if (await frage(
              context,
              an ? 'Projekt archivieren?' : 'Projekt zurückholen?',
              an
                  ? 'Es verschwindet aus der Liste „Aktuell“. Du findest es unter „Archiviert“.'
                  : 'Es steht danach wieder auf „Geplant“.',
              ja: an ? 'Archivieren' : 'Zurückholen',
            )) {
              await z._aktion(
                () => z.widget.api.aendern(projekt.slug, status: an ? ProjektStatus.archiviert : ProjektStatus.geplant),
              );
            }
          case 'loeschen':
            if (await loeschenBestaetigen(
              context,
              'Projekt „${projekt.titel}“',
              text:
                  'Zeitachse, Offerten und Kommentare werden endgültig gelöscht, die Dateien im Projektordner bleiben. '
                  'Das Löschen wird protokolliert. Meist reicht „Archivieren“.',
            )) {
              try {
                await z.widget.api.loeschen(projekt.slug);
                if (context.mounted) Navigator.of(context).pop();
              } catch (e) {
                if (context.mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
              }
            }
        }
      },
      itemBuilder: (_) => [
        if (z._bearbeiten) const PopupMenuItem(value: 'bearbeiten', child: Text('Projekt bearbeiten')),
        PopupMenuItem(
          value: 'stumm',
          child: Text(stumm ? 'Meldungen wieder einschalten' : 'Keine Meldungen zu diesem Projekt'),
        ),
        if (z._bearbeiten)
          PopupMenuItem(
            value: 'archivieren',
            child: Text(projekt.status == ProjektStatus.archiviert ? 'Zurückholen' : 'Archivieren'),
          ),
        if (gross) const PopupMenuItem(value: 'loeschen', child: Text('Projekt löschen …')),
      ],
    );
  }
}

// ── Uebersicht ──

class _Uebersicht extends StatelessWidget {
  const _Uebersicht({required this.zustand, required this.d});
  final _ProjektSeiteState zustand;
  final ProjektDetail d;

  @override
  Widget build(BuildContext context) {
    final z = zustand;
    final p = d.projekt;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final warn = p.warnPct ?? 80;
    return RefreshIndicator(
      onRefresh: z._laden,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              StatusSchild(p.status),
              StwegSchild(p.stweg),
              if (p.oeffentlich) const Schild('Öffentlich', Color(0xFF92400E)),
            ],
          ),
          if (p.oeffentlich)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Öffentlich ansehen'),
                onPressed: () async {
                  if (!await imBrowser(oeffentlicheProjektAdresse(p.slug)) && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Der Browser liess sich nicht öffnen.')),
                    );
                  }
                },
              ),
            ),
          const SizedBox(height: 12),
          if (p.beschreibung != null)
            Text(p.beschreibung!, style: t.bodyLarge)
          else
            Text('Keine Beschreibung.', style: t.bodyMedium?.copyWith(color: f.onSurfaceVariant)),
          const SizedBox(height: 20),
          Abschnitt(
            titel: 'Budget und Auslagen',
            symbol: Icons.account_balance_wallet_outlined,
            aktion: z._bearbeiten
                ? TextButton(
                    onPressed: () => z._oeffnen(BudgetFormular(api: z.widget.api, projekt: p)),
                    child: Text(p.budgetChf == null ? 'Budget setzen' : 'Ändern'),
                  )
                : null,
            kind: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BudgetBalken(budget: p.budgetChf, verbraucht: d.auslagen.summe, warnPct: warn),
                const SizedBox(height: 6),
                Text(
                  d.auslagen.anzahl == 0
                      ? 'Noch keine Auslagen zu diesem Projekt.'
                      : '${d.auslagen.anzahl} Auslage${d.auslagen.anzahl == 1 ? '' : 'n'} zu diesem Projekt'
                            '${d.auslagen.nachStatus.isEmpty ? '' : ' (${[for (final e in d.auslagen.nachStatus.entries) '${e.value.anzahl} ${e.key}'].join(', ')})'}.',
                  style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Abschnitt(
            titel: 'Terminumfragen',
            symbol: Icons.how_to_vote_outlined,
            erklaerung: 'Abstimmen und neue Umfragen gibt es auf der Webseite.',
            kind: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () async {
                  if (!await imBrowser('$webBasis/sitzungs-doodle.html?project=${Uri.encodeComponent(p.slug)}') &&
                      context.mounted) {
                    zeigeMeldung(context, 'Der Browser liess sich nicht öffnen.', fehler: true);
                  }
                },
                icon: const Icon(Icons.open_in_new),
                label: const Text('Terminumfragen im Web'),
              ),
            ),
          ),
          if (z._bearbeiten) ...[
            const SizedBox(height: 12),
            Abschnitt(
              titel: 'Öffentlich',
              symbol: Icons.public,
              erklaerung:
                  'Ohne Anmeldung sehen Titel, Beschreibung, Stand, Zeitachse und die Firmennamen der Offerten. '
                  'Beträge, Kontakte, Notizen und Kommentare nie. Dateien nur, wenn du sie einzeln als öffentlich markierst.',
              kind: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Für alle ohne Anmeldung sichtbar'),
                subtitle: p.oeffentlich ? const Text('Aktuell öffentlich') : null,
                value: p.oeffentlich,
                onChanged: (an) async {
                  if (an &&
                      !await frage(
                        context,
                        'Projekt öffentlich schalten?',
                        'Titel, Beschreibung, Stand, Zeitachse und die Firmennamen der Offerten sind dann für alle im Internet sichtbar, '
                            'auch ohne Anmeldung. Dateien bleiben privat, bis du sie einzeln freigibst.',
                        ja: 'Öffentlich schalten',
                        gefaehrlich: true,
                      )) {
                    return;
                  }
                  await z._aktion(
                    () => z.widget.api.oeffentlich(p.slug, an),
                    gemeldet: an ? 'Das Projekt ist jetzt öffentlich.' : 'Das Projekt ist nicht mehr öffentlich.',
                  );
                },
              ),
            ),
          ],
          if (z._geteilt)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Hinweis(
                'Auf einem geteilten Telefon kannst du Projekte lesen und kommentieren. Bearbeiten geht am eigenen Gerät.',
              ),
            ),
        ],
      ),
    );
  }
}

// ── Zeitachse ──

class _Zeitachse extends StatelessWidget {
  const _Zeitachse({required this.zustand, required this.d});
  final _ProjektSeiteState zustand;
  final ProjektDetail d;

  @override
  Widget build(BuildContext context) {
    final z = zustand;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: z._laden,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (z._bearbeiten)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => z._oeffnen(ZeitFormular(api: z.widget.api, slug: d.projekt.slug)),
                icon: const Icon(Icons.add),
                label: const Text('Eintrag hinzufügen'),
              ),
            ),
          if (d.zeitachse.isEmpty) const Leer('Noch keine Einträge in der Zeitachse.', symbol: Icons.timeline),
          for (final e in d.zeitachse)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: e.erledigt,
                      // Teil-Update: nur "erledigt" geht an die API
                      onChanged: z._bearbeiten
                          ? (v) => z._aktion(
                              () => z.widget.api.zeitAendern(d.projekt.slug, e.id, {'erledigt': v ?? false}),
                            )
                          : null,
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: z._bearbeiten
                            ? () => z._oeffnen(ZeitFormular(api: z.widget.api, slug: d.projekt.slug, eintrag: e))
                            : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.titel,
                              style: t.titleSmall?.copyWith(decoration: e.erledigt ? TextDecoration.lineThrough : null),
                            ),
                            Text(
                              [tagText(e.datum), ?e.uhrzeit, ?e.ort].join(' · '),
                              style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                            ),
                            if (e.beschreibung != null)
                              Padding(padding: const EdgeInsets.only(top: 4), child: Text(e.beschreibung!)),
                            if (e.alsTermin)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.event_available_outlined, size: 16, color: f.primary),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Steht in Rosenweg Termine',
                                        style: t.bodySmall?.copyWith(color: f.primary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            DateiChips(
                              anhaenge: d.anhaengeVon('timeline', e.id),
                              dokumente: z._dokumente,
                              api: z.widget.api,
                              sitzung: z.widget.sitzung,
                              slug: d.projekt.slug,
                              bearbeiten: z._bearbeiten,
                              projektOeffentlich: d.projekt.oeffentlich,
                              geaendert: z._laden,
                            ),
                            if (z._bearbeiten)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: DateiAnhaengenKnopf(
                                  api: z.widget.api,
                                  slug: d.projekt.slug,
                                  art: 'timeline',
                                  id: e.id,
                                  geaendert: z._laden,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Offerten ──

class _Offerten extends StatelessWidget {
  const _Offerten({required this.zustand, required this.d});
  final _ProjektSeiteState zustand;
  final ProjektDetail d;

  Future<void> _anrufen(String nr) async {
    try {
      await launchUrl(Uri(scheme: 'tel', path: nr.replaceAll(' ', '')));
    } catch (e) {
      Protokoll.schreiben('Anruf', e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final z = zustand;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: z._laden,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (z._bearbeiten)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => z._oeffnen(KandidatFormular(api: z.widget.api, slug: d.projekt.slug)),
                icon: const Icon(Icons.add),
                label: const Text('Offerte hinzufügen'),
              ),
            ),
          if (d.kandidaten.isEmpty) const Leer('Noch keine Offerten.', symbol: Icons.request_quote_outlined),
          for (final k in d.kandidaten)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: z._bearbeiten
                    ? () => z._oeffnen(KandidatFormular(api: z.widget.api, slug: d.projekt.slug, kandidat: k))
                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(k.name, style: t.titleMedium)),
                          Schild(
                            k.statusText,
                            k.status == 'favorit'
                                ? const Color(0xFF065F46)
                                : (k.status == 'abgelehnt' ? const Color(0xFF991B1B) : f.onSurfaceVariant),
                          ),
                        ],
                      ),
                      if (k.betrag != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(frankenText(k.betrag), style: t.titleSmall),
                        ),
                      if (k.bewertung != null)
                        Row(
                          children: [
                            for (var i = 1; i <= 5; i++)
                              Icon(
                                i <= k.bewertung! ? Icons.star : Icons.star_border,
                                size: 18,
                                color: const Color(0xFFCA8A04),
                              ),
                            const SizedBox(width: 6),
                            Text('${k.bewertung} von 5', style: t.bodySmall),
                          ],
                        ),
                      if (k.details != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(k.details!)),
                      if (k.kontakt != null || k.telefon != null || k.email != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 12,
                            children: [
                              if (k.kontakt != null) Text(k.kontakt!, style: t.bodySmall),
                              if (k.telefon != null)
                                InkWell(
                                  onTap: () => _anrufen(k.telefon!),
                                  child: Text(k.telefon!, style: t.bodySmall?.copyWith(color: f.primary)),
                                ),
                              if (k.email != null) Text(k.email!, style: t.bodySmall),
                            ],
                          ),
                        ),
                      if (k.webseite != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: InkWell(
                            onTap: () =>
                                imBrowser(k.webseite!.startsWith('http') ? k.webseite! : 'https://${k.webseite}'),
                            child: Text(k.webseite!, style: t.bodySmall?.copyWith(color: f.primary)),
                          ),
                        ),
                      if (k.notizen != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('Notiz: ${k.notizen}', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                        ),
                      DateiChips(
                        anhaenge: d.anhaengeVon('kandidaten', k.id),
                        dokumente: z._dokumente,
                        api: z.widget.api,
                        sitzung: z.widget.sitzung,
                        slug: d.projekt.slug,
                        bearbeiten: z._bearbeiten,
                        projektOeffentlich: d.projekt.oeffentlich,
                        geaendert: z._laden,
                      ),
                      if (z._bearbeiten)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: DateiAnhaengenKnopf(
                            api: z.widget.api,
                            slug: d.projekt.slug,
                            art: 'kandidaten',
                            id: k.id,
                            geaendert: z._laden,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Unterlagen ──

class _Unterlagen extends StatelessWidget {
  const _Unterlagen({required this.zustand, required this.d});
  final _ProjektSeiteState zustand;
  final ProjektDetail d;

  @override
  Widget build(BuildContext context) {
    final z = zustand;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    // Dateien des Projektordners (ohne die, die schon an Eintraegen haengen)
    final angehaengt = {for (final a in d.anhaenge) a.pfad};
    final lose = [
      for (final x in z._dokumente)
        if (x.ordner.isEmpty && !angehaengt.contains(x.pfad)) x,
    ];
    final ohneListe = z._dokumente.isEmpty ? d.anhaenge : const <Anhang>[];
    return RefreshIndicator(
      onRefresh: z._laden,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (z._bearbeiten)
            Align(
              alignment: Alignment.centerLeft,
              child: DateiAnhaengenKnopf(
                api: z.widget.api,
                slug: d.projekt.slug,
                geaendert: z._laden,
                text: 'Datei zum Projekt hinzufügen',
                gefuellt: true,
              ),
            ),
          if (z._geteilt)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Hinweis('Auf einem geteilten Telefon öffnest du Dateien in Rosenweg Unterlagen.'),
            ),
          if (z._dokumente.isEmpty && d.anhaenge.isEmpty)
            const Leer('Noch keine Dateien.', symbol: Icons.folder_open_outlined),
          if (lose.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text('Im Projektordner', style: t.titleSmall),
            ),
          for (final x in lose)
            DateiKachel(
              name: x.name,
              pfad: x.pfad,
              groesse: x.groesse,
              kennung: x.kennung,
              api: z.widget.api,
              sitzung: z.widget.sitzung,
              slug: d.projekt.slug,
              bearbeiten: z._bearbeiten,
              geaendert: z._laden,
            ),
          if (d.anhaenge.isNotEmpty && z._dokumente.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text('An Einträgen und Offerten', style: t.titleSmall),
            ),
            for (final a in d.anhaenge)
              DateiKachel(
                name: a.name,
                pfad: a.pfad,
                kennung: a.kennung ?? _kennungVon(z._dokumente, a.pfad),
                untertitel: a.zielArt == 'timeline'
                    ? 'Zeitachse: ${d.zeitachse.where((e) => e.id == a.zielId).map((e) => e.titel).firstOrNull ?? '–'}'
                    : 'Offerte: ${d.kandidaten.where((k) => k.id == a.zielId).map((k) => k.name).firstOrNull ?? '–'}',
                oeffentlich: a.oeffentlich,
                anhangId: a.id,
                projektOeffentlich: d.projekt.oeffentlich,
                api: z.widget.api,
                sitzung: z.widget.sitzung,
                slug: d.projekt.slug,
                bearbeiten: z._bearbeiten,
                geaendert: z._laden,
              ),
          ],
          for (final a in ohneListe)
            DateiKachel(
              name: a.name,
              pfad: a.pfad,
              kennung: a.kennung,
              oeffentlich: a.oeffentlich,
              anhangId: a.id,
              projektOeffentlich: d.projekt.oeffentlich,
              api: z.widget.api,
              sitzung: z.widget.sitzung,
              slug: d.projekt.slug,
              bearbeiten: z._bearbeiten,
              geaendert: z._laden,
            ),
          if (d.projekt.oeffentlich)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Dieses Projekt ist öffentlich. Nur Dateien mit dem Schild „Öffentlich“ sind ohne Anmeldung abrufbar.',
                style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }

  static String? _kennungVon(List<Dokument> l, String pfad) =>
      l.where((x) => x.pfad == pfad).map((x) => x.kennung).firstOrNull;
}

// ── Kommentare ──

class _Kommentare extends StatefulWidget {
  const _Kommentare({required this.zustand, required this.d});
  final _ProjektSeiteState zustand;
  final ProjektDetail d;

  @override
  State<_Kommentare> createState() => _KommentareState();
}

class _KommentareState extends State<_Kommentare> {
  final _text = TextEditingController();
  bool _sendet = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  _ProjektSeiteState get _z => widget.zustand;

  Future<void> _senden() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sendet) return;
    setState(() => _sendet = true);
    try {
      await _z.widget.api.kommentieren(widget.d.projekt.slug, text);
      _text.clear();
      // Der eigene Kommentar ist keine Neuigkeit fuer die Abfrage
      await _stand();
      await _z._laden();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    } finally {
      if (mounted) setState(() => _sendet = false);
    }
  }

  Future<void> _stand() async {
    try {
      final sp = await _z._sp();
      final liste = await _z.widget.api.projekte();
      await Neuigkeiten(sp, 'kommentare').vergleichen({for (final p in liste) p.slug: '${p.kommentare}'});
    } catch (e) {
      Protokoll.schreiben('Stand nach dem Kommentieren', e);
    }
  }

  Future<void> _aendern(Kommentar k) async {
    final c = TextEditingController(text: k.text);
    final neu = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kommentar ändern'),
        content: TextField(controller: c, minLines: 3, maxLines: 8, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('Speichern')),
        ],
      ),
    );
    c.dispose();
    if (neu == null || neu.isEmpty || neu == k.text) return;
    await _z._aktion(() => _z.widget.api.kommentarAendern(widget.d.projekt.slug, k.id, neu));
  }

  Future<void> _loeschen(Kommentar k) async {
    if (!await loeschenBestaetigen(context, 'Kommentar')) return;
    await _z._aktion(() => _z.widget.api.kommentarLoeschen(widget.d.projekt.slug, k.id));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final d = widget.d;
    return RefreshIndicator(
      onRefresh: _z._laden,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (d.projekt.darfKommentieren)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 4000,
                      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                      decoration: const InputDecoration(
                        labelText: 'Kommentar schreiben',
                        helperText:
                            'Alle, die das Projekt sehen, lesen ihn. Dein Name steht dabei, deine E-Mail nicht.',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Senden',
                    onPressed: _sendet || _text.text.trim().isEmpty ? null : _senden,
                    icon: _sendet
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Hinweis('Du kannst dieses Projekt lesen, aber nicht kommentieren.'),
            ),
          if (d.kommentare.isEmpty) const Leer('Noch keine Kommentare.', symbol: Icons.chat_bubble_outline),
          for (final k in d.kommentare)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${k.eigener ? 'Du' : k.name} · ${wannText(k.zeit)}${k.bearbeitet != null ? ' (geändert)' : ''}',
                            style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                          ),
                        ),
                        if (k.aenderbar)
                          IconButton(
                            tooltip: 'Ändern',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () => _aendern(k),
                          ),
                        if (k.aenderbar || _z._bearbeiten)
                          IconButton(
                            tooltip: 'Löschen',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => _loeschen(k),
                          ),
                      ],
                    ),
                    Text(k.text),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
