import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../courses/article.dart';
import '../courses/courses.dart';
import '../courses/depense.dart';
import '../cuisine/cuisine_page.dart';
import '../cuisine/minuteurs.dart';
import '../foyer/changer.dart';
import '../foyer/foyer.dart';
import '../l10n/l10n.dart';
import '../onboarding/bienvenue.dart';
import '../onboarding/questionnaire.dart';
import '../recettes/decouvrir.dart';
import '../recettes/recettes_page.dart';
import '../semaine/attente.dart';
import '../semaine/semaine_page.dart';
import 'api.dart';
import 'bandeaux.dart';
import 'barre.dart';
import 'messages.dart';
import 'rappels.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';

// Numéro de build injecté par la CI (--dart-define=BUILD) ; 0 pour un build local, qui ne propose pas de mise à jour.
const appBuild = int.fromEnvironment('BUILD');

// Le build publié s'il est plus récent et pas déjà repoussé par « Plus tard » ; null sinon.
Future<int?> majAProposer(Api api, int build) async {
  if (build == 0 || surPlay || kIsWeb) return null;
  try {
    final publie = ((await api.get('/app/version') as Json)['build'] as num).toInt();
    final repousse = (await SharedPreferences.getInstance()).getInt('maj-plus-tard');
    return publie > build && publie != repousse ? publie : null;
  } on Exception {
    return null; // hors ligne ou rien de publié : on réessaiera au prochain lancement
  }
}

Future<void> plusTard(int build) async => (await SharedPreferences.getInstance()).setInt('maj-plus-tard', build);

// Semaine prévient Home quand « Modifier la sélection » est ouvert, pour que le retour Android annule au lieu de fermer l'app.
class RetourSemaine extends ValueNotifier<VoidCallback?> {
  RetourSemaine() : super(null);
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with RestorationMixin {
  // rendu par Android quand il a fermé l'app en arrière-plan : au magasin, on retombe sur la liste
  final _onglet = RestorableInt(0);
  int get tab => _onglet.value;
  set tab(int i) => _onglet.value = i;

  // chaque foyer garde le sien
  @override
  String get restorationId => 'accueil-${AppScope.of(context).espace}';

  @override
  void restoreState(RestorationBucket? ancien, bool initial) => registerForRestoration(_onglet, 'onglet');

  // le build à proposer, tant qu'on n'y a pas répondu
  int? _maj;
  final _retourSemaine = RetourSemaine();
  // la hauteur de la bande du total, au choix des plats ; 0 ailleurs
  final _bande = Bande();
  // Android garde l'app en arrière-plan des jours : on revérifie à chaque retour au premier plan.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _reprendre);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _proposeUpdate();
      _rappels = AppScope.of(context).rappels?..depenseDemandee.addListener(_saisirDemandee)..lireLancement();
    });
  }

  // la notification « Combien as-tu dépensé ? » touchée : Semaine, et la saisie de la semaine notifiée
  Rappels? _rappels;

  Future<void> _saisirDemandee() async {
    final semaine = _rappels?.depenseDemandee.value;
    if (semaine == null || !mounted) return;
    _rappels!.depenseDemandee.value = null;
    setState(() => tab = 0);
    await saisirDepense(context, semaine: semaine);
  }

  @override
  void dispose() {
    _rappels?.depenseDemandee.removeListener(_saisirDemandee);
    _lifecycle.dispose();
    _onglet.dispose();
    _retourSemaine.dispose();
    _bande.dispose();
    super.dispose();
  }

  // l'app peut rester des jours en arrière-plan : la semaine a pu changer (vendredi) ou l'autre téléphone l'a modifiée
  void _reprendre() {
    AppScope.of(context)
      ..reprogrammerMinuteurs()
      ..refresh();
    _proposeUpdate();
  }

  Future<void> _proposeUpdate() async {
    final s = AppScope.of(context);
    final build = await majAProposer(s.api, appBuild);
    if (build == null || !mounted) return;
    setState(() => _maj = build);
  }

  // un message flotte au-dessus de tout ce qui est ici : la place de la bande s'ajoute à la barre, sans rien cacher ni prendre les touchers
  Widget _surLaBande(Widget barre) => ValueListenableBuilder(
    valueListenable: _bande,
    builder: (_, bande, _) => Column(mainAxisSize: MainAxisSize.min, children: [SizedBox(height: tab == Onglet.semaine.index ? bande : 0), barre]),
  );

  // la page, elle, ne laisse sous sa dernière ligne que la barre
  Widget _sansLaBande(Widget page) => PlaceMessages(
    bande: _bande,
    child: ValueListenableBuilder(
      valueListenable: _bande,
      child: page,
      builder: (context, bande, page) {
        final media = MediaQuery.of(context);
        // sous le clavier d'une feuille, la barre et sa marge ne comptent plus
        final dessous = max(0.0, media.padding.bottom - (tab == Onglet.semaine.index ? bande : 0));
        return MediaQuery(data: media.copyWith(padding: media.padding.copyWith(bottom: dessous)), child: page!);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // la semaine et ses idées attendent que le foyer soit décrit : avant, ce serait planifier pour personne
    if (s.bienvenue && s.me != null) return const Bienvenue();
    if (s.reglages['pret'] == false) return const Questionnaire();
    // arrivée dans le foyer : 15 cartes du catalogue pour que la première semaine proposée parte de ses goûts
    if (s.premiersGouts) return Decouvrir(taille: 15, onFini: s.finirPremiersGouts);
    // onglet autre que Semaine → Semaine ; modification en cours sur Semaine → on l'annule ; sinon comportement normal (quitter l'app)
    // ValueListenableBuilder : canPop doit suivre _retourSemaine sans que tout Home se reconstruise à chaque changement
    final titre = s.titreSemaine(s.affichee);
    return ValueListenableBuilder<VoidCallback?>(
      valueListenable: _retourSemaine,
      builder: (context, retour, enfant) => PopScope(
        canPop: tab == 0 && retour == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (tab != 0) {
            setState(() => tab = 0);
          } else {
            retour?.call();
          }
        },
        child: enfant!,
      ),
      child: Scaffold(
      // la barre flotte : la page se voit autour d'elle, et chacune garde sa dernière ligne au-dessus (MediaQuery.padding)
      extendBody: true,
      // seule Semaine garde une barre, pour choisir la semaine : ailleurs le titre redirait l'onglet actif de la barre du bas
      appBar: tab != 0 ? null : AppBar(
        titleSpacing: 20,
        // en grand texte, le titre passe sur deux lignes
        // et sur trois quand il nomme aussi le foyer, pour que la date reste entière
        toolbarHeight: MediaQuery.textScalerOf(context).scale(10) > 11 ? (titre.length > 24 ? 100 : 76) : 56,
        title: Text(titre, maxLines: titre.length > 24 ? 3 : 2, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface)),
        actions: [
          // le foyer affiché, et les autres de ce téléphone au toucher
          const BoutonFoyers(),
          // ‹ › : des semaines passées jusqu'à la suivante de l'active, pas au-delà
          Semantics(identifier: 'semaine-precedente', child: IconButton(tooltip: context.t.semainePrecedente, icon: const Icon(LucideIcons.chevronLeft), onPressed: () => changerDeSemaine(context, s.semainePrecedente))),
          Semantics(identifier: 'semaine-suivante', child: IconButton(tooltip: context.t.semaineSuivante, icon: const Icon(LucideIcons.chevronRight), onPressed: s.affichee == s.prochaine || s.finDuSejour ? null : () => changerDeSemaine(context, s.semaineSuivante))),
          const SizedBox(width: 6),
        ],
        bottom: s.loading ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
      ),
      // la table du foyer monte jusqu'en haut de l'écran
      backgroundColor: tab == Onglet.foyer.index ? Teinte.radis.de(context) : null,
      body: s.loading && s.me == null
          ? const SemaineEnAttente()
          // dans le corps et non sous l'AppBar : à hauteur libre, le grand texte n'écrase plus la barre du haut
          : _sansLaBande(SafeArea(
              bottom: false,
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Courses le pose elle-même, sans pousser sa liste
                if (s.horsLigne != null && tab != Onglet.courses.index) BandeauHorsLigne(s.horsLigne!),
                // constante : l'adresse de l'APK n'entre pas dans le binaire du Play Store
                if (!surPlay)
                  if (_maj case final int build)
                    BandeauMaj(
                      onPlusTard: () {
                        plusTard(build);
                        setState(() => _maj = null);
                      },
                      onInstaller: () {
                        setState(() => _maj = null);
                        launchUrl(Uri.parse('${s.api.base}/app/batch-cooking.apk'), mode: LaunchMode.externalApplication);
                      },
                    ),
                // les minuteurs de la session restent visibles hors de la cuisine ; les toucher y ramène, sur leur recette
                BandeauMinuteurs(
                  onOuvrir: (m) {
                    if (m['plat'] case final String plat) s.platCuisine = plat;
                    ouvrirCuisine(context);
                  },
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [IndexedStack(
                    index: tab,
                    children: [
                      SemainePage(onValide: () => setState(() => tab = 1), retour: _retourSemaine),
                      CoursesPage(onChoisir: () => setState(() => tab = 0), affichee: tab == Onglet.courses.index),
                      const RecettesPage(),
                      const FoyerPage(),
                    ],
                  ),
                  // par-dessus, pour ne pas pousser la page le temps d'un chargement
                  if (tab != 0 && s.loading && s.me != null) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator()),
                  ]),
                ),
              ],
            ),
            )),
      bottomNavigationBar: _surLaBande(BarreOnglets(
        actif: Onglet.values[tab],
        noms: {Onglet.semaine: context.t.ongletSemaine, Onglet.courses: context.t.ongletCourses, Onglet.recettes: context.t.ongletRecettes, Onglet.foyer: context.t.ongletFoyer},
        restants: articlesRestants(s.listeCourses, s.cochesDe(s.semaineCourses)),
        onChoisir: (o) {
          // en entrant, l'autre téléphone a pu changer le foyer ; en sortant, l'objectif et le budget suivent les profils
          if (o.index != tab && (o == Onglet.foyer || tab == Onglet.foyer.index)) s.refresh();
          setState(() => tab = o.index);
        },
      )),
      ),
    );
  }
}
