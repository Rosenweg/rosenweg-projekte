// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../einstellungen.dart';

/// Welche Benachrichtigungen kommen (Entscheid P9). Gilt nur auf diesem Geraet.
class HinweiseSeite extends StatefulWidget {
  const HinweiseSeite({super.key, this.speicher});

  /// Fuer Tests; sonst der Speicher der App.
  final AppSpeicher? speicher;

  @override
  State<HinweiseSeite> createState() => _HinweiseSeiteState();
}

class _HinweiseSeiteState extends State<HinweiseSeite> {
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
    if (e == null) return const LadeAnzeige();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            'Die App schaut im Hintergrund nach, was sich bei deinen Projekten getan hat '
            '(auf dem Handy etwa alle 15 Minuten, am Computer solange die App läuft). Du bekommst nur Meldungen zu Projekten, die du sehen darfst.',
            style: t.bodyMedium?.copyWith(color: f.onSurfaceVariant),
          ),
        ),
        SwitchListTile(
          title: const Text('Neues Projekt'),
          value: e.neueProjekte,
          onChanged: (v) => _aendern((e) => e.neueProjekte = v),
        ),
        SwitchListTile(
          title: const Text('Neuer Stand eines Projekts'),
          subtitle: const Text('z. B. von „Geplant“ auf „Aktiv“'),
          value: e.statuswechsel,
          onChanged: (v) => _aendern((e) => e.statuswechsel = v),
        ),
        SwitchListTile(
          title: const Text('Neuer Kommentar'),
          value: e.kommentare,
          onChanged: (v) => _aendern((e) => e.kommentare = v),
        ),
        SwitchListTile(
          title: const Text('Budget-Warnung'),
          subtitle: const Text('Nur für Projekte, die du bearbeitest: die Warnschwelle des Budgets ist erreicht'),
          value: e.budget,
          onChanged: (v) => _aendern((e) => e.budget = v),
        ),
        if (e.stumm.isNotEmpty) ...[
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('Stumm geschaltete Projekte', style: t.titleSmall),
          ),
          for (final s in e.stumm.toList()..sort())
            ListTile(
              title: Text(s),
              trailing: TextButton(onPressed: () => _aendern((e) => e.stumm.remove(s)), child: const Text('Wieder an')),
            ),
        ],
      ],
    );
  }
}
