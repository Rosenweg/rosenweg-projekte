// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'einstellungen.dart';
import 'projekte_api.dart';

/// Eine Benachrichtigung der Abfrage.
class Hinweis {
  const Hinweis({required this.id, required this.titel, required this.text, required this.slug});
  final String id;
  final String titel;
  final String text;
  final String slug;

  @override
  String toString() => '$titel: $text';
}

/// Vergleicht die Projekte mit dem gemerkten Stand und liefert, was neu ist
/// (Entscheid P9): neues Projekt, Statuswechsel, neuer Kommentar; fuer
/// Bearbeitende dazu "Budget-Warnschwelle erreicht". Beim allerersten Lauf
/// merkt sie sich nur den Stand (sonst kaeme fuer jedes alte Projekt eine
/// Meldung). Stumm geschaltete Projekte und abgeschaltete Arten melden nichts,
/// der Stand wird trotzdem nachgefuehrt.
Future<List<Hinweis>> projekteHinweise(List<Projekt> projekte, AppSpeicher speicher, HinweisEinstellungen e) async {
  final sichtbar = {for (final p in projekte) p.slug: p};
  final neu = await Neuigkeiten(speicher, 'projekte').vergleichen({for (final p in projekte) p.slug: 'da'});
  final status = await Neuigkeiten(speicher, 'status').vergleichen({for (final p in projekte) p.slug: p.status.wert});
  // Kommentare zaehlen nur, wenn es mehr geworden sind (Loeschen ist keine Neuigkeit)
  final vorherK = await speicher.lesen('neuigkeiten:kommentare');
  final kommentare = await Neuigkeiten(
    speicher,
    'kommentare',
  ).vergleichen({for (final p in projekte) p.slug: '${p.kommentare}'});
  // Budget: nur was im Warnbereich liegt; "neu im Warnbereich" meldet
  final warn = await Neuigkeiten(speicher, 'budget').vergleichen({
    for (final p in projekte)
      if (p.darfBearbeiten && p.budgetWarnung) p.slug: 'warn',
  });

  final aus = <Hinweis>[];
  bool offen(String slug) => !e.stumm.contains(slug);
  final neuSlugs = neu.toSet();
  if (e.neueProjekte) {
    for (final s in neuSlugs) {
      final p = sichtbar[s];
      if (p != null && offen(s)) {
        aus.add(
          Hinweis(
            id: 'neu-$s',
            titel: 'Neues Projekt: ${p.titel}',
            text: '${stwegText(p.stweg)} · ${p.status.text}',
            slug: s,
          ),
        );
      }
    }
  }
  if (e.statuswechsel) {
    for (final s in status) {
      final p = sichtbar[s];
      // ein neues Projekt meldet sich schon als "neu"
      if (p != null && offen(s) && !neuSlugs.contains(s)) {
        aus.add(Hinweis(id: 'status-$s', titel: p.titel, text: 'Neuer Stand: ${p.status.text}', slug: s));
      }
    }
  }
  if (e.kommentare) {
    for (final s in kommentare) {
      final p = sichtbar[s];
      final vor = vorherK is Map ? int.tryParse('${vorherK[s] ?? ''}') ?? 0 : 0;
      if (p != null && p.kommentare > vor && offen(s) && !neuSlugs.contains(s)) {
        aus.add(Hinweis(id: 'kommentar-$s', titel: p.titel, text: 'Neuer Kommentar', slug: s));
      }
    }
  }
  if (e.budget) {
    for (final s in warn) {
      final p = sichtbar[s];
      final prozent = p?.budgetProzent;
      if (p != null && offen(s) && prozent != null) {
        aus.add(
          Hinweis(
            id: 'budget-$s',
            titel: p.titel,
            text: 'Budget zu ${prozent.round()} % verbraucht (Warnung ab ${p.warnPct ?? 80} %)',
            slug: s,
          ),
        );
      }
    }
  }
  return aus;
}

/// Welche Benachrichtigungen ([Hinweis.id]) noch gelten duerfen: solange das
/// Projekt sichtbar und nicht stumm ist; Budget nur im Warnbereich.
List<String> gueltigeHinweise(List<Projekt> projekte, HinweisEinstellungen e) => [
  for (final p in projekte)
    if (!e.stumm.contains(p.slug)) ...[
      'neu-${p.slug}',
      'status-${p.slug}',
      'kommentar-${p.slug}',
      if (p.darfBearbeiten && p.budgetWarnung) 'budget-${p.slug}',
    ],
];

/// Abfrage fuer Benachrichtigungen (ohne Push, ohne ntfy): Android etwa alle
/// 15 Minuten im Hintergrund, iOS wann iOS will, am Computer alle 5 Minuten,
/// solange die App laeuft. Antippen oeffnet das Projekt (`projekt/<kuerzel>`).
///
/// Was nicht mehr gilt, verschwindet still aus den Benachrichtigungen
/// ([AktiveMeldungen]; Entscheid Stefan 27.12.2026). Projekt weg,
/// stumm oder wieder im Budget = weg.
Future<void> projekteAbfrage(HintergrundKontext k) async {
  final meldungen = k.meldungen('projekte');
  final List<Projekt> projekte;
  try {
    projekte = await ProjekteApi(k.sitzung).projekte();
  } on ApiFehler catch (e) {
    // Mieter und Konten ohne Recht: nichts zu melden
    if (e.status == 403) return meldungen.abgleichen(const []);
    rethrow;
  }
  final einstellungen = await HinweisEinstellungen.laden(k.speicher);
  await meldungen.abgleichen(gueltigeHinweise(projekte, einstellungen));
  for (final h in await projekteHinweise(projekte, k.speicher, einstellungen)) {
    await meldungen.zeigen(
      schluessel: h.id,
      titel: h.titel,
      text: h.text,
      ziel: 'projekt/${h.slug}',
    );
  }
}
