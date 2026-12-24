// Chaque élément tapable doit être annoncé par TalkBack avec son rôle (bouton, lien, case…) et un libellé.
// Erreur récurrente (6f19eae, PR #26, 533d7cc, 4948a25) : un InkWell/GestureDetector sans rôle, ou un chip
// en lecture seule annoncé comme un bouton désactivé.
import 'dart:ui' as ui;

import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/recette_detail.dart';
import 'package:batch_cooking/semaine/semaine_page.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/etapes.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

// un nœud tapable a un rôle s'il porte un flag que TalkBack sait annoncer (bouton, lien, champ, slider,
// case/interrupteur, ou au moins le focus clavier — utilisé par les onglets).
bool _aUnRole(SemanticsFlags f) =>
    f.isButton ||
    f.isLink ||
    f.isTextField ||
    f.isSlider ||
    f.isToggled != ui.Tristate.none ||
    f.isChecked != ui.CheckedState.none ||
    f.isFocused != ui.Tristate.none;

String _decrire(SemanticsData d) {
  final libelle = d.label.isNotEmpty ? d.label : d.tooltip;
  return '« ${libelle.isEmpty ? '(sans libellé)' : libelle} » ${d.rect} flags=${d.flagsCollection.toStrings()}';
}

// parcourt tout l'arbre sémantique rendu et relève chaque nœud tapable sans rôle ou sans libellé.
List<String> noeudsSansRoleNiLibelle(WidgetTester tester) {
  final manques = <String>[];
  void visiter(SemanticsNode node) {
    node.visitChildren((child) {
      visiter(child);
      return true;
    });
    if (node.isMergedIntoParent || node.isInvisible) return;
    final data = node.getSemanticsData();
    if (data.flagsCollection.isHidden) return;
    if (!data.hasAction(SemanticsAction.tap)) return;
    final libelle = data.label.isNotEmpty ? data.label : data.tooltip;
    if (!_aUnRole(data.flagsCollection) || libelle.isEmpty) manques.add(_decrire(data));
  }

  for (final vue in tester.binding.renderViews) {
    visiter(vue.owner!.semanticsOwner!.rootSemanticsNode!);
  }
  return manques;
}

Future<void> verifierEcran(WidgetTester tester) async {
  final manques = noeudsSansRoleNiLibelle(tester);
  expect(
    manques,
    isEmpty,
    reason: manques
        .map((m) => '$m : wrap it in Semantics(button: true, label: …) or use a Material button — TalkBack must announce what a tap does (cf. 4948a25)')
        .join('\n'),
  );
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  // la semaine validée avec son planning jour par jour : les lignes de plat de Validee.plat() sont tapables
  MockClient semaineAvecPlanning(List<String> calls) {
    final serveur = fakeServer(calls, withWeek: true);
    return MockClient(
      (r) async => switch ('${r.method} ${r.url.path}') {
        'GET /semaines/2026-W40' => json({
          'semaine': '2026-W40',
          'objectif': 20,
          'budget': 100,
          'portions': 4,
          'apercu': null,
          'propositions': <Object>[],
          'menu': {
            'plats': [recette],
            'session': <Object>[],
          },
          'rapport': {
            'planning': [
              {
                'jour': 1,
                'repas': [
                  {'moment': 'midi', 'id': 'r1', 'plat': 'Dinde tomate', 'parts': 4, 'mangeurs': <String>[], 'congele': false},
                ],
              },
            ],
          },
          'session_statut': null,
          'session_erreurs': <String>[],
          'minuteurs': <Object>[],
          'etiquettes': <Object>[],
        }),
        _ => relayer(serveur, r),
      },
    );
  }

  testWidgets('every tappable node on the validated week calendar has a role and a label', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(BatchApp(client: semaineAvecPlanning(<String>[]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await verifierEcran(tester);
    await ouvrirLeJour(tester, 'lundi');
    expect(find.text('4 portions'), findsOneWidget);
    await verifierEcran(tester);
    handle.dispose();
  });

  for (final (tab, valide, orchestre) in [
    ('Semaine en cours de choix', false, false),
    ('Semaine validée', true, false),
    ('Courses', true, false),
    ('Cuisine', true, false),
    ('Cuisine avec session orchestrée', true, true),
    ('Foyer', true, false),
  ]) {
    testWidgets('every tappable node on screen « $tab » has a role and a label', (tester) async {
      FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: valide, orchestree: orchestre ? orchestree() : null), today: DateTime(2026, 9, 26)));
      await tester.pumpAndSettle();
      if (!valide) {
        await toutesNosRecettes(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dinde tomate'));
        await tester.pumpAndSettle();
        expect(find.byType(SemainePage), findsOneWidget);
      } else if (tab.startsWith('Cuisine')) {
        await ouvrirSession(tester);
      } else if (tab != 'Semaine validée') {
        await tester.tap(find.text(tab.split(' ').first).last);
        await tester.pumpAndSettle();
      }
      await verifierEcran(tester);
      handle.dispose();
    });
  }

  testWidgets('every tappable node on a recipe sheet has a role and a label', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: false), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.byType(SemainePage), findsOneWidget);
    await tester.tap(find.byTooltip('Voir la recette, pas pour nous…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir la recette'));
    await tester.pumpAndSettle();
    expect(find.byType(RecetteDetail), findsOneWidget);
    await verifierEcran(tester);
    handle.dispose();
  });

  testWidgets('every tappable node on the welcome, create and join screens has a role and a label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await verifierEcran(tester);
    await tester.tap(find.text('Créer notre foyer'));
    await tester.pumpAndSettle();
    await verifierEcran(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await verifierEcran(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Code d\'invitation'), 'ABCDEFGH');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Qui es-tu ?'), findsOneWidget);
    await verifierEcran(tester);
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue Emma !'), findsOneWidget);
    await verifierEcran(tester);
    handle.dispose();
  });

  for (var etape = 1; etape <= 8; etape++) {
    testWidgets('every tappable node at step $etape of the questionnaire has a role and a label', (tester) async {
      FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
      SharedPreferences.setMockInitialValues({'questionnaire-etape': etape - 1});
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: fakeServer([], moi: nouveauFoyer([alex(), emma()])), today: DateTime(2026, 9, 26)));
      await tester.pumpAndSettle();
      expect(find.text('Étape $etape/8'), findsOneWidget);
      await verifierEcran(tester);
      handle.dispose();
    });
  }
}
