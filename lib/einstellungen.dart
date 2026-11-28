// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Welche Benachrichtigungen die Person will (Entscheid P9: abschaltbar).
/// Gemerkt im App-Speicher des Geraets, nie auf dem Server. Je Projekt
/// laesst sich zusaetzlich alles stumm schalten.
class HinweisEinstellungen {
  HinweisEinstellungen({
    this.neueProjekte = true,
    this.statuswechsel = true,
    this.kommentare = true,
    this.budget = true,
    Set<String>? stumm,
  }) : stumm = stumm ?? {};

  factory HinweisEinstellungen.aus(Object? j) {
    if (j is! Map) return HinweisEinstellungen();
    bool an(String k) => j[k] != false;
    return HinweisEinstellungen(
      neueProjekte: an('neu'),
      statuswechsel: an('status'),
      kommentare: an('kommentar'),
      budget: an('budget'),
      stumm: {for (final s in j['stumm'] is List ? j['stumm'] as List : const []) '$s'},
    );
  }

  static const schluessel = 'hinweise';

  bool neueProjekte;
  bool statuswechsel;
  bool kommentare;
  bool budget;
  final Set<String> stumm;

  Map<String, Object?> get json => {
    'neu': neueProjekte,
    'status': statuswechsel,
    'kommentar': kommentare,
    'budget': budget,
    'stumm': stumm.toList()..sort(),
  };

  static Future<HinweisEinstellungen> laden(AppSpeicher s) async => HinweisEinstellungen.aus(await s.lesen(schluessel));

  Future<void> speichern(AppSpeicher s) => s.schreiben(schluessel, json);
}
