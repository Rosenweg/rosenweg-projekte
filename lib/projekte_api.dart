// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

/// Alle Aufrufe der App gegen die Haupt-API (rosenweg4303.ch), dieselben
/// Endpunkte wie projekte.html. Die Rechte prueft die API je Projekt
/// (api/lib/projekte-rechte.js); die App blendet nur aus, was ohnehin
/// abgelehnt wuerde.
class ProjekteApi {
  ProjekteApi(this.sitzung);
  final RosenwegSitzung sitzung;
  RosenwegApi get api => sitzung.api;

  static List<Map<String, dynamic>> _liste(Object? l) => [
    for (final e in l is List ? l : const [])
      if (e is Map<String, dynamic>) e,
  ];

  static String _p(String slug) => '/api/projects/${Uri.encodeComponent(slug)}';

  // ── Lesen ──

  /// Alle Projekte, die das Konto lesen darf. 403 = Mieter oder ohne Recht.
  Future<List<Projekt>> projekte() async {
    final j = await api.get('/api/projects');
    return [for (final e in _liste(j)) Projekt.aus(e)];
  }

  Future<ProjektDetail> projekt(String slug) async => ProjektDetail.aus(await api.objekt(_p(slug)));

  Future<AnlegeRechte> anlegeRechte() async {
    try {
      return AnlegeRechte.aus(await api.objekt('/api/projects-rechte'));
    } on ApiFehler catch (e) {
      if (e.status == 403 || e.status == 404) return const AnlegeRechte();
      rethrow;
    }
  }

  Future<List<Dokument>> dokumente(String slug) async {
    final j = await api.objekt('${_p(slug)}/dokumente');
    return [for (final e in _liste(j['dokumente'])) Dokument.aus(e)];
  }

  /// Datei laden (Vorschau, Teilen). Pfad wie `projekte/dach/timeline/3/offerte.pdf`.
  Future<DateiDaten> datei(String pfad, {Fortschritt? fortschritt}) => sitzung.dateien.herunterladen(
    '/api/documents/${pfad.split('/').map(Uri.encodeComponent).join('/')}',
    name: pfad.split('/').last,
    fortschritt: fortschritt,
  );

  // ── Projekt ──

  Future<Projekt> anlegen({
    required String titel,
    String? beschreibung,
    required ProjektStatus status,
    int? stweg,
  }) async {
    final j = await api.post('/api/projects', {
      'title': titel,
      'description': beschreibung,
      'status': status.wert,
      'stweg': stweg,
    });
    return Projekt.aus(j is Map<String, dynamic> ? j : const {});
  }

  Future<void> aendern(
    String slug, {
    String? titel,
    String? beschreibung,
    ProjektStatus? status,
    int? stweg,
    bool stwegAendern = false,
  }) => api.put(_p(slug), {
    'title': ?titel,
    'description': ?beschreibung,
    if (status != null) 'status': status.wert,
    if (stwegAendern) 'stweg': stweg,
  });

  Future<void> budget(String slug, {required double? betrag, int? warnPct}) =>
      api.put('${_p(slug)}/budget', {'budget_chf': betrag, 'budget_warnung_pct': ?warnPct});

  /// Oeffentlich schalten; einschalten nur mit Bestaetigung (api: bestaetigt).
  Future<void> oeffentlich(String slug, bool an) =>
      api.put('${_p(slug)}/public', {'public_access': an, if (an) 'bestaetigt': true});

  Future<void> loeschen(String slug) => api.delete(_p(slug), {'bestaetigt': true});

  // ── Zeitachse ──

  Future<void> zeitNeu(String slug, Map<String, Object?> felder) => api.post('${_p(slug)}/timeline', felder);

  /// Teil-Update: nur die gesendeten Felder aendern sich.
  Future<void> zeitAendern(String slug, int id, Map<String, Object?> felder) =>
      api.put('${_p(slug)}/timeline/$id', felder);

  Future<void> zeitLoeschen(String slug, int id) => api.delete('${_p(slug)}/timeline/$id');

  // ── Kandidaten ──

  Future<void> kandidatNeu(String slug, Map<String, Object?> felder) => api.post('${_p(slug)}/candidates', felder);

  Future<void> kandidatAendern(String slug, int id, Map<String, Object?> felder) =>
      api.put('${_p(slug)}/candidates/$id', felder);

  Future<void> kandidatLoeschen(String slug, int id) => api.delete('${_p(slug)}/candidates/$id');

  // ── Kommentare ──

  Future<void> kommentieren(String slug, String text) => api.post('${_p(slug)}/comments', {'text': text});

  Future<void> kommentarAendern(String slug, int id, String text) =>
      api.put('${_p(slug)}/comments/$id', {'text': text});

  Future<void> kommentarLoeschen(String slug, int id) => api.delete('${_p(slug)}/comments/$id');

  // ── Dateien ──

  /// Datei in den Ordner des Eintrags legen und mit ihm verknuepfen.
  /// [art] `timeline` oder `kandidaten`, [id] der Eintrag; ohne beides liegt sie nur im Projektordner.
  Future<void> hochladen(String slug, DateiDaten datei, {String? art, int? id, Fortschritt? fortschritt}) async {
    final ordner = art != null && id != null ? 'projekte/$slug/$art/$id/' : 'projekte/$slug/';
    final antwort = await sitzung.dateien.hochladen(
      '/api/documents/${ordner.split('/').map(Uri.encodeComponent).join('/')}${Uri.encodeComponent(datei.name)}',
      datei,
      methode: 'PUT',
      inhaltstyp: 'application/octet-stream',
      kopf: const {'If-None-Match': '*'},
      fortschritt: fortschritt,
    );
    // Die API bereinigt den Namen; verknuepft wird, was sie meldet
    final pfad = antwort is Map && antwort['path'] is String ? antwort['path'] as String : '$ordner${datei.name}';
    if (art != null && id != null) {
      await api.post('${_p(slug)}/attachments', {'target_type': art, 'target_id': id, 'doc_path': pfad});
    }
  }

  Future<void> dateiLoeschen(String pfad) =>
      api.delete('/api/documents/${pfad.split('/').map(Uri.encodeComponent).join('/')}');

  Future<void> anhangLoesen(String slug, int id) => api.delete('${_p(slug)}/attachments/$id');

  Future<void> anhangOeffentlich(String slug, int id, bool an) =>
      api.put('${_p(slug)}/attachments/$id/public', {'oeffentlich': an, if (an) 'bestaetigt': true});
}
