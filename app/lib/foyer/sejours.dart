import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/sejours_textes.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'changements_sejour.dart';
import 'page_sejour.dart';

// Une bande et la cocotte qui en dépasse à droite ; en grand texte, le texte prend toute la largeur.
class BandeCocotte extends StatelessWidget {
  const BandeCocotte({super.key, required this.fond, required this.titre, required this.textes, required this.cocotte, this.lien, this.encreClaire});

  final Color fond;
  final String titre;
  final List<String> textes;
  final Cocotte cocotte;
  final Widget? lien;
  // la couleur du texte sur une bande d'encre
  final Color? encreClaire;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grand = MediaQuery.textScalerOf(context).scale(10) > 13;
    final l = cocotte.largeur;
    return ColoredBox(
      color: fond,
      child: ClipRect(
        child: Stack(
          children: [
            if (!grand) Positioned(right: -l * .24, top: 0, bottom: 0, child: Center(child: cocotte)),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: grand ? 0 : Cocotte.hauteur(l) * .92, minWidth: double.infinity),
              child: Padding(
                // l'anse s'arrête où commence le texte
                padding: EdgeInsets.fromLTRB(20, 16, grand ? 20 : l * .76, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: LayoutBuilder(
                        builder: (context, c) => Text(titre, textScaler: echelleTitre(context), style: styleAjuste(context, titre, theme.textTheme.headlineLarge!, c.maxWidth).copyWith(color: encreClaire)),
                      ),
                    ),
                    for (final t in textes) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, style: theme.textTheme.bodyLarge?.copyWith(height: 1.25, color: encreClaire))),
                    ?lien,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Dans Foyer : les séjours à venir, chacun à un toucher, et de quoi en prévoir un ; dans un séjour, ses dates.
class BandesSejours extends StatelessWidget {
  const BandesSejours({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final foyer = s.me?['foyer'] as Json?;
    if (s.selecteur == null || foyer == null) return const SizedBox.shrink();
    final t = context.t;
    if (s.sejour case final sejour?) return _CeSejour(sejour);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in s.sejoursOuverts) BandeSejour(e),
        BandeCocotte(
          fond: Teinte.menthe.de(context),
          titre: t.sejPrevoir,
          textes: [t.sejPrevoirAide],
          cocotte: const Cocotte.fermee(email: Email.framboise, largeur: 150),
          lien: LienSouligne(t.sejChoisirDates, id: 'prevoir-sejour', onTap: () => ouvrirSejour(context, const PageSejour.prevoir())),
        ),
        // un foyer relié d'avant les séjours : il devient le séjour de l'autre
        if (s.maison != null)
          ColoredBox(
            color: Teinte.menthe.de(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: LienSouligne(t.sejDonnerDates('${foyer['nom']}'), id: 'dater-foyer', onTap: () => ouvrirSejour(context, const PageSejour.dater())),
            ),
          ),
        if (s.sejoursPasses case final passes when passes.isNotEmpty) _Passes(passes),
      ],
    );
  }
}

// « Le chalet dans 3 jours » : ses repas, qui vient, et sa semaine à un toucher.
class BandeSejour extends StatelessWidget {
  const BandeSejour(this.e, {super.key});

  final Espace e;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final sejour = e.sejour!;
    final enCours = sejour.etat(s.maintenant) == EtatSejour.enCours;
    return BandeCocotte(
      fond: Teinte.ciel.de(context),
      titre: '${e.nom} ${attenteSejour(sejour, s.maintenant).replaceAll(' ', '\u00a0')}',
      textes: [datesSejour(sejour, s.maintenant), if (e.personnes.isNotEmpty) t.sejAvec(e.personnes.join(', '))],
      cocotte: const Cocotte(email: Email.cobalt, largeur: 196),
      lien: LienSouligne(enCours ? t.sejVoir(e.nom) : t.sejPreparer, id: 'ouvrir-sejour', onTap: () => s.selecteur!.basculer(e.id)),
    );
  }
}

// Le séjour affiché : ses dates, qu'on change ici, et le retour à la maison.
class _CeSejour extends StatelessWidget {
  const _CeSejour(this.sejour);

  final Sejour sejour;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final etat = sejour.etat(s.maintenant);
    final ferme = etat == EtatSejour.annule || etat == EtatSejour.fini;
    return BandeCocotte(
      fond: Teinte.ciel.de(context),
      titre: switch (etat) {
        EtatSejour.annule => t.sejAnnuleTitre,
        EtatSejour.fini => t.sejFiniTitre,
        _ => majuscule(attenteSejour(sejour, s.maintenant)),
      },
      textes: [datesSejour(sejour, s.maintenant), if (etat == EtatSejour.annule) t.sejAnnuleAide],
      cocotte: ferme ? const Cocotte.fermee(email: Email.cobalt, largeur: 176) : const Cocotte(email: Email.cobalt, largeur: 176),
      lien: Wrap(
        spacing: 20,
        children: [
          LienSouligne(t.sejChangerDates, id: 'changer-dates', onTap: () => ouvrirSejour(context, const PageSejour.modifier())),
          if (s.maison case final m?) LienSouligne(t.sejVoir(m.nom), id: 'voir-maison', onTap: () => s.selecteur!.basculer(m.id)),
        ],
      ),
    );
  }
}

// Finis ou annulés, ils ont quitté le sélecteur et se relisent d'ici.
class _Passes extends StatelessWidget {
  const _Passes(this.passes);

  final List<Espace> passes;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    return Semantics(
      identifier: 'sejours-passes',
      child: ExpansionTile(
        shape: const Border(),
        backgroundColor: theme.colorScheme.surfaceContainerLow,
        collapsedBackgroundColor: theme.colorScheme.surfaceContainerLow,
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        title: Text(context.t.sejPasses, style: theme.textTheme.titleLarge),
        children: [
          for (final e in passes)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(e.nom, style: theme.textTheme.titleMedium),
              subtitle: Text([if (e.sejour!.annule) context.t.sejAnnuleTitre, datesSejour(e.sejour!, s.maintenant)].join('. ')),
              onTap: () => s.selecteur!.basculer(e.id),
            ),
        ],
      ),
    );
  }
}

// La page rend ce qu'elle a changé ; ce que cela dérange dans les semaines validées se lit juste après.
Future<void> ouvrirSejour(BuildContext context, PageSejour page) async {
  final s = AppScope.of(context);
  final navigateur = Navigator.of(context);
  final messager = ScaffoldMessenger.of(context);
  final fait = await navigateur.push<BilanSejour>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AppScope(state: s, child: page)));
  if (fait == null) return;
  // le séjour a pu commencer ou cesser de s'appliquer : l'app ne change de foyer qu'une fois le bilan lu
  if (fait.chevauche.isNotEmpty || fait.changements.isNotEmpty) {
    await navigateur.push<void>(MaterialPageRoute(builder: (_) => AppScope(state: s, child: ChangementsSejour(fait))));
    return s.selecteur?.synchroniser();
  }
  await s.selecteur?.synchroniser();
  messager.showSnackBar(snack(fait.titre));
}
