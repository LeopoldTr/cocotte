import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../courses/achats.dart';
import '../courses/courses.dart';
import '../courses/depense.dart';
import '../cuisine/cuisine_page.dart';
import '../cuisine/minuteurs.dart';
import '../foyer/changer.dart';
import '../foyer/foyer.dart';
import '../l10n/l10n.dart';
import '../onboarding/questionnaire.dart';
import '../recettes/decouvrir.dart';
import '../recettes/recettes_page.dart';
import '../semaine/semaine_page.dart';
import 'api.dart';
import 'rappels.dart';
import 'state.dart';
import 'weeks.dart';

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

class _HomeState extends State<Home> {
  int tab = 0;
  final _retourSemaine = RetourSemaine();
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
    _retourSemaine.dispose();
    super.dispose();
  }

  // l'app peut rester des jours en arrière-plan : la semaine a pu changer (vendredi) ou l'autre téléphone l'a modifiée
  void _reprendre() {
    AppScope.of(context).refresh();
    _proposeUpdate();
  }

  Future<void> _proposeUpdate() async {
    final s = AppScope.of(context);
    final build = await majAProposer(s.api, appBuild);
    if (build == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context)..clearMaterialBanners();
    messenger.showMaterialBanner(
      MaterialBanner(
        leading: const Icon(LucideIcons.download),
        content: Text(context.t.majDisponible),
        actions: [
          TextButton(
            onPressed: () {
              messenger.hideCurrentMaterialBanner();
              plusTard(build);
            },
            child: Text(context.t.plusTard),
          ),
          FilledButton(
            onPressed: () {
              messenger.hideCurrentMaterialBanner();
              launchUrl(Uri.parse('${s.api.base}/app/batch-cooking.apk'), mode: LaunchMode.externalApplication);
            },
            child: Text(context.t.mettreAJour),
          ),
        ],
      ),
    );
  }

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
      extendBody: true,
      // seule Semaine garde une barre, pour choisir la semaine : ailleurs le titre redirait l'onglet actif de la barre du bas
      appBar: tab != 0 ? null : AppBar(
        centerTitle: true,
        // le foyer affiché, et les autres de ce téléphone au toucher
        leading: const BoutonFoyers(),
        title: _TitreSemaine(s),
        // la même largeur à droite qu'à gauche : en grand texte, le titre reste centré
        actions: const [SizedBox(width: kToolbarHeight)],
        bottom: s.loading && s.me != null ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
      ),
      body: s.loading && s.me == null
          ? const Center(child: CircularProgressIndicator())
          // dans le corps et non sous l'AppBar : à hauteur libre, le grand texte n'écrase plus la barre du haut
          : SafeArea(
              bottom: false,
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tab != 0 && s.loading && s.me != null) const LinearProgressIndicator(),
                if (s.horsLigne != null) _HorsLigne(s.horsLigne!),
                // les minuteurs de la session restent visibles hors de la cuisine ; les toucher y ramène, sur leur recette
                BandeauMinuteurs(
                  onOuvrir: (m) {
                    if (m['plat'] case final String plat) s.platCuisine = plat;
                    ouvrirCuisine(context);
                  },
                ),
                Expanded(
                  child: IndexedStack(
                    index: tab,
                    children: [
                      SemainePage(onValide: () => setState(() => tab = 1), retour: _retourSemaine),
                      const CoursesPage(),
                      const RecettesPage(),
                      const FoyerPage(),
                    ],
                  ),
                ),
              ],
            ),
            ),
      // barre flottante en pilule : SafeArea absorbe le geste système pour que NavigationBar ne le rajoute pas
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        color: Theme.of(context).colorScheme.surfaceContainer,
        // l'indicateur de l'onglet actif ne touche pas le bord arrondi de la pilule
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: NavigationBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        selectedIndex: tab,
        onDestinationSelected: (i) {
          // en entrant, l'autre téléphone a pu changer le foyer ; en sortant, l'objectif et le budget suivent les profils
          if (i != tab && (i == 3 || tab == 3)) s.refresh();
          setState(() => tab = i);
        },
        destinations: [
          Semantics(identifier: 'onglet-semaine', child: NavigationDestination(icon: const Icon(LucideIcons.calendarDays), selectedIcon: const Icon(LucideIcons600.calendarDays), label: context.t.ongletSemaine)),
          Semantics(
            identifier: 'onglet-courses',
            child: NavigationDestination(
              icon: Badge(
                isLabelVisible: articlesRestants(s.listeCourses) > 0,
                label: Text('${articlesRestants(s.listeCourses)}'),
                child: const Icon(LucideIcons.shoppingBasket),
              ),
              selectedIcon: Badge(
                isLabelVisible: articlesRestants(s.listeCourses) > 0,
                label: Text('${articlesRestants(s.listeCourses)}'),
                child: const Icon(LucideIcons600.shoppingBasket),
              ),
              label: context.t.ongletCourses,
            ),
          ),
          Semantics(identifier: 'onglet-recettes', child: NavigationDestination(icon: const Icon(LucideIcons.bookOpen), selectedIcon: const Icon(LucideIcons600.bookOpen), label: context.t.ongletRecettes)),
          Semantics(identifier: 'onglet-foyer', child: NavigationDestination(icon: const Icon(LucideIcons.house), selectedIcon: const Icon(LucideIcons600.house), label: context.t.ongletFoyer)),
        ],
      ),
      ),
      ),
      ),
      ),
      ),
    );
  }
}

// ‹ › : la semaine affichée, des semaines passées jusqu'à la suivante de l'active, pas au-delà.
class _TitreSemaine extends StatelessWidget {
  const _TitreSemaine(this.s);

  final AppState s;

  @override
  Widget build(BuildContext context) {
    final derniere = s.affichee == s.prochaine;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(identifier: 'semaine-precedente', child: IconButton(tooltip: context.t.semainePrecedente, icon: const Icon(LucideIcons.chevronLeft), onPressed: s.semainePrecedente)),
        // en grand texte, le titre rétrécit un peu plutôt que de perdre le mois
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(semaineDu(s.affichee, s.debutDe(s.affichee))))),
        Semantics(identifier: 'semaine-suivante', child: IconButton(tooltip: context.t.semaineSuivante, icon: const Icon(LucideIcons.chevronRight), onPressed: derniere ? null : s.semaineSuivante)),
      ],
    );
  }
}

class _HorsLigne extends StatelessWidget {
  const _HorsLigne(this.le);

  final DateTime le;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Semantics(
      liveRegion: true,
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(LucideIcons.cloudOff, size: 18, color: style?.color),
            const SizedBox(width: 8),
            Expanded(child: Text(context.t.horsLigne(jours[le.weekday - 1], heureComplete(le)), style: style)),
          ],
        ),
      ),
      ),
    );
  }
}
