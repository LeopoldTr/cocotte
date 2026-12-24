import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'jour_page.dart';
import 'repas_du_jour.dart';

// au-delà, le texte prend toute la largeur et les cocottes passent dessous
bool texteAgrandi(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13;

// Une bande qui ouvre la page de son jour ; TalkBack lit la phrase complète, pas les raccourcis affichés.
class _BandeTouche extends StatelessWidget {
  const _BandeTouche(this.r, {required this.couleur, required this.child});

  final RepasDuJour r;
  final Color couleur;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey('jour-${r.id}'),
    identifier: 'jour-${r.id}',
    button: true,
    label: r.lecture,
    excludeSemantics: true,
    onTap: () => ouvrirJour(context, r),
    child: Material(color: couleur, child: InkWell(onTap: () => ouvrirJour(context, r), child: child)),
  );
}

// Un jour à venir : son nom, midi et soir en deux mots, une cocotte par repas.
class BandeJour extends StatelessWidget {
  const BandeJour(this.r, {super.key});

  final RepasDuJour r;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grand = texteAgrandi(context);
    final texte = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // « Mercredi » et « Wednesday » tiennent sur leur ligne : le nom rétrécit plutôt que de se couper
        FittedBox(fit: BoxFit.scaleDown, child: Text(r.nom, textScaler: echelleTitre(context), style: theme.textTheme.headlineMedium)),
        const SizedBox(height: 4),
        if (r.vide) Text(context.t.semRienCeJour, style: theme.textTheme.bodyMedium),
        for (final moment in const ['midi', 'soir']) ..._lignes(context, moment),
      ],
    );
    final pots = _Pots(r);
    return _BandeTouche(
      r,
      couleur: r.teinte.de(context),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: r.vide ? 72 : 108),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (grand || r.vide)
              Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 8), child: texte)
            else
              Row(
                children: [
                  Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 4, 8), child: texte)),
                  pots,
                ],
              ),
            if (grand && !r.vide) Align(alignment: Alignment.centerRight, child: pots),
            if (r.aSortir.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: LigneIcone(LucideIcons.snowflake, r.texteASortir)),
          ],
        ),
      ),
    );
  }

  List<Widget> _lignes(BuildContext context, String moment) {
    final t = context.t;
    final style = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600, height: 1.15);
    final services = r.a(moment);
    final noms = {for (final srv in services) nomCourt(srv.plat)};
    final plats = noms.length > 2 ? t.semPlusieursPlats(noms.length) : noms.join(', ');
    final sans = r.sansRepas(moment);
    return [
      if (services.isNotEmpty)
        Text(services.any(r.cuisineeCeJour) ? t.semMomentACuisiner(momentTexte(moment), plats) : t.semMomentPlats(momentTexte(moment), plats), style: style),
      if (sans.isNotEmpty) LigneIcone(LucideIcons.circleAlert, t.semMomentRienPour(momentTexte(moment), sans.join(', '))),
    ];
  }
}

// Une précision sous un jour : l'icône la distingue des repas autant que les mots.
class LigneIcone extends StatelessWidget {
  const LigneIcone(this.icone, this.texte, {super.key});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Icon(icone, size: 17, applyTextScaling: true, color: Theme.of(context).colorScheme.onSurface),
        Expanded(child: Text(texte, style: Theme.of(context).textTheme.titleSmall?.copyWith(height: 1.15))),
      ],
    ),
  );
}

// Les cocottes d'un jour : midi à gauche, soir à droite ; plusieurs plats à un même repas se serrent dans sa place.
class _Pots extends StatelessWidget {
  const _Pots(this.r);

  final RepasDuJour r;

  // (gauche, haut, largeur) de chaque cocotte dans une place de 104 × 96, selon leur nombre
  static const _places = [
    [(-4.0, 2.0, 112.0)],
    [(-4.0, 0.0, 70.0), (34.0, 38.0, 70.0)],
    [(-6.0, 0.0, 62.0), (44.0, 12.0, 62.0), (4.0, 46.0, 62.0)],
  ];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, moment) in const ['midi', 'soir'].indexed)
        if ({for (final srv in r.a(moment)) srv.id}.take(3).toList() case final ids when ids.isNotEmpty)
          SizedBox(
            width: 104,
            height: 96,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (n, (x, y, l)) in _places[ids.length - 1].indexed)
                  Positioned(left: x, top: y, child: CocotteRecette(ids[n], largeur: l, angle: i.isEven ? -18 : 22)),
              ],
            ),
          ),
    ],
  );
}

// Les jours passés : le couvercle est posé. Un seul se lit comme les autres ; dès deux, ils tiennent sur une ligne et chacun s'ouvre encore.
class BandePasses extends StatelessWidget {
  const BandePasses(this.passes, {super.key});

  final List<RepasDuJour> passes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    if (passes case [final r]) {
      return _BandeTouche(
        r,
        couleur: r.teinte.de(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(r.nom, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall)),
                    Text(r.vide ? t.semRienCeJour : t.semMange, style: theme.textTheme.titleSmall),
                  ],
                ),
              ),
              for (final id in {for (final m in const ['midi', 'soir']) for (final srv in r.a(m)) srv.id}.take(3)) CocotteRecette(id, largeur: 70, fermee: true),
            ],
          ),
        ),
      );
    }
    return Bande(
      couleur: Teinte.lavande.de(context),
      marge: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(left: 8), child: Semantics(header: true, child: Text(t.semDejaMange, style: theme.textTheme.titleLarge))),
          Wrap(
            children: [
              for (final r in passes)
                Semantics(
                  key: ValueKey('jour-${r.id}'),
                  identifier: 'jour-${r.id}',
                  button: true,
                  label: '${r.lecture}. ${majuscule(t.semMange)}',
                  excludeSemantics: true,
                  onTap: () => ouvrirJour(context, r),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: () => ouvrirJour(context, r),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56, minHeight: 72),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // un jour sans repas : pas de cocotte, seulement son nom
                            SizedBox(width: 54, height: 44, child: r.vide ? null : CocotteRecette([...r.a('soir'), ...r.a('midi')].first.id, largeur: 54, fermee: true)),
                            Text(majuscule(joursCourts[r.date.weekday - 1]), style: theme.textTheme.titleSmall),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// La seule bande jaune : ce qui périme ce soir-là, et ce qu'il faut sortir du congélateur pour le lendemain.
class BandeLimite extends StatelessWidget {
  const BandeLimite(this.r, {super.key});

  final RepasDuJour r;

  @override
  Widget build(BuildContext context) {
    final (plats, tous) = r.aFinir;
    final t = context.t;
    final jour = jours[r.date.weekday - 1];
    return Bande(
      couleur: Limite.fond,
      marge: const EdgeInsets.fromLTRB(20, 9, 20, 9),
      child: Text(tous ? t.semFrigoAFinir(jour) : t.semPlatsAFinir(jour, plats.map(nomCourt).join(', ')), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Limite.texte, height: 1.2)),
    );
  }
}
