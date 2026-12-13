// SPDX-License-Identifier: GPL-3.0-or-later
/// Daten der Projekte, wie sie die Haupt-API liefert (api/server.js,
/// Abschnitt "Projects API", api/lib/projekte-rechte.js).
library;

import 'package:material_ui/material_ui.dart';

DateTime? _zeit(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
int? _zahl(Object? v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('${v ?? ''}'));
// Geldbetraege kommen aus PostgreSQL (numeric) oft als Text: "1500.00"
double? _betrag(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
String? _text(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

/// "STWEG 3", "MEG" (8) oder "Kooperation" (kein STWEG-Wert).
String stwegText(int? n) => n == null ? 'Kooperation' : (n == 8 ? 'MEG' : 'STWEG $n');

/// Datum als 28.11.2026.
String tagText(DateTime? d) =>
    d == null ? '' : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

/// Datum und Uhrzeit, z. B. "28.11.2026, 14:05".
String wannText(DateTime? d) =>
    d == null ? '' : '${tagText(d)}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Franken, z. B. "CHF 12'500".
String frankenText(num? v) {
  if (v == null) return '–';
  final r = v.round();
  final s = r.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write("'");
    b.write(s[i]);
  }
  return 'CHF ${r < 0 ? '-' : ''}$b';
}

/// Status eines Projekts (api/lib/projekte-rechte.js PROJEKT_STATUS).
enum ProjektStatus {
  geplant('geplant', 'Geplant'),
  aktiv('aktiv', 'Aktiv'),
  abgeschlossen('abgeschlossen', 'Abgeschlossen'),
  archiviert('archiviert', 'Archiviert');

  const ProjektStatus(this.wert, this.text);
  final String wert;
  final String text;

  static ProjektStatus von(Object? w) => values.firstWhere((s) => s.wert == w, orElse: () => geplant);

  Color get farbe => switch (this) {
    geplant => const Color(0xFF1E40AF),
    aktiv => const Color(0xFF065F46),
    abgeschlossen => const Color(0xFF475569),
    archiviert => const Color(0xFF92400E),
  };
}

/// Ein Projekt in der Liste (GET /api/projects).
class Projekt {
  Projekt({
    required this.id,
    required this.slug,
    required this.titel,
    this.beschreibung,
    this.status = ProjektStatus.geplant,
    this.stweg,
    this.budgetChf,
    this.warnPct,
    this.oeffentlich = false,
    this.darfBearbeiten = false,
    this.darfKommentieren = false,
    this.kommentare = 0,
    this.letzterKommentar,
    this.verbrauchtChf,
    this.aktualisiert,
  });

  factory Projekt.aus(Map<String, dynamic> j) => Projekt(
    id: _zahl(j['id']) ?? 0,
    slug: '${j['slug'] ?? ''}',
    titel: _text(j['title']) ?? '${j['slug'] ?? 'Projekt'}',
    beschreibung: _text(j['description']),
    status: ProjektStatus.von(j['status']),
    stweg: _zahl(j['stweg']),
    budgetChf: _betrag(j['budget_chf']),
    warnPct: _zahl(j['budget_warnung_pct']),
    oeffentlich: j['public_access'] == true,
    darfBearbeiten: j['darf_bearbeiten'] == true,
    darfKommentieren: j['darf_kommentieren'] == true,
    kommentare: _zahl(j['kommentare_anzahl']) ?? 0,
    letzterKommentar: _zeit(j['letzter_kommentar_am']),
    verbrauchtChf: _betrag(j['verbraucht_chf']),
    aktualisiert: _zeit(j['updated_at']),
  );

  final int id;
  final String slug;
  final String titel;
  final String? beschreibung;
  final ProjektStatus status;

  /// null = Kooperation (alle STWEGs).
  final int? stweg;
  final double? budgetChf;
  final int? warnPct;
  final bool oeffentlich;
  final bool darfBearbeiten;
  final bool darfKommentieren;
  final int kommentare;
  final DateTime? letzterKommentar;

  /// Nur fuer die, die das Projekt bearbeiten (Budget-Warnung).
  final double? verbrauchtChf;
  final DateTime? aktualisiert;

  /// Anteil des Budgets in Prozent, wenn Budget und Verbrauch bekannt sind.
  double? get budgetProzent {
    final b = budgetChf;
    final v = verbrauchtChf;
    return b != null && b > 0 && v != null ? v / b * 100 : null;
  }

  /// Ist die Warnschwelle des Budgets erreicht?
  bool get budgetWarnung {
    final p = budgetProzent;
    return p != null && p >= (warnPct ?? 80);
  }
}

/// Eintrag der Zeitachse.
class ZeitEintrag {
  ZeitEintrag({
    required this.id,
    required this.datum,
    required this.titel,
    this.beschreibung,
    this.erledigt = false,
    this.uhrzeit,
    this.ort,
    this.alsTermin = false,
    this.terminId,
  });

  factory ZeitEintrag.aus(Map<String, dynamic> j) => ZeitEintrag(
    id: _zahl(j['id']) ?? 0,
    datum: _zeit(j['datum']),
    titel: _text(j['titel']) ?? '',
    beschreibung: _text(j['beschreibung']),
    erledigt: j['erledigt'] == true,
    uhrzeit: _text(j['uhrzeit']),
    ort: _text(j['ort']),
    alsTermin: j['als_termin'] == true,
    terminId: _zahl(j['termin_id']),
  );

  final int id;
  final DateTime? datum;
  final String titel;
  final String? beschreibung;
  final bool erledigt;
  final String? uhrzeit;
  final String? ort;
  final bool alsTermin;
  final int? terminId;
}

/// Kandidat (Firma mit Offerte).
class Kandidat {
  Kandidat({
    required this.id,
    required this.name,
    this.kontakt,
    this.telefon,
    this.email,
    this.webseite,
    this.betrag,
    this.details,
    this.bewertung,
    this.status = 'angefragt',
    this.notizen,
  });

  factory Kandidat.aus(Map<String, dynamic> j) => Kandidat(
    id: _zahl(j['id']) ?? 0,
    name: _text(j['name']) ?? '',
    kontakt: _text(j['kontakt']),
    telefon: _text(j['telefon']),
    email: _text(j['email']),
    webseite: _text(j['webseite']),
    betrag: _betrag(j['offerte_betrag']),
    details: _text(j['offerte_details']),
    bewertung: _zahl(j['bewertung']),
    status: _text(j['status']) ?? 'angefragt',
    notizen: _text(j['notizen']),
  );

  final int id;
  final String name;
  final String? kontakt;
  final String? telefon;
  final String? email;
  final String? webseite;
  final double? betrag;
  final String? details;
  final int? bewertung;
  final String status;
  final String? notizen;

  /// Stati der API (Standard "angefragt").
  static const stati = {
    'angefragt': 'Angefragt',
    'offerte erhalten': 'Offerte erhalten',
    'in bewertung': 'In Bewertung',
    'favorit': 'Favorit',
    'abgelehnt': 'Abgelehnt',
  };

  String get statusText => stati[status] ?? status;
}

/// Kommentar; nur Name, nie die E-Mail (api: kommentarOhneEmail).
class Kommentar {
  Kommentar({
    required this.id,
    required this.name,
    required this.text,
    this.zeit,
    this.bearbeitet,
    this.eigener = false,
    this.aenderbar = false,
  });

  factory Kommentar.aus(Map<String, dynamic> j) => Kommentar(
    id: _zahl(j['id']) ?? 0,
    name: _text(j['user_name']) ?? 'Unbekannt',
    text: '${j['text'] ?? ''}',
    zeit: _zeit(j['created_at']),
    bearbeitet: _zeit(j['bearbeitet_am']),
    eigener: j['eigener'] == true,
    aenderbar: j['aenderbar'] == true,
  );

  final int id;
  final String name;
  final String text;
  final DateTime? zeit;
  final DateTime? bearbeitet;
  final bool eigener;

  /// Eigener Kommentar innerhalb der 15 Minuten (der Server prueft es erneut).
  final bool aenderbar;
}

/// Verknuepfte Datei eines Zeitachsen-Eintrags oder Kandidaten.
class Anhang {
  Anhang({
    required this.id,
    required this.zielArt,
    required this.zielId,
    required this.pfad,
    this.kennung,
    this.oeffentlich = false,
  });

  factory Anhang.aus(Map<String, dynamic> j) => Anhang(
    id: _zahl(j['id']) ?? 0,
    zielArt: '${j['target_type'] ?? ''}',
    zielId: _zahl(j['target_id']) ?? 0,
    pfad: '${j['doc_path'] ?? ''}',
    kennung: _text(j['kennung']),
    oeffentlich: j['oeffentlich'] == true,
  );

  final int id;

  /// `timeline` oder `kandidaten`.
  final String zielArt;
  final int zielId;
  final String pfad;

  /// Stabile Kennung der Datei in Unterlagen (12 Zeichen), falls die API sie liefert.
  final String? kennung;
  final bool oeffentlich;

  String get name => pfad.split('/').last;
}

/// Datei im Projektordner (GET /api/projects/:slug/dokumente).
class Dokument {
  Dokument({required this.pfad, required this.name, this.groesse, this.ordner = '', this.kennung});

  factory Dokument.aus(Map<String, dynamic> j) => Dokument(
    pfad: '${j['path'] ?? ''}',
    name: _text(j['name']) ?? '${j['path'] ?? ''}'.split('/').last,
    groesse: _zahl(j['size']),
    ordner: '${j['ordner'] ?? ''}',
    kennung: _text(j['kennung']),
  );

  final String pfad;
  final String name;
  final int? groesse;

  /// '' = Projekt, sonst `timeline/<id>` oder `kandidaten/<id>`.
  final String ordner;
  final String? kennung;

  String get endung {
    final i = name.lastIndexOf('.');
    return i < 0 ? '' : name.substring(i + 1).toLowerCase();
  }

  bool get istPdf => endung == 'pdf';
  bool get istBild => const {'png', 'jpg', 'jpeg', 'gif', 'bmp'}.contains(endung);
}

/// Summe der Auslagen eines Projekts (nur Summen, keine Einzelposten).
class AuslagenStand {
  AuslagenStand({this.anzahl = 0, this.summe = 0, this.nachStatus = const {}});

  factory AuslagenStand.aus(Object? j) {
    if (j is! Map) return AuslagenStand();
    final st = <String, ({int anzahl, double summe})>{};
    final b = j['by_status'];
    if (b is Map) {
      for (final e in b.entries) {
        final v = e.value;
        if (v is Map) st['${e.key}'] = (anzahl: _zahl(v['count']) ?? 0, summe: _betrag(v['summe']) ?? 0);
      }
    }
    return AuslagenStand(anzahl: _zahl(j['total_count']) ?? 0, summe: _betrag(j['total_chf']) ?? 0, nachStatus: st);
  }

  final int anzahl;
  final double summe;
  final Map<String, ({int anzahl, double summe})> nachStatus;
}

/// Ein Projekt mit allem (GET /api/projects/:slug).
class ProjektDetail {
  ProjektDetail({
    required this.projekt,
    required this.zeitachse,
    required this.kandidaten,
    required this.kommentare,
    required this.anhaenge,
    required this.auslagen,
  });

  factory ProjektDetail.aus(Map<String, dynamic> j) {
    List<T> liste<T>(String k, T Function(Map<String, dynamic>) f) => [
      for (final e in j[k] is List ? j[k] as List : const [])
        if (e is Map<String, dynamic>) f(e),
    ];
    final zeit = liste('timeline', ZeitEintrag.aus)
      ..sort((a, b) => (a.datum ?? DateTime(0)).compareTo(b.datum ?? DateTime(0)));
    return ProjektDetail(
      projekt: Projekt.aus(j),
      zeitachse: zeit,
      kandidaten: liste('candidates', Kandidat.aus),
      kommentare: liste('comments', Kommentar.aus),
      anhaenge: liste('attachments', Anhang.aus),
      auslagen: AuslagenStand.aus(j['auslagen_stat']),
    );
  }

  final Projekt projekt;
  final List<ZeitEintrag> zeitachse;
  final List<Kandidat> kandidaten;
  final List<Kommentar> kommentare;
  final List<Anhang> anhaenge;
  final AuslagenStand auslagen;

  /// Anteil des Budgets, soweit sichtbar (die Verwaltung sieht nur die Auslagen ihrer STWEG).
  double? get budgetProzent {
    final b = projekt.budgetChf;
    return b != null && b > 0 ? auslagen.summe / b * 100 : null;
  }

  List<Anhang> anhaengeVon(String art, int id) => [
    for (final a in anhaenge)
      if (a.zielArt == art && a.zielId == id) a,
  ];
}

/// Was das Konto anlegen darf (GET /api/projects-rechte).
class AnlegeRechte {
  const AnlegeRechte({this.anlegen = false, this.alle = false, this.stwegs = const [], this.ohneStweg = false});

  factory AnlegeRechte.aus(Map<String, dynamic> j) => AnlegeRechte(
    anlegen: j['anlegen'] == true,
    alle: j['alle'] == true,
    stwegs: [
      for (final e in j['stwegs'] is List ? j['stwegs'] as List : const [])
        if (_zahl(e) != null) _zahl(e)!,
    ],
    ohneStweg: j['ohneStweg'] == true,
  );

  final bool anlegen;
  final bool alle;
  final List<int> stwegs;
  final bool ohneStweg;

  /// Wert -> Text fuer die Auswahl; null = Kooperation.
  Map<int?, String> get optionen => {for (final n in stwegs) n: stwegText(n), if (ohneStweg) null: stwegText(null)};
}
