// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../einstellungen.dart';

/// Welche Benachrichtigungen kommen (Entscheid P9). Gilt nur auf diesem
/// Geraet. Abschnitt der Einstellungsseite der Basis (Konto-Menue →
/// „Einstellungen“).
class HinweiseAbschnitt extends StatefulWidget {
  const HinweiseAbschnitt({super.key, this.speicher});

  /// Fuer Tests; sonst der Speicher der App.
  final AppSpeicher? speicher;

  @override
  State<HinweiseAbschnitt> createState() => _HinweiseAbschnittState();
}

class _HinweiseAbschnittState extends State<HinweiseAbschnitt> {
  HinweisEinstellungen? _e;
  AppSpeicher? _sp;

  @override
  void initState() {
    super.initState();
    () async {
      final sp = widget.speicher ?? await AppSpeicher.app();
      final e = await HinweisEinstellungen.laden(sp);
      if (mounted) {
        setState(() {
          _sp = sp;
          _e = e;
        });
      }
    }();
  }

  Future<void> _aendern(void Function(HinweisEinstellungen e) tun) async {
    final e = _e!;
    setState(() => tun(e));
    await e.speichern(_sp!);
  }

  @override
  Widget build(BuildContext context) {
    final e = _e;
    final t = Theme.of(context).textTheme;
    return EinstellungsAbschnitt(
      titel: 'Meldungen',
      symbol: Icons.notifications_outlined,
      erklaerung: 'Die App schaut im Hintergrund nach, was sich bei Ihren Projekten getan hat '
          '(auf dem Handy etwa alle 15 Minuten, am Computer solange die App läuft). Sie bekommen nur Meldungen zu Projekten, die Sie sehen dürfen.',
      zeilen: e == null
          ? const [LadeAnzeige()]
          : [
              EinstellungsSchalter(
                titel: 'Neues Projekt',
                wert: e.neueProjekte,
                onChanged: (v) => _aendern((e) => e.neueProjekte = v),
              ),
              EinstellungsSchalter(
                titel: 'Neuer Stand eines Projekts',
                untertitel: 'z. B. von „Geplant“ auf „Aktiv“',
                wert: e.statuswechsel,
                onChanged: (v) => _aendern((e) => e.statuswechsel = v),
              ),
              EinstellungsSchalter(
                titel: 'Neuer Kommentar',
                wert: e.kommentare,
                onChanged: (v) => _aendern((e) => e.kommentare = v),
              ),
              EinstellungsSchalter(
                titel: 'Budget-Warnung',
                untertitel: 'Nur für Projekte, die Sie bearbeiten: die Warnschwelle des Budgets ist erreicht',
                wert: e.budget,
                onChanged: (v) => _aendern((e) => e.budget = v),
              ),
              if (e.stumm.isNotEmpty) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Stumm geschaltete Projekte', style: t.titleSmall),
                ),
                for (final s in e.stumm.toList()..sort())
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s),
                    trailing: TextButton(onPressed: () => _aendern((e) => e.stumm.remove(s)), child: const Text('Wieder an')),
                  ),
              ],
            ],
    );
  }
}
