// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import '../daten.dart';
import '../projekte_api.dart';
import 'bausteine.dart';

/// Sprung nach Rosenweg Unterlagen ueber die stabile Kennung der Datei
/// (`rosenweg://unterlagen/datei/<kennung>`, Entscheid P6). Die Kennung bleibt,
/// auch wenn die Datei verschoben wird.
Uri? unterlagenLink(String? kennung) {
  if (kennung == null || !RegExp(r'^[A-Za-z0-9_-]{12}$').hasMatch(kennung)) return null;
  return Uri.parse('rosenweg://unterlagen/datei/$kennung');
}

Future<bool> inUnterlagenOeffnen(BuildContext context, String? kennung) async {
  final u = unterlagenLink(kennung);
  var ok = false;
  if (u != null) {
    try {
      ok = await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (e) {
      Protokoll.schreiben('Unterlagen oeffnen', e);
    }
  }
  if (!ok && context.mounted) {
    zeigeMeldung(context, 'Rosenweg Unterlagen ist auf diesem Gerät nicht installiert.', fehler: true);
  }
  return ok;
}

IconData dateiSymbol(String name) {
  final e = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  return switch (e) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'png' || 'jpg' || 'jpeg' || 'gif' || 'bmp' || 'tif' || 'tiff' => Icons.image_outlined,
    'xlsx' || 'xls' || 'csv' || 'ods' => Icons.table_chart_outlined,
    'docx' || 'doc' || 'odt' => Icons.description_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

/// Datei(en) waehlen, hochladen und mit einem Eintrag verknuepfen.
/// Ohne [art] und [id] landen sie im Projektordner.
class DateiAnhaengenKnopf extends StatelessWidget {
  const DateiAnhaengenKnopf({
    super.key,
    required this.api,
    required this.slug,
    this.art,
    this.id,
    required this.geaendert,
    this.text = 'Datei anhängen',
    this.gefuellt = false,
  });
  final ProjekteApi api;
  final String slug;
  final String? art;
  final int? id;
  final Future<void> Function() geaendert;
  final String text;
  final bool gefuellt;

  Future<void> _hochladen(BuildContext context) async {
    final dateien = await dateienWaehlen(context, mehrere: true, hoechstens: 50 * 1024 * 1024, titel: text);
    if (dateien.isEmpty || !context.mounted) return;
    try {
      for (final x in dateien) {
        if (!context.mounted) return;
        await mitFortschritt(
          context,
          '„${x.name}“ wird hochgeladen',
          (f) => api.hochladen(slug, x, art: art, id: id, fortschritt: f),
        );
      }
      if (context.mounted) {
        zeigeMeldung(context, dateien.length == 1 ? 'Datei hochgeladen.' : '${dateien.length} Dateien hochgeladen.');
      }
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
    await geaendert();
  }

  @override
  Widget build(BuildContext context) => gefuellt
      ? FilledButton.icon(onPressed: () => _hochladen(context), icon: const Icon(Icons.attach_file), label: Text(text))
      : TextButton.icon(
          onPressed: () => _hochladen(context),
          icon: const Icon(Icons.attach_file, size: 18),
          label: Text(text),
        );
}

/// Angehaengte Dateien eines Eintrags als kleine Chips; antippen = ansehen.
class DateiChips extends StatelessWidget {
  const DateiChips({
    super.key,
    required this.anhaenge,
    required this.dokumente,
    required this.api,
    required this.sitzung,
    required this.slug,
    required this.bearbeiten,
    required this.projektOeffentlich,
    required this.geaendert,
  });
  final List<Anhang> anhaenge;
  final List<Dokument> dokumente;
  final ProjekteApi api;
  final RosenwegSitzung sitzung;
  final String slug;
  final bool bearbeiten;
  final bool projektOeffentlich;
  final Future<void> Function() geaendert;

  @override
  Widget build(BuildContext context) {
    if (anhaenge.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 2,
        children: [
          for (final a in anhaenge)
            ActionChip(
              avatar: Icon(dateiSymbol(a.name), size: 16),
              label: Text(a.name),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DateiSeite(
                    api: api,
                    sitzung: sitzung,
                    name: a.name,
                    pfad: a.pfad,
                    kennung: a.kennung ?? dokumente.where((x) => x.pfad == a.pfad).map((x) => x.kennung).firstOrNull,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Eine Datei in der Liste "Unterlagen" mit Menue fuer Bearbeitende.
class DateiKachel extends StatelessWidget {
  const DateiKachel({
    super.key,
    required this.name,
    required this.pfad,
    this.groesse,
    this.kennung,
    this.untertitel,
    this.oeffentlich = false,
    this.anhangId,
    this.projektOeffentlich = false,
    required this.api,
    required this.sitzung,
    required this.slug,
    required this.bearbeiten,
    required this.geaendert,
  });
  final String name;
  final String pfad;
  final int? groesse;
  final String? kennung;
  final String? untertitel;
  final bool oeffentlich;

  /// Id der Verknuepfung (Anhang); null = nur im Projektordner.
  final int? anhangId;
  final bool projektOeffentlich;
  final ProjekteApi api;
  final RosenwegSitzung sitzung;
  final String slug;
  final bool bearbeiten;
  final Future<void> Function() geaendert;

  Future<void> _tun(BuildContext context, Future<void> Function() a, [String? ok]) async {
    try {
      await a();
      if (ok != null && context.mounted) zeigeMeldung(context, ok);
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
    await geaendert();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(dateiSymbol(name)),
      title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([?untertitel, if (groesse != null) groesseText(groesse!)].join(' · ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (oeffentlich) const Schild('Öffentlich', Color(0xFF92400E)),
          if (bearbeiten)
            PopupMenuButton<String>(
              tooltip: 'Mehr',
              onSelected: (w) async {
                switch (w) {
                  case 'oeffentlich':
                    if (!oeffentlich &&
                        !await frage(
                          context,
                          'Datei öffentlich freigeben?',
                          'Bei einem öffentlichen Projekt kann jede Person im Internet diese Datei abrufen, auch ohne Anmeldung.',
                          ja: 'Freigeben',
                          gefaehrlich: true,
                        )) {
                      return;
                    }
                    if (context.mounted) {
                      await _tun(context, () => api.anhangOeffentlich(slug, anhangId!, !oeffentlich));
                    }
                  case 'loesen':
                    await _tun(
                      context,
                      () => api.anhangLoesen(slug, anhangId!),
                      'Die Verknüpfung ist gelöst. Die Datei bleibt im Projektordner.',
                    );
                  case 'loeschen':
                    if (await loeschenBestaetigen(
                      context,
                      'Datei „$name“',
                      text: 'Die Datei wird aus dem Projektordner gelöscht. Frühere Fassungen bleiben 30 Tage im Papierkorb.',
                    )) {
                      if (context.mounted) await _tun(context, () => api.dateiLoeschen(pfad), 'Datei gelöscht.');
                    }
                }
              },
              itemBuilder: (_) => [
                if (anhangId != null)
                  PopupMenuItem(
                    value: 'oeffentlich',
                    child: Text(oeffentlich ? 'Nicht mehr öffentlich' : 'Öffentlich freigeben …'),
                  ),
                if (anhangId != null) const PopupMenuItem(value: 'loesen', child: Text('Verknüpfung lösen')),
                const PopupMenuItem(value: 'loeschen', child: Text('Datei löschen …')),
              ],
            ),
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DateiSeite(api: api, sitzung: sitzung, name: name, pfad: pfad, kennung: kennung),
        ),
      ),
    ),
  );
}

/// Vorschau einer Datei: PDF und Bilder in der App, sonst Teilen/Speichern.
/// Auf geteilten Telefonen bleibt nichts auf dem Geraet: nur der Sprung nach
/// Rosenweg Unterlagen (Entscheid P11).
class DateiSeite extends StatelessWidget {
  const DateiSeite({
    super.key,
    required this.api,
    required this.sitzung,
    required this.name,
    required this.pfad,
    this.kennung,
  });
  final ProjekteApi api;
  final RosenwegSitzung sitzung;
  final String name;
  final String pfad;
  final String? kennung;

  @override
  Widget build(BuildContext context) {
    final endung = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final bild = const {'png', 'jpg', 'jpeg', 'gif', 'bmp'}.contains(endung);
    final unterlagen = unterlagenLink(kennung) != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(name, overflow: TextOverflow.ellipsis),
        actions: [
          if (unterlagen)
            IconButton(
              tooltip: 'In Unterlagen öffnen',
              icon: const Icon(Icons.folder_open_outlined),
              onPressed: () => inUnterlagenOeffnen(context, kennung),
            ),
        ],
      ),
      body: SafeArea(
        child: sitzung.geteiltesTelefon
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(dateiSymbol(name), size: 48),
                      const SizedBox(height: 12),
                      const Text(
                        'Auf einem geteilten Telefon wird nichts heruntergeladen. Öffne die Datei in Rosenweg Unterlagen.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      if (unterlagen)
                        FilledButton.icon(
                          onPressed: () => inUnterlagenOeffnen(context, kennung),
                          icon: const Icon(Icons.folder_open_outlined),
                          label: const Text('In Unterlagen öffnen'),
                        ),
                    ],
                  ),
                ),
              )
            : Laden<DateiDaten>(
                laden: () => api.datei(pfad),
                fertig: (context, daten, _) {
                  if (endung == 'pdf') return PdfAnsicht(daten: daten.bytes, name: name);
                  return Column(
                    children: [
                      Expanded(
                        child: bild
                            ? InteractiveViewer(
                                child: Center(
                                  child: Image.memory(
                                    daten.bytes,
                                    errorBuilder: (_, _, _) => const Text('Das Bild lässt sich nicht anzeigen.'),
                                  ),
                                ),
                              )
                            : Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(dateiSymbol(name), size: 48),
                                    const SizedBox(height: 8),
                                    Text('${groesseText(daten.groesse)} · keine Vorschau für diesen Dateityp'),
                                  ],
                                ),
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Wrap(
                          spacing: 12,
                          children: [
                            FilledButton.icon(
                              onPressed: () => dateiTeilen(context, daten),
                              icon: const Icon(Icons.ios_share),
                              label: const Text('Teilen'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => dateiSpeichern(context, daten),
                              icon: const Icon(Icons.save_alt),
                              label: const Text('Speichern'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}
