
import 'package:batch_cooking/core/rappels.dart';
import 'package:batch_cooking/foyer/foyer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';


Map<String, dynamic> preferencesVides() => {'exclus': <String>[], 'a_eviter': <String>[], 'aime': <String>[], 'notes': ''};

// profil par défaut du contrat : midi et soir du lundi au vendredi, à la maison
Map<String, dynamic> unProfil([Map<String, dynamic> autres = const {}]) => {
  'part': 1,
  'regime': 'omnivore',
  'sans_porc': false,
  'allergenes': <String>[],
  'repas': [for (var i = 0; i < 14; i++) i < 10 ? 'maison' : null],
  'micro_ondes': true,
  ...autres,
};

Map<String, dynamic> personne(
  String id,
  String nom, {
  bool telephone = true,
  bool modifiable = true,
  bool retirable = true,
  Map<String, dynamic> profil = const {},
  Map<String, dynamic> preferences = const {},
}) => {
  'id': id,
  'nom': nom,
  'preferences': {...preferencesVides(), ...preferences},
  'profil': unProfil(profil),
  'telephone': telephone,
  'modifiable': modifiable,
  'retirable': retirable,
};

Map<String, dynamic> alex() => personne('m1', 'Alex');
// arrivée avant moi, avec son téléphone : ni modifiable ni retirable
Map<String, dynamic> marie() =>
    personne('m2', 'Marie', modifiable: false, retirable: false, profil: {'regime': 'vegetarien'}, preferences: {'exclus': ['coriandre fraîche']});
Map<String, dynamic> emma() => personne('m3', 'Emma', telephone: false, profil: {'part': 0.5});

Map<String, dynamic> moiFixture({bool pret = true, List<Map<String, dynamic>>? membres, List<Map<String, dynamic>>? evenements}) {
  final tous = membres ?? [alex(), marie(), emma()];
  return {
    'membre': {for (final k in ['id', 'nom', 'preferences', 'profil', 'telephone']) k: tous.first[k]},
    'foyer': {
      'id': 'f1',
      'nom': 'Foyer Test',
      'code': 'ABCDEFGH',
      'objectif': 25,
      'reglages': {
        'budget_max': 100,
        'session_max_min': 240,
        'anti_repetition_semaines': 4,
        'cuisines': ['levantine', 'turque'],
        'equipement': ['four', 'robot_cuiseur'],
        'contenants': '',
        'lieu': '',
        'style': '',
        'cuisiniers': 2,
        'jour_session': 7,
        'jours_off': <int>[],
        'jour_courses': null,
        'lieu_courses': null,
        'congelateur': null,
        'pret': pret,
      },
    },
    'membres': tous,
    'evenements':
        evenements ??
        [
          {
            'id': 3,
            'membre': 'Alex',
            'type': 'ajoute',
            'details': {'nom': 'Emma'},
            'cree_le': '2026-09-26T09:00:00.000Z',
          },
          {'id': 2, 'membre': 'Marie', 'type': 'rejoint', 'details': <String, Object>{}, 'cree_le': '2026-09-26T08:30:00.000Z'},
          {
            'id': 1,
            'membre': 'Marie',
            'type': 'reglages',
            'details': {
              'cles': ['budget_max'],
            },
            'cree_le': '2026-09-19T10:00:00.000Z',
          },
        ],
  };
}

// un foyer tout juste créé : le questionnaire n'est pas terminé
Map<String, dynamic> nouveauFoyer([List<Map<String, dynamic>>? membres]) =>
    moiFixture(pret: false, membres: membres ?? [alex()], evenements: <Map<String, dynamic>>[]);

const invitation =
    'Rejoins notre foyer sur Cocotte : ouvre https://batch.tripot.dev/web/?code=ABCDEFGH dans ton navigateur, ou installe l\'app Android https://batch.tripot.dev/app/batch-cooking.apk puis choisis «\u00a0Rejoindre un foyer\u00a0» avec le code ABCDEFGH';

// une famille : Karim (omnivore), Inès (végétarienne), Yanis (enfant, lunchbox le lundi midi)
List<Map<String, dynamic>> famille() => [
  personne('karim', 'Karim'),
  personne('ines', 'Inès', profil: {'regime': 'vegetarien'}),
  personne(
    'yanis',
    'Yanis',
    profil: {
      'part': 0.5,
      'repas': ['emporter', 'maison', null, 'maison', 'maison', 'maison', null, 'maison', null, 'maison', null, null, null, null],
    },
  ),
];

// la page Foyer est longue : on la fait défiler jusqu'à l'élément avant de le toucher
Future<void> toucherDansFoyer(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 300, scrollable: find.descendant(of: find.byType(FoyerPage), matching: find.byType(Scrollable)).first);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

class FakeRappels implements Rappels {
  FakeRappels({this.autorise = true});

  bool autorise;
  int demandes = 0;
  final programmes = <List<(DateTime, String, String)>>[];
  final minuteursProgrammes = <(String, String, DateTime)>[];
  final minuteursAnnules = <String>[];

  @override
  Future<bool> demanderPermission() async {
    demandes++;
    return autorise = true;
  }

  @override
  Future<bool> permis() async => autorise;

  @override
  Future<void> programmer(List<(DateTime, String, String)> rappels) async => programmes.add(rappels);

  @override
  Future<void> programmerMinuteur(String id, String nom, DateTime fin) async => minuteursProgrammes.add((id, nom, fin));

  @override
  Future<void> annulerMinuteur(String id) async => minuteursAnnules.add(id);

  final depensesProgrammees = <(DateTime?, String, String)>[];

  @override
  final depenseDemandee = ValueNotifier<String?>(null);

  @override
  Future<void> lireLancement() async {}

  @override
  Future<void> programmerDepense(DateTime? quand, String semaine, String date) async => depensesProgrammees.add((quand, semaine, date));

  bool alarmesExactes = true;
  int demandesAlarmes = 0;

  @override
  Future<bool> minuteursALHeure() async => alarmesExactes;

  @override
  Future<void> autoriserMinuteursALHeure() async {
    demandesAlarmes++;
    alarmesExactes = true;
  }
}
