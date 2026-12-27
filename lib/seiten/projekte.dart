// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../projekte_api.dart';
import 'bausteine.dart';
import 'formulare.dart';
import 'projekt.dart';

/// Antwort der Projektliste: null = kein Recht (Mieter).
class ProjekteStand {
  const ProjekteStand(this.projekte, this.rechte);
  final List<Projekt> projekte;
  final AnlegeRechte rechte;
}

/// Was die Liste zeigt.
enum Ansicht {
  aktuell('Aktuell'),
  abgeschlossen('Abgeschlossen'),
  archiviert('Archiviert'),
  alle('Alle Stände');

  const Ansicht(this.text);
  final String text;

  bool passt(Projekt p) => switch (this) {
    aktuell => p.status == ProjektStatus.geplant || p.status == ProjektStatus.aktiv,
    abgeschlossen => p.status == ProjektStatus.abgeschlossen,
    archiviert => p.status == ProjektStatus.archiviert,
    alle => true,
  };
}

/// Projektliste: eigene STWEG und Kooperation (die API liefert nur, was die
/// Person lesen darf). Filter nach Stand und STWEG, "Neu" bei Neuigkeiten.
class ProjekteSeite extends StatefulWidget {
  const ProjekteSeite({super.key, required this.sitzung, required this.api, required this.neu, this.oeffnen, this.speicher});
  final RosenwegSitzung sitzung;
  final ProjekteApi api;

  /// Fuer die Projektseiten (Vorfuehrung: nur im Speicher); null = der der App.
  final AppSpeicher? speicher;

  /// Kuerzel der Projekte mit Neuigkeiten seit dem letzten Blick.
  final ValueNotifier<Set<String>> neu;

  /// Kuerzel eines Projekts, das gleich geoeffnet werden soll (Benachrichtigung, Link).
  final ValueNotifier<String?>? oeffnen;

  @override
  State<ProjekteSeite> createState() => _ProjekteSeiteState();
}

class _ProjekteSeiteState extends State<ProjekteSeite> {
  late Future<ProjekteStand?> _f = _laden();
  Ansicht _ansicht = Ansicht.aktuell;
  int? _stweg;
  bool _alleStwegs = true;

  Future<ProjekteStand?> _laden() async {
    try {
      final projekte = await widget.api.projekte();
      // Anlegen-Rechte nur fragen, wenn die App ueberhaupt Bearbeitende kennt
      final rechte = await widget.api.anlegeRechte();
      return ProjekteStand(projekte, rechte);
    } on ApiFehler catch (e) {
      if (e.status == 403) return null;
      rethrow;
    }
  }

  void waehleAnsicht(Ansicht a) => setState(() => _ansicht = a);

  /// [v] = -1: alle STWEG.
  void waehleStweg(int? v) => setState(() {
    _alleStwegs = v == -1;
    _stweg = v == -1 ? null : v;
  });

  Future<void> _neuLaden() async {
    final f = _laden();
    setState(() => _f = f);
    await f.then((_) {}, onError: (_) {});
  }

  @override
  void initState() {
    super.initState();
    widget.oeffnen?.addListener(_oeffnenWunsch);
    WidgetsBinding.instance.addPostFrameCallback((_) => _oeffnenWunsch());
  }

  @override
  void dispose() {
    widget.oeffnen?.removeListener(_oeffnenWunsch);
    super.dispose();
  }

  void _oeffnenWunsch() {
    final slug = widget.oeffnen?.value;
    if (slug == null || !mounted) return;
    widget.oeffnen!.value = null;
    _zeigen(slug);
  }

  Future<void> _zeigen(String slug) async {
    widget.neu.value = {...widget.neu.value}..remove(slug);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProjektSeite(sitzung: widget.sitzung, api: widget.api, slug: slug, speicher: widget.speicher),
      ),
    );
    if (mounted) await _neuLaden();
  }

  Future<void> _anlegen(AnlegeRechte r) async {
    final slug = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ProjektFormular(api: widget.api, rechte: r),
        fullscreenDialog: true,
      ),
    );
    if (slug == null || !mounted) return;
    await _neuLaden();
    if (mounted) await _zeigen(slug);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ProjekteStand?>(
    future: _f,
    builder: (context, s) {
      if (s.hasError) return FehlerAnzeige(text: fehlerText(s.error!), nochmals: _neuLaden);
      if (s.connectionState != ConnectionState.done && !s.hasData) return const LadeAnzeige();
      final stand = s.data;
      if (stand == null) {
        return const KeineBerechtigungAnzeige(
          text:
              'Projekte sehen Eigentümer, Ausschuss und Verwaltung. Als Mieterin oder Mieter sehen Sie hier nichts. '
              'Wenn das nicht stimmt, melden Sie sich bitte beim Ausschuss Ihrer STWEG.',
        );
      }
      return _Liste(stand: stand, zustand: this);
    },
  );
}

class _Liste extends StatelessWidget {
  const _Liste({required this.stand, required this.zustand});
  final ProjekteStand stand;
  final _ProjekteSeiteState zustand;

  @override
  Widget build(BuildContext context) {
    final z = zustand;
    final t = Theme.of(context).textTheme;
    final stwegs = {for (final p in stand.projekte) p.stweg}.toList()..sort((a, b) => (a ?? 0).compareTo(b ?? 0));
    final sichtbar = [
      for (final p in stand.projekte)
        if (z._ansicht.passt(p) && (z._alleStwegs || p.stweg == z._stweg)) p,
    ]..sort((a, b) => (b.aktualisiert ?? DateTime(0)).compareTo(a.aktualisiert ?? DateTime(0)));
    return RefreshIndicator(
      onRefresh: z._neuLaden,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (stand.rechte.anlegen)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => z._anlegen(stand.rechte),
                  icon: const Icon(Icons.add),
                  label: const Text('Neues Projekt'),
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final a in Ansicht.values)
                ChoiceChip(label: Text(a.text), selected: z._ansicht == a, onSelected: (_) => z.waehleAnsicht(a)),
              if (stwegs.length > 1)
                DropdownButton<int?>(
                  value: z._alleStwegs ? -1 : z._stweg,
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem(value: -1, child: Text('Alle STWEG')),
                    for (final n in stwegs) DropdownMenuItem(value: n, child: Text(stwegText(n))),
                  ],
                  onChanged: z.waehleStweg,
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (sichtbar.isEmpty)
            Leer(
              stand.projekte.isEmpty
                  ? 'Noch keine Projekte.${stand.rechte.anlegen ? ' Legen Sie oben das erste an.' : ''}'
                  : 'Keine Projekte in dieser Ansicht.',
              symbol: Icons.construction_outlined,
            )
          else
            ValueListenableBuilder<Set<String>>(
              valueListenable: z.widget.neu,
              builder: (context, neu, _) => Column(
                children: [
                  for (final p in sichtbar)
                    _Kachel(projekt: p, neu: neu.contains(p.slug), antippen: () => z._zeigen(p.slug), stil: t),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Kachel extends StatelessWidget {
  const _Kachel({required this.projekt, required this.neu, required this.antippen, required this.stil});
  final Projekt projekt;
  final bool neu;
  final VoidCallback antippen;
  final TextTheme stil;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final p = projekt;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: antippen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(p.titel, style: stil.titleMedium)),
                  if (neu) const Padding(padding: EdgeInsets.only(left: 6), child: Schild('Neu', Color(0xFF1E40AF))),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  StatusSchild(p.status.text, farbe: p.status.farbe),
                  StwegSchild(p.stweg),
                  if (p.oeffentlich) const Schild('Öffentlich', Color(0xFF92400E)),
                ],
              ),
              if (p.beschreibung != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(p.beschreibung!, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              if (p.budgetChf != null && p.verbrauchtChf != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: BudgetBalken(budget: p.budgetChf, verbraucht: p.verbrauchtChf!, warnPct: p.warnPct ?? 80),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(Icons.chat_bubble_outline, size: 16, color: f.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text('${p.kommentare}', style: stil.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                    if (p.aktualisiert != null) ...[
                      const SizedBox(width: 12),
                      Text(
                        'geändert ${tagText(p.aktualisiert)}',
                        style: stil.bodySmall?.copyWith(color: f.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
