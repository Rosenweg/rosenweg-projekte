// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../projekte_api.dart';

/// Seite mit Titel und einem Formular (ein Bildschirm je Formular).
class _FormularRahmen extends StatelessWidget {
  const _FormularRahmen({required this.titel, required this.kind});
  final String titel;
  final Widget kind;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(titel)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: kind),
      ),
    ),
  );
}

String? _leer(String s) => s.trim().isEmpty ? null : s.trim();

/// Projekt anlegen oder bearbeiten. Liefert beim Anlegen das Kuerzel des
/// neuen Projekts, beim Bearbeiten 'geaendert'.
class ProjektFormular extends StatefulWidget {
  const ProjektFormular({super.key, required this.api, required this.rechte, this.projekt});
  final ProjekteApi api;
  final AnlegeRechte rechte;
  final Projekt? projekt;

  @override
  State<ProjektFormular> createState() => _ProjektFormularState();
}

class _ProjektFormularState extends State<ProjektFormular> {
  late final _titel = TextEditingController(text: widget.projekt?.titel);
  late final _beschreibung = TextEditingController(text: widget.projekt?.beschreibung);
  late ProjektStatus _status = widget.projekt?.status ?? ProjektStatus.geplant;
  late int? _stweg = widget.projekt != null ? widget.projekt!.stweg : widget.rechte.optionen.keys.first;

  @override
  void dispose() {
    _titel.dispose();
    _beschreibung.dispose();
    super.dispose();
  }

  Map<int?, String> get _optionen {
    final o = {...widget.rechte.optionen};
    final p = widget.projekt;
    if (p != null && !o.containsKey(p.stweg)) o[p.stweg] = stwegText(p.stweg);
    return o;
  }

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    final neu = widget.projekt == null;
    final optionen = _optionen;
    return _FormularRahmen(
      titel: neu ? 'Neues Projekt' : 'Projekt bearbeiten',
      kind: RosenwegFormular(
        speichernText: neu ? 'Projekt anlegen' : 'Speichern',
        gespeichertText: null,
        speichern: () async {
          if (neu) {
            final p = await widget.api.anlegen(
              titel: _titel.text.trim(),
              beschreibung: _leer(_beschreibung.text),
              status: _status,
              stweg: _stweg,
            );
            if (mounted) nav.pop(p.slug);
          } else {
            final p = widget.projekt!;
            await widget.api.aendern(
              p.slug,
              titel: _titel.text.trim(),
              beschreibung: _beschreibung.text.trim(),
              status: _status,
              stweg: _stweg,
              stwegAendern: _stweg != p.stweg,
            );
            if (mounted) nav.pop('geaendert');
          }
        },
        felder: [
          TextFeld(name: 'title', titel: 'Titel', controller: _titel, pflicht: true, pruefen: Pruefen.hoechstens(150)),
          TextFeld(
            name: 'description',
            titel: 'Beschreibung',
            controller: _beschreibung,
            zeilen: 4,
            pruefen: Pruefen.hoechstens(5000),
          ),
          AuswahlFeld<ProjektStatus>(
            titel: 'Stand',
            optionen: {for (final s in ProjektStatus.values) s: s.text},
            wert: _status,
            geaendert: (v) => setState(() => _status = v ?? _status),
          ),
          if (optionen.length > 1)
            AuswahlFeld<int?>(
              titel: 'Für wen',
              optionen: optionen,
              wert: _stweg,
              geaendert: (v) => setState(() => _stweg = v),
              hinweis: 'Eine STWEG oder die ganze Kooperation. Wer das Projekt sieht, richtet sich danach.',
            )
          else
            Text('Für: ${optionen.values.first}', style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Eintrag der Zeitachse anlegen oder bearbeiten (Datum, Uhrzeit, Ort, "als Termin").
/// Liefert true, wenn sich etwas geaendert hat.
class ZeitFormular extends StatefulWidget {
  const ZeitFormular({super.key, required this.api, required this.slug, this.eintrag, this.terminMoeglich = true});
  final ProjekteApi api;
  final String slug;
  final ZeitEintrag? eintrag;
  final bool terminMoeglich;

  @override
  State<ZeitFormular> createState() => _ZeitFormularState();
}

class _ZeitFormularState extends State<ZeitFormular> {
  late final _titel = TextEditingController(text: widget.eintrag?.titel);
  late final _beschreibung = TextEditingController(text: widget.eintrag?.beschreibung);
  late final _ort = TextEditingController(text: widget.eintrag?.ort);
  late DateTime? _datum = widget.eintrag?.datum;
  late TimeOfDay? _zeit = _zeitAus(widget.eintrag?.uhrzeit);
  late bool _erledigt = widget.eintrag?.erledigt ?? false;
  late bool _alsTermin = widget.eintrag?.alsTermin ?? false;

  static TimeOfDay? _zeitAus(String? s) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s ?? '');
    return m == null ? null : TimeOfDay(hour: int.parse(m.group(1)!), minute: int.parse(m.group(2)!));
  }

  @override
  void dispose() {
    _titel.dispose();
    _beschreibung.dispose();
    _ort.dispose();
    super.dispose();
  }

  String _isoDatum(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    final e = widget.eintrag;
    return _FormularRahmen(
      titel: e == null ? 'Neuer Eintrag' : 'Eintrag bearbeiten',
      kind: RosenwegFormular(
        gespeichertText: null,
        weitereKnoepfe: [
          if (e != null)
            TextButton.icon(
              onPressed: () async {
                if (!await loeschenBestaetigen(
                  context,
                  'Eintrag „${e.titel}“',
                  text: 'Auch der Termin in Rosenweg Termine verschwindet.',
                )) {
                  return;
                }
                try {
                  await widget.api.zeitLoeschen(widget.slug, e.id);
                  if (context.mounted) Navigator.of(context).pop(true);
                } catch (x) {
                  if (context.mounted) zeigeMeldung(context, fehlerText(x), fehler: true);
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Löschen'),
            ),
        ],
        speichern: () async {
          final felder = <String, Object?>{
            'datum': _isoDatum(_datum!),
            'titel': _titel.text.trim(),
            'beschreibung': _beschreibung.text.trim(),
            'uhrzeit': _zeit == null ? '' : zeitText(_zeit!),
            'ort': _ort.text.trim(),
            'erledigt': _erledigt,
            'als_termin': _alsTermin,
          };
          if (e == null) {
            await widget.api.zeitNeu(widget.slug, felder);
          } else {
            await widget.api.zeitAendern(widget.slug, e.id, felder);
          }
          if (mounted) nav.pop(true);
        },
        felder: [
          TextFeld(name: 'titel', titel: 'Titel', controller: _titel, pflicht: true, pruefen: Pruefen.hoechstens(255)),
          DatumFeld(
            name: 'datum',
            titel: 'Datum',
            wert: _datum,
            pflicht: true,
            geaendert: (d) => setState(() => _datum = d),
          ),
          ZeitFeld(titel: 'Uhrzeit (wenn es eine gibt)', wert: _zeit, geaendert: (z) => setState(() => _zeit = z)),
          TextFeld(name: 'ort', titel: 'Ort', controller: _ort, pruefen: Pruefen.hoechstens(255)),
          TextFeld(name: 'beschreibung', titel: 'Beschreibung', controller: _beschreibung, zeilen: 3),
          if (widget.terminMoeglich)
            SchalterFeld(
              titel: 'Als Termin zeigen',
              erklaerung: 'Der Eintrag erscheint auch in Rosenweg Termine (Kalender der STWEG).',
              wert: _alsTermin,
              geaendert: (v) => setState(() => _alsTermin = v),
            ),
          if (e != null)
            SchalterFeld(titel: 'Erledigt', wert: _erledigt, geaendert: (v) => setState(() => _erledigt = v)),
        ],
      ),
    );
  }
}

/// Kandidat (Firma mit Offerte) anlegen oder bearbeiten. Liefert true bei Aenderung.
class KandidatFormular extends StatefulWidget {
  const KandidatFormular({super.key, required this.api, required this.slug, this.kandidat});
  final ProjekteApi api;
  final String slug;
  final Kandidat? kandidat;

  @override
  State<KandidatFormular> createState() => _KandidatFormularState();
}

class _KandidatFormularState extends State<KandidatFormular> {
  late final _name = TextEditingController(text: widget.kandidat?.name);
  late final _kontakt = TextEditingController(text: widget.kandidat?.kontakt);
  late final _telefon = TextEditingController(text: widget.kandidat?.telefon);
  late final _email = TextEditingController(text: widget.kandidat?.email);
  late final _web = TextEditingController(text: widget.kandidat?.webseite);
  late final _details = TextEditingController(text: widget.kandidat?.details);
  late final _notizen = TextEditingController(text: widget.kandidat?.notizen);
  late int? _rappen = widget.kandidat?.betrag == null ? null : (widget.kandidat!.betrag! * 100).round();
  late String _status = widget.kandidat?.status ?? 'angefragt';
  late int? _bewertung = widget.kandidat?.bewertung;

  @override
  void dispose() {
    for (final c in [_name, _kontakt, _telefon, _email, _web, _details, _notizen]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    final k = widget.kandidat;
    return _FormularRahmen(
      titel: k == null ? 'Neue Offerte' : 'Offerte bearbeiten',
      kind: RosenwegFormular(
        gespeichertText: null,
        weitereKnoepfe: [
          if (k != null)
            TextButton.icon(
              onPressed: () async {
                if (!await loeschenBestaetigen(
                  context,
                  '„${k.name}“',
                  text: 'Die Offerte wird gelöscht. Angehängte Dateien bleiben im Projektordner.',
                )) {
                  return;
                }
                try {
                  await widget.api.kandidatLoeschen(widget.slug, k.id);
                  if (context.mounted) Navigator.of(context).pop(true);
                } catch (x) {
                  if (context.mounted) zeigeMeldung(context, fehlerText(x), fehler: true);
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Löschen'),
            ),
        ],
        speichern: () async {
          final felder = <String, Object?>{
            'name': _name.text.trim(),
            'kontakt': _kontakt.text.trim(),
            'telefon': _telefon.text.trim(),
            'email': _email.text.trim(),
            'webseite': _web.text.trim(),
            'offerte_betrag': _rappen == null ? null : _rappen! / 100,
            'offerte_details': _details.text.trim(),
            'bewertung': _bewertung,
            'status': _status,
            'notizen': _notizen.text.trim(),
          };
          if (k == null) {
            await widget.api.kandidatNeu(widget.slug, felder);
          } else {
            await widget.api.kandidatAendern(widget.slug, k.id, felder);
          }
          if (mounted) nav.pop(true);
        },
        felder: [
          TextFeld(name: 'name', titel: 'Firma', controller: _name, pflicht: true),
          AuswahlFeld<String>(
            titel: 'Stand',
            optionen: Kandidat.stati,
            wert: Kandidat.stati.containsKey(_status) ? _status : null,
            geaendert: (v) => setState(() => _status = v ?? _status),
          ),
          BetragFeld(name: 'offerte_betrag', titel: 'Offertbetrag', rappen: _rappen, geaendert: (v) => _rappen = v),
          TextFeld(name: 'offerte_details', titel: 'Was die Offerte umfasst', controller: _details, zeilen: 3),
          AuswahlFeld<int?>(
            titel: 'Bewertung',
            optionen: {null: 'Keine', for (var i = 1; i <= 5; i++) i: '$i von 5'},
            wert: _bewertung,
            geaendert: (v) => setState(() => _bewertung = v),
          ),
          TextFeld(name: 'kontakt', titel: 'Kontaktperson', controller: _kontakt),
          TextFeld(name: 'telefon', titel: 'Telefon', controller: _telefon, tastatur: TextInputType.phone),
          TextFeld(
            name: 'email',
            titel: 'E-Mail',
            controller: _email,
            tastatur: TextInputType.emailAddress,
            pruefen: Pruefen.email,
          ),
          TextFeld(name: 'webseite', titel: 'Webseite', controller: _web, tastatur: TextInputType.url),
          TextFeld(name: 'notizen', titel: 'Notizen (intern)', controller: _notizen, zeilen: 3),
        ],
      ),
    );
  }
}

/// Budget und Warnschwelle. Liefert true bei Aenderung.
class BudgetFormular extends StatefulWidget {
  const BudgetFormular({super.key, required this.api, required this.projekt});
  final ProjekteApi api;
  final Projekt projekt;

  @override
  State<BudgetFormular> createState() => _BudgetFormularState();
}

class _BudgetFormularState extends State<BudgetFormular> {
  late int? _rappen = widget.projekt.budgetChf == null ? null : (widget.projekt.budgetChf! * 100).round();
  late final _warn = TextEditingController(text: '${widget.projekt.warnPct ?? 80}');

  @override
  void dispose() {
    _warn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = Navigator.of(context);
    return _FormularRahmen(
      titel: 'Budget',
      kind: RosenwegFormular(
        gespeichertText: null,
        speichern: () async {
          await widget.api.budget(
            widget.projekt.slug,
            betrag: _rappen == null ? null : _rappen! / 100,
            warnPct: int.tryParse(_warn.text.trim()),
          );
          if (mounted) nav.pop(true);
        },
        felder: [
          BetragFeld(
            name: 'budget_chf',
            titel: 'Budget',
            rappen: _rappen,
            geaendert: (v) => _rappen = v,
            hinweis: 'Leer = kein Budget.',
          ),
          TextFeld(
            name: 'budget_warnung_pct',
            titel: 'Warnen ab (Prozent)',
            controller: _warn,
            tastatur: TextInputType.number,
            hinweis: 'Ab dieser Auslastung melden wir es den Bearbeitenden.',
            pruefen: (v) {
              final n = int.tryParse((v ?? '').trim());
              return n == null || n < 0 || n > 100 ? 'Eine Zahl von 0 bis 100.' : null;
            },
          ),
        ],
      ),
    );
  }
}
