// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_projekte/abfrage.dart';
import 'package:rosenweg_projekte/app.dart';
import 'package:rosenweg_projekte/attrappe.dart';
import 'package:rosenweg_projekte/daten.dart';
import 'package:rosenweg_projekte/einstellungen.dart';
import 'package:rosenweg_projekte/projekte_api.dart';
import 'package:rosenweg_projekte/seiten/bausteine.dart';
import 'package:rosenweg_projekte/seiten/dateien.dart';
import 'package:rosenweg_projekte/seiten/haupt.dart';

Future<void> ruhig(WidgetTester t) async {
  await t.pump();
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);
  setUp(() {
    Benachrichtigung.attrappe = [];
    AppVerweise.attrappe = const Stream.empty();
  });

  Future<({Attrappe a, RosenwegSitzung s})> zeigen(
    WidgetTester t, {
    Rolle rolle = Rolle.ausschuss,
    bool geteilt = false,
    Size groesse = const Size(412, 900),
    AppSpeicher? speicher,
  }) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe(rolle: rolle);
    final s = attrappeSitzung(appAngaben, a)..geteiltesTelefon = geteilt;
    await s.starten();
    await t.pumpWidget(
      RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(sitzung: s, speicher: speicher ?? AppSpeicher.imSpeicher()),
      ),
    );
    await ruhig(t);
    return (a: a, s: s);
  }

  /// Reiter antippen (bei schmalem Bildschirm erst hinscrollen).
  Future<void> tab(WidgetTester t, String name) async {
    final f = find.descendant(of: find.byType(TabBar), matching: find.textContaining(name));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await ruhig(t);
  }

  Future<void> projektOeffnen(WidgetTester t, String titel) async {
    await t.tap(find.text(titel));
    await ruhig(t);
  }

  testWidgets('Einstellungen: Meldungen im Konto-Menue, gespeichert', (t) async {
    final sp = AppSpeicher.imSpeicher();
    await zeigen(t, speicher: sp);
    expect(find.byType(NavigationBar), findsNothing, reason: 'Meldungen sind kein Reiter mehr');
    await einstellungenOeffnen(t);
    await zeile(t, find.text('Budget-Warnung'));
    expect(find.text('Neuer Stand eines Projekts'), findsOneWidget);
    await t.tap(find.text('Neuer Kommentar'));
    await t.pumpAndSettle();
    expect((await HinweisEinstellungen.laden(sp)).kommentare, isFalse);
  });

  group('Liste', () {
    testWidgets('Ausschuss STWEG 3: eigene STWEG und Kooperation, nie eine fremde STWEG', (t) async {
      await zeigen(t);
      expect(find.text('Dachsanierung Haus 9'), findsOneWidget);
      expect(find.text('Velokeller erneuern'), findsOneWidget);
      expect(find.text('Lift-Modernisierung Siedlung'), findsOneWidget);
      expect(find.text('Heizung STWEG 5'), findsNothing);
      // abgeschlossene erst unter "Abgeschlossen"
      expect(find.text('Fassade reinigen'), findsNothing);
      await t.tap(find.text('Abgeschlossen'));
      await t.pumpAndSettle();
      expect(find.text('Fassade reinigen'), findsOneWidget);
      expect(find.text('Dachsanierung Haus 9'), findsNothing);
    });

    testWidgets('"Neues Projekt" nur fuer Bearbeitende (P1)', (t) async {
      await zeigen(t);
      expect(find.text('Neues Projekt'), findsOneWidget);
    });

    testWidgets('Eigentuemer und Verwaltung (lesen): lesen, aber nichts anlegen (P2, P4)', (t) async {
      for (final r in [Rolle.eigentuemer, Rolle.verwaltungLesen]) {
        await zeigen(t, rolle: r);
        expect(find.text('Dachsanierung Haus 9'), findsOneWidget, reason: '$r');
        expect(find.text('Neues Projekt'), findsNothing, reason: '$r');
      }
    });

    testWidgets('Mieter sehen nichts und bekommen einen Hinweis', (t) async {
      await zeigen(t, rolle: Rolle.mieter);
      expect(find.text('Dachsanierung Haus 9'), findsNothing);
      expect(find.textContaining('Eigentümer, Ausschuss und Verwaltung'), findsOneWidget);
    });

    testWidgets('Technik sieht auch fremde STWEG', (t) async {
      await zeigen(t, rolle: Rolle.technik);
      expect(find.text('Heizung STWEG 5'), findsOneWidget);
    });
  });

  group('Projekt', () {
    testWidgets('Uebersicht: Budget mit Warnung, Terminumfragen als Sprung ins Web (P8)', (t) async {
      await zeigen(t);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      expect(find.textContaining('CHF 98'), findsWidgets);
      expect(find.textContaining('Warnschwelle'), findsOneWidget);
      expect(find.text('Terminumfragen im Web'), findsOneWidget);
    });

    testWidgets('Abhaken sendet nur "erledigt" (Teil-Update, L4)', (t) async {
      final x = await zeigen(t);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      await tab(t, 'Zeitachse');
      expect(find.text('Steht in Rosenweg Termine'), findsOneWidget); // P7
      await t.tap(find.byType(Checkbox).last);
      await ruhig(t);
      final put = x.a.anfragen.where((q) => q.methode == 'PUT' && q.pfad.contains('/timeline/')).single;
      expect(put.koerper, {'erledigt': true});
    });

    testWidgets('Eigentuemer sehen keine Eingaben bei der Zeitachse', (t) async {
      await zeigen(t, rolle: Rolle.eigentuemer);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      await tab(t, 'Zeitachse');
      expect(find.text('Eintrag hinzufügen'), findsNothing);
      expect(t.widgetList<Checkbox>(find.byType(Checkbox)).every((c) => c.onChanged == null), isTrue);
    });

    testWidgets('Offerten mit Betrag, ohne Eingaben fuer Leser', (t) async {
      await zeigen(t, rolle: Rolle.verwaltungLesen);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      await tab(t, 'Offerten');
      expect(find.text('Muster Bedachungen AG'), findsOneWidget);
      expect(find.text('CHF 108\'400'), findsOneWidget);
      expect(find.text('Offerte hinzufügen'), findsNothing);
    });

    testWidgets('Unterlagen: Dateien mit Sprung ueber die stabile Kennung (P6)', (t) async {
      await zeigen(t);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      await tab(t, 'Unterlagen');
      expect(find.text('dachplan.pdf'), findsOneWidget);
      expect(find.text('offerte-muster.pdf'), findsOneWidget);
      expect(unterlagenLink('Ab3_xY7-kLm2').toString(), 'rosenweg://unterlagen/datei/Ab3_xY7-kLm2');
      expect(unterlagenLink('zu-kurz'), isNull);
      expect(unterlagenLink(null), isNull);
    });

    testWidgets('Kommentieren: auch die Verwaltung (P10), nur Name, eigener Kommentar aenderbar', (t) async {
      final x = await zeigen(t, rolle: Rolle.verwaltungLesen);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      await tab(t, 'Kommentare');
      expect(find.textContaining('Anna Beispiel'), findsOneWidget);
      expect(find.textContaining('@'), findsNothing); // keine E-Mail-Adresse
      expect(find.byTooltip('Ändern'), findsOneWidget); // nur der eigene
      await t.enterText(find.byType(TextField).first, 'Danke, wir prüfen das.');
      await t.pump();
      await t.tap(find.byTooltip('Senden'));
      await ruhig(t);
      final post = x.a.anfragen.where((q) => q.methode == 'POST' && q.pfad.endsWith('/comments')).single;
      expect(post.koerper, {'text': 'Danke, wir prüfen das.'});
      expect(find.text('Danke, wir prüfen das.'), findsOneWidget);
    });

    testWidgets('Geteiltes Telefon: dieselben Rechte wie am eigenen Geraet', (t) async {
      await zeigen(t, geteilt: true);
      await projektOeffnen(t, 'Dachsanierung Haus 9');
      expect(find.textContaining('geteilten Telefon'), findsNothing);
      await tab(t, 'Zeitachse');
      expect(find.text('Eintrag hinzufügen'), findsOneWidget);
      await tab(t, 'Unterlagen');
      expect(find.text('Datei zum Projekt hinzufügen'), findsOneWidget);
      await tab(t, 'Kommentare');
      expect(find.text('Kommentar schreiben'), findsOneWidget);
    });
  });

  group('Farbe (Basis #36, farbRechte)', () {
    RosenwegGruppe farbe(Rolle r) => gruppeAusRechten(
      appAngaben,
      Rechte.ausAuthMe({
        'user': {'groups': r.gruppen, 'permissions': r.rechte},
      }),
    );

    test('gruen Technik/Praesident, blau Ausschuss und Verwaltung mit Schreibrecht, sonst rot', () {
      expect(farbe(Rolle.technik), RosenwegGruppe.verwaltung);
      expect(farbe(Rolle.ausschuss), RosenwegGruppe.verwaltung);
      expect(farbe(Rolle.eigentuemer), RosenwegGruppe.bewohner);
      expect(farbe(Rolle.mieter), RosenwegGruppe.bewohner);
      // P2: Verwaltung, die nur liest, ist rot
      expect(farbe(Rolle.verwaltungLesen), RosenwegGruppe.bewohner);
      // Verwaltung mit Schreibrecht: die API liefert dann das abgeleitete Recht
      final schreibt = Rechte.ausAuthMe({
        'user': {
          'groups': ['stweg3-verwaltung'],
          'permissions': {'projekte': 'write', 'projekte-bearbeiten': 'write'},
        },
      });
      expect(gruppeAusRechten(appAngaben, schreibt), RosenwegGruppe.verwaltung);
    });
  });

  group('Benachrichtigungen (P9)', () {
    Projekt p(
      String slug, {
      ProjektStatus status = ProjektStatus.aktiv,
      int kommentare = 0,
      bool bearbeiten = false,
      double? verbraucht,
      double? budget,
    }) => Projekt(
      id: 1,
      slug: slug,
      titel: 'Projekt $slug',
      status: status,
      stweg: 3,
      kommentare: kommentare,
      darfBearbeiten: bearbeiten,
      verbrauchtChf: verbraucht,
      budgetChf: budget,
    );

    test('beim ersten Lauf nur merken, dann Neues, Statuswechsel, Kommentare, Budget', () async {
      final sp = AppSpeicher.imSpeicher();
      final e = HinweisEinstellungen();
      expect(await projekteHinweise([p('a', bearbeiten: true, verbraucht: 10, budget: 100)], sp, e), isEmpty);
      final h = await projekteHinweise(
        [
          p('a', status: ProjektStatus.abgeschlossen, kommentare: 2, bearbeiten: true, verbraucht: 90, budget: 100),
          p('b'),
        ],
        sp,
        e,
      );
      final ids = h.map((x) => x.id).toSet();
      expect(ids, {'neu-b', 'status-a', 'kommentar-a', 'budget-a'});
      expect(h.firstWhere((x) => x.id == 'budget-a').text, contains('90 %'));
      // gleiche Lage: nichts mehr
      expect(
        await projekteHinweise(
          [
            p('a', status: ProjektStatus.abgeschlossen, kommentare: 2, bearbeiten: true, verbraucht: 90, budget: 100),
            p('b'),
          ],
          sp,
          e,
        ),
        isEmpty,
      );
    });

    test('Kommentare loeschen ist keine Neuigkeit; Leser bekommen keine Budget-Warnung', () async {
      final sp = AppSpeicher.imSpeicher();
      final e = HinweisEinstellungen();
      await projekteHinweise([p('a', kommentare: 3, verbraucht: 99, budget: 100)], sp, e);
      expect(await projekteHinweise([p('a', kommentare: 2, verbraucht: 99, budget: 100)], sp, e), isEmpty);
    });

    test('abgeschaltete Arten und stumme Projekte melden nichts', () async {
      final sp = AppSpeicher.imSpeicher();
      final e = HinweisEinstellungen(kommentare: false, stumm: {'b'});
      await projekteHinweise([p('a')], sp, e);
      final h = await projekteHinweise([p('a', kommentare: 5), p('b'), p('c')], sp, e);
      expect(h.map((x) => x.id), ['neu-c']);
    });

    test('gueltig: nur sichtbare, nicht stumme Projekte; Budget nur im Warnbereich', () {
      final g = gueltigeHinweise([
        p('a', bearbeiten: true, verbraucht: 90, budget: 100),
        p('b', bearbeiten: true, verbraucht: 10, budget: 100),
        p('c'),
      ], HinweisEinstellungen(stumm: {'c'}));
      expect(g, ['neu-a', 'status-a', 'kommentar-a', 'budget-a', 'neu-b', 'status-b', 'kommentar-b']);
    });

    test('Abfrage: geloeschtes Projekt verschwindet still', () async {
      Benachrichtigung.attrappe = [];
      addTearDown(() => Benachrichtigung.attrappe = null);
      final s = RosenwegSitzung(appAngaben, transport: Attrappe());
      await s.starten();
      final k = HintergrundKontext(sitzung: s, speicher: AppSpeicher.imSpeicher(), imHintergrund: true);
      final da = (await ProjekteApi(s).projekte()).first.slug;
      final m = k.meldungen('projekte');
      await m.zeigen(schluessel: 'neu-$da', titel: 'Da', text: '');
      await m.zeigen(schluessel: 'neu-gibt-es-nicht-mehr', titel: 'Weg', text: '');
      await projekteAbfrage(k);
      expect(Benachrichtigung.attrappe!.map((x) => x.titel), ['Da']);
    });

    test('Einstellungen bleiben im Speicher', () async {
      final sp = AppSpeicher.imSpeicher();
      final e = HinweisEinstellungen(budget: false, stumm: {'x'});
      await e.speichern(sp);
      final neu = await HinweisEinstellungen.laden(sp);
      expect(neu.budget, isFalse);
      expect(neu.neueProjekte, isTrue);
      expect(neu.stumm, {'x'});
    });
  });

  group('Daten', () {
    test('Geld kommt als Text aus der Datenbank; Kommentare ohne E-Mail', () {
      final p = Projekt.aus({
        'id': 1,
        'slug': 'a',
        'title': 'A',
        'budget_chf': '1500.00',
        'stweg': 8,
        'verbraucht_chf': 1300,
        'budget_warnung_pct': 80,
      });
      expect(p.budgetChf, 1500);
      expect(p.budgetWarnung, isTrue);
      expect(stwegText(p.stweg), 'MEG');
      expect(stwegText(null), 'Kooperation');
      final k = Kommentar.aus({
        'id': 1,
        'user_name': 'Anna',
        'text': 'Hallo',
        'created_at': '2026-11-28T10:00:00Z',
        'eigener': true,
      });
      expect(k.name, 'Anna');
      expect(frankenText(12500), "CHF 12'500");
    });
  });

  testWidgets('Öffentlich ansehen: Knopf bei öffentlichem Projekt, Adresse mit Kennung', (t) async {
    expect(oeffentlicheProjektAdresse('lift-modernisierung'),
        'https://www.rosenweg4303.ch/projekt.html?p=lift-modernisierung');
    await zeigen(t);
    await projektOeffnen(t, 'Lift-Modernisierung Siedlung');
    expect(find.text('Öffentlich ansehen'), findsOneWidget);
  });

  testWidgets('Öffentlich ansehen: nicht bei einem Projekt, das nicht öffentlich ist', (t) async {
    await zeigen(t);
    await projektOeffnen(t, 'Dachsanierung Haus 9');
    expect(find.text('Öffentlich ansehen'), findsNothing);
  });
}

/// Konto-Menue → „Einstellungen“ (Seite der Basis mit den Abschnitten der App).
Future<void> einstellungenOeffnen(WidgetTester t) async {
  await t.tap(find.byTooltip('Konto'));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const Key('konto-einstellungen')));
  await t.pumpAndSettle();
}

/// Auf der Einstellungsseite bis zur Zeile scrollen (die Abschnitte der App
/// stehen unter dem Rosenweg-Teil).
Future<void> zeile(WidgetTester t, Finder f) async {
  final liste = find.descendant(of: find.byType(RosenwegEinstellungenSeite), matching: find.byType(Scrollable));
  await t.scrollUntilVisible(f, 200, scrollable: liste.first);
  await t.pumpAndSettle();
}
