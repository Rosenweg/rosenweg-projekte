// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Rolle der angemeldeten Person in der Vorfuehrung.
enum Rolle {
  /// Mieterin oder Mieter: sieht keine Projekte (403).
  mieter(['stweg3-bewohner'], {}),

  /// Eigentuemer: liest und kommentiert.
  eigentuemer(['stweg3-eigentuemer'], {}),

  /// Ausschuss STWEG 3: bearbeitet die Projekte seiner STWEG und der Kooperation.
  ausschuss(['stweg3-ausschuss', 'stweg3-eigentuemer'], {'projekte-bearbeiten': 'write'}),

  /// Verwaltung mit Recht "projekte" = lesen: liest und kommentiert, rot.
  verwaltungLesen(['stweg3-verwaltung'], {'projekte': 'read'}),

  /// Technik/Praesident: alles.
  technik(['technik'], {'projekte-bearbeiten': 'write'});

  const Rolle(this.gruppen, this.rechte);
  final List<String> gruppen;
  final Map<String, String> rechte;

  bool get liest => this != mieter;
  bool get bearbeitet => this == ausschuss || this == technik;
}

/// Antwortet wie die Haupt-API (Projekte), mit erfundenen Daten – keine echten
/// Personen, Firmen oder Projekte. Fuer Tests, Bildschirmfotos und Entwicklung
/// ohne Server (--dart-define=RW_ATTRAPPE=1).
class Attrappe implements Transport {
  Attrappe({this.rolle = Rolle.ausschuss, DateTime? jetzt}) : _jetzt = jetzt ?? DateTime(2026, 11, 28, 14, 0) {
    _fuellen();
  }

  final Rolle rolle;
  final DateTime _jetzt;

  /// Alle Anfragen in der Reihenfolge (fuer Tests).
  final anfragen = <({String methode, String pfad, Object? koerper})>[];

  /// Naechste Antwort fuer einen Pfad erzwingen (Tests).
  final erzwungen = <String, ApiAntwort>{};

  final _projekte = <Map<String, dynamic>>[];
  final _zeit = <int, List<Map<String, dynamic>>>{};
  final _kand = <int, List<Map<String, dynamic>>>{};
  final _komm = <int, List<Map<String, dynamic>>>{};
  final _anhang = <Map<String, dynamic>>[];
  var _nextId = 100;

  String _iso(DateTime d) => d.toUtc().toIso8601String();

  void _fuellen() {
    Map<String, dynamic> p(
      int id,
      String slug,
      String titel,
      String beschr,
      String status,
      int? stweg,
      num? budget, {
      int warn = 80,
      bool oeffentlich = false,
      int tage = 3,
    }) => {
      'id': id,
      'slug': slug,
      'title': titel,
      'description': beschr,
      'status': status,
      'stweg': stweg,
      'budget_chf': budget?.toStringAsFixed(2),
      'budget_warnung_pct': warn,
      'public_access': oeffentlich,
      'updated_at': _iso(_jetzt.subtract(Duration(days: tage))),
      'created_at': _iso(_jetzt.subtract(Duration(days: tage + 30))),
    };
    _projekte.addAll([
      p(
        1,
        'dachsanierung-haus-9',
        'Dachsanierung Haus 9',
        'Das Flachdach über Haus 9 wird neu gedämmt und abgedichtet. Dazu eine Photovoltaik-Vorbereitung.',
        'aktiv',
        3,
        120000,
        tage: 1,
      ),
      p(
        2,
        'velokeller-erneuern',
        'Velokeller erneuern',
        'Neue Beleuchtung, Veloständer und ein zweiter Zugang.',
        'geplant',
        3,
        18000,
        tage: 6,
      ),
      p(
        3,
        'lift-modernisierung',
        'Lift-Modernisierung Siedlung',
        'Gemeinsames Projekt aller STWEG: Steuerung und Türen der drei Lifte.',
        'aktiv',
        null,
        240000,
        oeffentlich: true,
        tage: 2,
      ),
      p(
        4,
        'fassade-reinigen',
        'Fassade reinigen',
        'Reinigung der Nordfassade, abgeschlossen im Herbst.',
        'abgeschlossen',
        3,
        9500,
        tage: 40,
      ),
      p(5, 'heizung-stweg-5', 'Heizung STWEG 5', 'Projekt einer anderen STWEG.', 'aktiv', 5, 60000, tage: 4),
    ]);
    _zeit[1] = [
      {
        'id': 11,
        'datum': '2026-09-14',
        'titel': 'Offerten eingeholt',
        'beschreibung': 'Drei Firmen angefragt.',
        'erledigt': true,
      },
      {'id': 12, 'datum': '2026-10-20', 'titel': 'Ausschuss wählt die Firma', 'erledigt': true},
      {
        'id': 13,
        'datum': '2026-12-03',
        'titel': 'Begehung auf dem Dach',
        'beschreibung': 'Treffpunkt beim Eingang Haus 9.',
        'erledigt': false,
        'uhrzeit': '17:30',
        'ort': 'Haus 9',
        'als_termin': true,
        'termin_id': 41,
      },
      {'id': 14, 'datum': '2027-03-01', 'titel': 'Baubeginn', 'erledigt': false},
    ];
    _kand[1] = [
      {
        'id': 21,
        'name': 'Muster Bedachungen AG',
        'kontakt': 'Beat Beispiel',
        'telefon': '061 555 01 01',
        'email': 'offerten@muster-bedachungen.example',
        'webseite': 'muster-bedachungen.example',
        'offerte_betrag': '108400.00',
        'offerte_details': 'Dämmung 20 cm, Abdichtung, Entwässerung.',
        'bewertung': 4,
        'status': 'favorit',
        'notizen': 'Gute Referenzen, kann im März beginnen.',
      },
      {
        'id': 22,
        'name': 'Beispiel Flachdach GmbH',
        'kontakt': 'Sabine Test',
        'telefon': '061 555 02 02',
        'offerte_betrag': '121900.00',
        'offerte_details': 'Wie oben, mit Dachbegrünung.',
        'bewertung': 3,
        'status': 'offerte erhalten',
      },
    ];
    _komm[1] = [
      {
        'id': 31,
        'user_name': 'Anna Beispiel',
        'text': 'Können wir die Photovoltaik gleich mitplanen?',
        'created_at': _iso(_jetzt.subtract(const Duration(days: 2))),
        'eigener': false,
        'aenderbar': false,
      },
      {
        'id': 32,
        'user_name': 'Erika Muster',
        'text': 'Ja, das klärt der Ausschuss bei der Begehung.',
        'created_at': _iso(_jetzt.subtract(const Duration(minutes: 5))),
        'eigener': true,
        'aenderbar': true,
      },
    ];
    _zeit[3] = [
      {'id': 15, 'datum': '2026-11-10', 'titel': 'Gemeinsame Sitzung', 'erledigt': true},
      {'id': 16, 'datum': '2027-01-20', 'titel': 'Vergabe', 'erledigt': false},
    ];
    _anhang.addAll([
      {
        'id': 51,
        'target_type': 'kandidaten',
        'target_id': 21,
        'doc_path': 'projekte/dachsanierung-haus-9/kandidaten/21/offerte-muster.pdf',
        'kennung': 'Ab3_xY7-kLm2',
        'oeffentlich': false,
      },
      {
        'id': 52,
        'target_type': 'timeline',
        'target_id': 12,
        'doc_path': 'projekte/dachsanierung-haus-9/timeline/12/protokoll-ausschuss.pdf',
        'kennung': 'Qw9eRt5yUi0o',
        'oeffentlich': false,
      },
    ]);
  }

  Map<String, dynamic>? _p(String slug) => _projekte.where((x) => x['slug'] == slug).firstOrNull;

  /// Was die Person sieht: eigene STWEG (3) und Kooperation; Technik alles.
  bool _sieht(Map<String, dynamic> p) => rolle == Rolle.technik || p['stweg'] == null || p['stweg'] == 3;

  bool _bearbeitet(Map<String, dynamic> p) => rolle.bearbeitet && _sieht(p);

  Map<String, dynamic> _fuerListe(Map<String, dynamic> p) {
    final id = p['id'] as int;
    final bearbeiten = _bearbeitet(p);
    final k = _komm[id] ?? const [];
    return {
      ...p,
      'kommentare_anzahl': k.length,
      'letzter_kommentar_am': k.isEmpty ? null : k.last['created_at'],
      'darf_bearbeiten': bearbeiten,
      'darf_kommentieren': true,
      if (bearbeiten) 'verbraucht_chf': id == 1 ? 98500.0 : (id == 3 ? 40000.0 : 0.0),
    };
  }

  ApiAntwort _ok([Object? j]) => (status: 200, json: j ?? {'success': true});
  ApiAntwort _fehler(int s, String t) => (status: s, json: {'error': t});

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add((methode: methode, pfad: pfad, koerper: koerper));
    final z = erzwungen.remove('$methode $pfad');
    if (z != null) return z;
    final k = koerper is Map ? koerper.cast<String, dynamic>() : <String, dynamic>{};
    final weg = pfad.split('?').first;
    final t = weg.split('/').where((x) => x.isNotEmpty).toList(); // api, projects, slug, ...

    if (weg == '/api/auth/me') {
      return _ok({
        'user': {
          'id': 7,
          'username': 'erika.muster',
          'name': 'Erika Muster',
          'email': 'erika.muster@example.org',
          'role': 'user',
          'groups': rolle.gruppen,
          'permissions': rolle.rechte,
        },
        'permissions': rolle.rechte,
      });
    }
    if (t.length < 2 || t[1] != 'projects' && t[1] != 'projects-rechte') {
      return _fehler(404, 'Nicht gefunden: $methode $pfad');
    }
    if (!rolle.liest) {
      return _fehler(403, 'Projekte nur für Eigentümer, Ausschuss oder die Verwaltung (Recht Projekte)');
    }

    if (t[1] == 'projects-rechte') {
      return _ok(
        rolle.bearbeitet
            ? {
                'anlegen': true,
                'alle': rolle == Rolle.technik,
                'stwegs': rolle == Rolle.technik ? [1, 2, 3, 4, 5, 6, 7, 8] : [3],
                'ohneStweg': true,
                'status': ['geplant', 'aktiv', 'abgeschlossen', 'archiviert'],
              }
            : {'anlegen': false, 'alle': false, 'stwegs': [], 'ohneStweg': false},
      );
    }
    if (t.length == 2) {
      if (methode == 'GET') {
        return _ok([
          for (final p in _projekte)
            if (_sieht(p)) _fuerListe(p),
        ]);
      }
      if (methode == 'POST') {
        if (!rolle.bearbeitet) return _fehler(403, 'Nur Ausschuss oder Verwaltung dieser STWEG');
        final titel = '${k['title'] ?? ''}'.trim();
        if (titel.isEmpty) return _fehler(400, 'Titel fehlt');
        final id = _nextId++;
        final p = {
          'id': id,
          'slug': titel.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
          'title': titel,
          'description': k['description'],
          'status': k['status'] ?? 'geplant',
          'stweg': k['stweg'],
          'public_access': false,
          'updated_at': _iso(_jetzt),
          'created_at': _iso(_jetzt),
        };
        _projekte.insert(0, p);
        return _ok(p);
      }
    }
    final p = _p(t[2]);
    if (p == null) return _fehler(404, 'Projekt nicht gefunden');
    if (!_sieht(p)) return _fehler(403, 'Dieses Projekt gehört nicht zu deiner STWEG');
    final id = p['id'] as int;
    final rest = t.length > 3 ? t.sublist(3).join('/') : '';
    final bearbeiten = _bearbeitet(p);
    if (methode != 'GET' && !rest.startsWith('comments') && !bearbeiten) {
      return _fehler(403, 'Nur Ausschuss oder Verwaltung dieser STWEG');
    }

    switch ('$methode $rest') {
      case 'GET ':
        final auslagen = id == 1 ? 98500.0 : (id == 3 ? 40000.0 : 0.0);
        return _ok({
          ..._fuerListe(p),
          'candidates': _kand[id] ?? const [],
          'timeline': _zeit[id] ?? const [],
          'comments': (_komm[id] ?? const []).reversed.toList(),
          'attachments': [
            for (final a in _anhang)
              if ('${a['doc_path']}'.startsWith('projekte/${p['slug']}/')) a,
          ],
          'auslagen_stat': {
            'total_count': auslagen > 0 ? 4 : 0,
            'total_chf': auslagen,
            'by_status': auslagen > 0
                ? {
                    'bezahlt': {'count': 3, 'summe': auslagen - 3000},
                    'offen': {'count': 1, 'summe': 3000},
                  }
                : <String, dynamic>{},
          },
        });
      case 'PUT ':
        for (final f in ['title', 'description', 'status', 'stweg']) {
          if (k.containsKey(f)) p[f] = k[f];
        }
        return _ok(p);
      case 'DELETE ':
        if (rolle != Rolle.technik) {
          return _fehler(403, 'Projekte löschen nur Technik oder Präsident (sonst archivieren)');
        }
        _projekte.remove(p);
        return _ok();
      case 'PUT public':
        p['public_access'] = k['public_access'] == true;
        return _ok({'slug': p['slug'], 'public_access': p['public_access']});
      case 'PUT budget':
        p['budget_chf'] = k['budget_chf']?.toString();
        p['budget_warnung_pct'] = k['budget_warnung_pct'] ?? 80;
        return _ok(p);
      case 'GET dokumente':
        return _ok({
          'dokumente': [
            for (final a in _anhang)
              if ('${a['doc_path']}'.startsWith('projekte/${p['slug']}/'))
                {
                  'path': a['doc_path'],
                  'name': '${a['doc_path']}'.split('/').last,
                  'size': 182400,
                  'ordner': '${a['doc_path']}'.split('/').sublist(2, 4).join('/'),
                  'kennung': a['kennung'],
                },
            if (id == 1)
              {
                'path': 'projekte/dachsanierung-haus-9/dachplan.pdf',
                'name': 'dachplan.pdf',
                'size': 512000,
                'ordner': '',
                'kennung': 'Zx8cVb6nMa1s',
              },
          ],
        });
      case 'POST timeline':
        final e = {'id': _nextId++, 'erledigt': false, ...k};
        (_zeit[id] ??= []).add(e);
        return _ok(e);
      case 'POST candidates':
        final e = {'id': _nextId++, ...k};
        (_kand[id] ??= []).add(e);
        return _ok(e);
      case 'POST comments':
        final text = '${k['text'] ?? ''}'.trim();
        if (text.isEmpty) return _fehler(400, 'Text erforderlich');
        final e = {
          'id': _nextId++,
          'user_name': 'Erika Muster',
          'text': text,
          'created_at': _iso(_jetzt),
          'eigener': true,
          'aenderbar': true,
        };
        (_komm[id] ??= []).add(e);
        return _ok(e);
      case 'POST attachments':
        final a = {
          'id': _nextId++,
          'target_type': k['target_type'],
          'target_id': k['target_id'],
          'doc_path': k['doc_path'],
          'oeffentlich': false,
        };
        _anhang.add(a);
        return _ok(a);
    }
    // /timeline/:id, /candidates/:id, /comments/:id, /attachments/:id[/public]
    final r = rest.split('/');
    final nr = r.length > 1 ? int.tryParse(r[1]) : null;
    List<Map<String, dynamic>>? liste = switch (r.first) {
      'timeline' => _zeit[id],
      'candidates' => _kand[id],
      'comments' => _komm[id],
      'attachments' => _anhang,
      _ => null,
    };
    final eintrag = liste?.where((x) => x['id'] == nr).firstOrNull;
    if (eintrag == null) return _fehler(404, 'Nicht gefunden: $methode $pfad');
    if (methode == 'PUT' && r.length == 2) {
      if (r.first == 'comments') {
        if (eintrag['aenderbar'] != true) return _fehler(403, 'Eigene Kommentare lassen sich 15 Minuten lang ändern');
        eintrag['text'] = '${k['text']}'.trim();
        eintrag['bearbeitet_am'] = _iso(_jetzt);
      } else {
        // Teil-Update: nur gesendete Felder (L4)
        eintrag.addAll(k);
      }
      return _ok(eintrag);
    }
    if (methode == 'PUT' && r.length == 3 && r[2] == 'public') {
      eintrag['oeffentlich'] = k['oeffentlich'] == true;
      return _ok(eintrag);
    }
    if (methode == 'DELETE' && r.length == 2) {
      if (r.first == 'comments' && !bearbeiten && eintrag['aenderbar'] != true) {
        return _fehler(403, 'Eigene Kommentare lassen sich 15 Minuten lang löschen');
      }
      liste!.remove(eintrag);
      return _ok();
    }
    return _fehler(404, 'Nicht gefunden: $methode $pfad');
  }
}

class _Fest implements Zugangsquelle {
  @override
  Future<String?> zugangsToken() async => 'vorfuehrung';
  @override
  void zugangUngueltig() {}
}

/// Dateien der Vorfuehrung: ein winziges erfundenes PDF.
RosenwegDateien attrappeDateien() => RosenwegDateien(
  basis: 'https://beispiel.invalid',
  zugang: _Fest(),
  client: MockClient((r) async {
    if (r.url.path.startsWith('/api/documents/')) {
      return http.Response.bytes(_pdf(), 200, headers: {'content-type': 'application/pdf'});
    }
    return http.Response(jsonEncode({'error': 'Nicht gefunden.'}), 404);
  }),
);

/// Sitzung mit Vorfuehrdaten (main.dart, Tests, Bildschirmfotos).
RosenwegSitzung attrappeSitzung(RosenwegApp app, [Attrappe? a]) =>
    RosenwegSitzung(app, transport: a ?? Attrappe())..dateien = attrappeDateien();

Uint8List _pdf() => Uint8List.fromList(
  utf8.encode(
    '%PDF-1.1\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
    '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 100]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n',
  ),
);
