// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import '../daten.dart';

/// Status eines Projekts als farbiges Schild.
class StatusSchild extends StatelessWidget {
  const StatusSchild(this.status, {super.key});
  final ProjektStatus status;

  @override
  Widget build(BuildContext context) => Schild(status.text, status.farbe);
}

/// Kleines Schild mit Farbe (Status, STWEG, Neu).
class Schild extends StatelessWidget {
  const Schild(this.text, this.farbe, {super.key});
  final String text;
  final Color farbe;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: farbe.withValues(alpha: 0.1),
      border: Border.all(color: farbe.withValues(alpha: 0.5)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: TextStyle(color: farbe, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

/// Welche STWEG: neutral grau.
class StwegSchild extends StatelessWidget {
  const StwegSchild(this.stweg, {super.key});
  final int? stweg;

  @override
  Widget build(BuildContext context) => Schild(stwegText(stweg), Theme.of(context).colorScheme.onSurfaceVariant);
}

/// Budget als Balken mit Warnfarbe. [prozent] null = kein Budget.
class BudgetBalken extends StatelessWidget {
  const BudgetBalken({super.key, required this.budget, required this.verbraucht, this.warnPct = 80});
  final double? budget;
  final double verbraucht;
  final int warnPct;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final b = budget;
    if (b == null || b <= 0) {
      return Text('Kein Budget festgelegt. Bisherige Auslagen: ${frankenText(verbraucht)}', style: t.bodyMedium);
    }
    final p = verbraucht / b * 100;
    final farbe = p >= 100 ? f.error : (p >= warnPct ? const Color(0xFFB45309) : const Color(0xFF065F46));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text('${frankenText(verbraucht)} von ${frankenText(b)}', style: t.titleSmall)),
            Text('${p.round()} %', style: t.titleSmall?.copyWith(color: farbe)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (p / 100).clamp(0, 1),
            minHeight: 10,
            color: farbe,
            backgroundColor: f.surfaceContainerHighest,
            semanticsLabel: 'Budget zu ${p.round()} Prozent verbraucht',
          ),
        ),
        if (p >= warnPct)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              p >= 100 ? 'Das Budget ist aufgebraucht.' : 'Die Warnschwelle von $warnPct % ist erreicht.',
              style: t.bodySmall?.copyWith(color: farbe),
            ),
          ),
      ],
    );
  }
}

/// Laedt einmal und zeigt Laden, Fehler mit "Nochmals" oder das Ergebnis.
class Laden<T> extends StatefulWidget {
  const Laden({super.key, required this.laden, required this.fertig});
  final Future<T> Function() laden;
  final Widget Function(BuildContext context, T wert, Future<void> Function() neu) fertig;

  @override
  State<Laden<T>> createState() => _LadenState<T>();
}

class _LadenState<T> extends State<Laden<T>> {
  late Future<T> _f = widget.laden();

  Future<void> _neu() async {
    final f = widget.laden();
    setState(() => _f = f);
    await f.then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _f,
    builder: (context, s) {
      if (s.hasError) return FehlerAnzeige(text: fehlerText(s.error!), nochmals: () => unawaited(_neu()));
      if (s.connectionState != ConnectionState.done && !s.hasData) return const LadeAnzeige();
      return widget.fertig(context, s.data as T, _neu);
    },
  );
}

/// Ein Web-Link im Browser oeffnen; false, wenn es nicht ging.
Future<bool> imBrowser(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (e) {
    Protokoll.schreiben('Link oeffnen: $url', e);
    return false;
  }
}

/// Adresse der Webseite des Portals.
const webBasis = 'https://www.rosenweg4303.ch';

/// Öffentliche Seite eines Projekts (ohne Anmeldung, nur Freigegebenes).
String oeffentlicheProjektAdresse(String slug) => '$webBasis/projekt.html?p=${Uri.encodeQueryComponent(slug)}';

/// Leerer Zustand: Symbol und ein Satz.
class Leer extends StatelessWidget {
  const Leer(this.text, {super.key, this.symbol = Icons.inbox_outlined});
  final String text;
  final IconData symbol;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(symbol, size: 40, color: f.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: f.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
