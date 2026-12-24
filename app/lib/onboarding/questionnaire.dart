import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../foyer/changer.dart';
import '../foyer/foyer.dart';
import '../foyer/habitudes.dart';
import '../foyer/membres.dart';
import '../foyer/profil_champs.dart';
import '../l10n/l10n.dart';

// Tant que le foyer n'est pas prêt, ce questionnaire remplace l'accueil. Chaque réponse s'enregistre aussitôt : on peut partir et reprendre.
class Questionnaire extends StatefulWidget {
  const Questionnaire({super.key});

  @override
  State<Questionnaire> createState() => _QuestionnaireState();
}

class _QuestionnaireState extends State<Questionnaire> {
  static const _etapes = 8;
  int etape = 0;
  // la réponse d'Android à la demande de notifications
  bool? rappels;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => etape = prefs.getInt(AppScope.of(context).cle('questionnaire-etape')) ?? 0);
    });
  }

  Future<void> aller(int e) async {
    final cle = AppScope.of(context).cle('questionnaire-etape');
    setState(() => etape = e);
    await (await SharedPreferences.getInstance()).setInt(cle, e);
  }

  Future<void> activerRappels() async {
    final s = AppScope.of(context);
    final ok = await s.rappels?.demanderPermission() ?? false;
    if (mounted) setState(() => rappels = ok);
  }

  // le foyer devient prêt : l'accueil prend la place du questionnaire et demande ses premières idées
  Future<void> terminer() async {
    final s = AppScope.of(context);
    await run(context, () async {
      s.premiersGouts = true;
      await s.regler({'pret': true});
      await (await SharedPreferences.getInstance()).remove(s.cle('questionnaire-etape'));
      await s.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final (titre, intro, image, contenu) = switch (etape) {
      0 => (
        context.t.qPersonnesTitre,
        context.t.qPersonnesIntro,
        null,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [for (final m in s.membres) PersonneTile(m)]),
            ),
            const SizedBox(height: 8),
            Semantics(identifier: 'ajouter-personne', child: OutlinedButton.icon(icon: const Icon(LucideIcons.userPlus), label: Text(context.t.foyerAjouterPersonne), onPressed: () => ajouterPersonne(context))),
          ],
        ),
      ),
      1 => (
        context.t.qRegimesTitre,
        context.t.qRegimesIntro,
        null,
        _parPersonne(s, (m) => RegimeAllergies(m, explication: false)),
      ),
      2 => (
        context.t.qJourTitre,
        context.t.qJourIntro,
        const PictoImage(Picto.semaine, taille: 72),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const JourSession(), SousTitre(context.t.qJoursSansPlan), const JoursOff()]),
      ),
      3 => (context.t.qRepasTitre, context.t.qRepasIntro, null, _parPersonne(s, GrilleRepas.new)),
      4 => (context.t.qCoursesTitre, context.t.qCoursesIntro, const PictoImage(Picto.courses, taille: 72), const CoursesChoix()),
      5 => (
        context.t.regTonEquipement,
        context.t.regEquipementAide,
        const Cocotte(email: Email.cobalt, largeur: 110),
        const EquipementChoix(),
      ),
      6 => (context.t.qOrganisationTitre, context.t.qOrganisationIntro, null, const Organisation(jour: false)),
      _ => (kIsWeb ? context.t.qInvitation : context.t.qFinTitre, null, null, _fin(s, theme)),
    };
    final derniere = etape == _etapes - 1;
    return PopScope(
      canPop: etape == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) aller(etape - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: etape == 0 ? null : IconButton(tooltip: context.t.qEtapePrecedente, icon: const Icon(LucideIcons.arrowLeft), onPressed: () => aller(etape - 1)),
          title: Text(context.t.qEtapeSur(etape + 1, _etapes)),
          // un foyer à moitié décrit n'empêche pas de revenir aux autres
          actions: const [BoutonFoyers()],
          bottom: PreferredSize(preferredSize: const Size.fromHeight(4), child: LinearProgressIndicator(value: (etape + 1) / _etapes)),
        ),
        body: ListView(
          // chaque étape repart du haut
          key: ValueKey(etape),
          padding: const EdgeInsets.all(16),
          children: [
            if (image != null) ...[Center(child: image), const SizedBox(height: 12)],
            Semantics(header: true, child: Text(titre, style: theme.textTheme.headlineSmall)),
            if (intro != null) ...[const SizedBox(height: 8), Text(intro, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant))],
            const SizedBox(height: 16),
            contenu,
          ],
        ),
        bottomNavigationBar: Material(
          color: theme.colorScheme.surfaceContainer,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (etape == 3)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(context.t.qPortionsParSemaine(portionsParSemaine(s.membres, joursOffDe(s.reglages))), style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
                      ),
                    ),
                  Semantics(
                    key: ValueKey(derniere),
                    identifier: derniere ? 'questionnaire-terminer' : 'questionnaire-suivant',
                    child: FilledButton(onPressed: derniere ? terminer : () => aller(etape + 1), child: Text(derniere ? context.t.terminer : context.t.suivant)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _parPersonne(AppState s, Widget Function(Json m) contenu) => Column(
    children: [
      for (final m in s.membres)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(m['id'] == s.me!['membre']['id'] ? context.t.moiSuffixe(m['nom']) : m['nom'], style: Theme.of(context).textTheme.titleMedium),
                ),
                contenu(m),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _fin(AppState s, ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // le navigateur n'a pas de notifications programmées : la fin n'y est que l'invitation
      if (!kIsWeb) ...[..._rappels(theme), SousTitre(context.t.qInvitation)],
      Text(
        context.t.qInvitationTexte('${s.me!['foyer']['code']}'),
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(icon: const Icon(LucideIcons.share2), label: Text(context.t.compteInviter), onPressed: () => s.partager(s.invitation)),
    ],
  );

  List<Widget> _rappels(ThemeData theme) => [
    SousTitre(context.t.foyerRappels),
    Text(
      context.t.qRappelsIntro,
      style: theme.textTheme.bodyLarge,
    ),
    const SizedBox(height: 12),
    Semantics(
      liveRegion: true,
      child: switch (rappels) {
        null => OutlinedButton.icon(icon: const Icon(LucideIcons.bell), label: Text(context.t.qActiverRappels), onPressed: activerRappels),
        true => Row(
          children: [
            Icon(LucideIcons.circleCheck, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(context.t.qRappelsActives)),
          ],
        ),
        false => Text(context.t.qRappelsRefuses),
      },
    ),
  ];
}

// Le premier écran de qui vient de rejoindre : son propre profil, avant les menus.
class Bienvenue extends StatefulWidget {
  const Bienvenue({super.key});

  @override
  State<Bienvenue> createState() => _BienvenueState();
}

class _BienvenueState extends State<Bienvenue> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final moi = s.membre(s.me!['membre']['id'])!;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SizedBox(height: 16),
            Semantics(header: true, child: Text(context.t.qBienvenue(moi['nom']), style: theme.textTheme.headlineSmall)),
            const SizedBox(height: 8),
            Text(
              context.t.qBienvenueTexte,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(padding: const EdgeInsets.all(16), child: RegimeAllergies(moi)),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SousTitre(context.t.qTesRepas), GrilleRepas(moi)]),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Material(
        color: theme.colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Semantics(
              identifier: 'c-est-parti',
              child: FilledButton.icon(
                onPressed: busy
                    ? null
                    : () {
                        setState(() => busy = true);
                        s.premiersGouts = true;
                        s.commencer();
                      },
                icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                label: Text(context.t.qCestParti),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
