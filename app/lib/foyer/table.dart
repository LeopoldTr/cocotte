import 'dart:math';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../recettes/allergies.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'changer.dart';
import 'membres.dart';
import 'nom.dart';

// La table du foyer : son nom, une assiette par personne autour de la cocotte, et la place de la suivante.
class TableFoyer extends StatelessWidget {
  const TableFoyer({super.key});

  Future<void> _ajouter(BuildContext context) async {
    final m = await ajouterPersonne(context);
    if (m != null && context.mounted) ouvrirProfil(context, m['id']);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final moi = s.me?['membre']?['id'];
    _Place place(Json m, double largeur) => _Place(
      id: 'personne-${repere(m['nom'])}',
      nom: m['nom'],
      detail: m['id'] == moi ? t.foyToi : ((profilDe(m)['part'] as num) < 1 ? t.foyEnfant : null),
      lu: '${m['id'] == moi ? t.moiSuffixe(m['nom']) : m['nom']}. ${resume(m, s.referentiel)}',
      assiette: AssietteMembre(m, largeur: largeur),
      onTap: () => ouvrirProfil(context, m['id']),
    );
    _Place libre(double largeur) => _Place(id: 'ajouter-personne', nom: t.ajouter, detail: t.foyAjouterAssiette, lu: t.foyerAjouterPersonne, assiette: Assiette.libre(largeur: largeur), onTap: () => _ajouter(context));
    return ColoredBox(
      color: Teinte.radis.de(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Entete(s),
          if (texteAgrandi(context))
            for (final p in [for (final m in s.membres) place(m, 92), libre(92)]) p.enLigne(context)
          else
            LayoutBuilder(
              builder: (context, c) {
                // sur une tablette, la table garde sa taille et se centre
                final e = min(c.maxWidth, 440) / 360;
                final places = [for (final m in s.membres) place(m, ((profilDe(m)['part'] as num) < 1 ? 118 : 138) * e), libre(108 * e)];
                final rangs = (places.length + 1) ~/ 2;
                double haut(int rang) => rang == 0 ? 0 : 236.0 + (rang - 1) * 184;
                final auMenu = List<Json>.from(s.week?['menu']?['plats'] ?? const []).firstOrNull?['id'] as String? ?? s.recettes.firstOrNull?['id'] as String?;
                return Center(
                  heightFactor: 1,
                  child: SizedBox(
                    width: 360 * e,
                    height: (rangs == 1 ? 318 : haut(rangs - 1) + 188) * e,
                    child: Stack(
                      children: [
                        Positioned(left: 68 * e, top: 122 * e, child: auMenu == null ? Cocotte(email: Email.sapin, largeur: 224 * e, angle: 8) : CocotteRecette(auMenu, largeur: 224 * e, angle: 8)),
                        for (final (i, p) in places.indexed)
                          Positioned(top: haut(i ~/ 2) * e, left: i.isEven ? 10 * e : null, right: i.isOdd ? 10 * e : null, width: 142 * e, child: p.autour(context, droite: i.isOdd)),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

// Le nom du foyer, qu'on renomme ou qu'on échange contre un autre de ce téléphone.
class _Entete extends StatelessWidget {
  const _Entete(this.s);

  final AppState s;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final nom = s.me!['foyer']['nom'] as String;
    final encre = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 4, 4),
      child: Row(
        children: [
          Expanded(child: Semantics(container: true, header: true, child: Text(nom, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineLarge))),
          if (s.selecteur != null)
            Semantics(identifier: 'foyer-changer', child: IconButton(tooltip: t.foyChangerDeFoyer, color: encre, icon: const Icon(LucideIcons.chevronDown, size: 28), onPressed: () => ouvrirFoyers(context))),
          Semantics(identifier: 'renommer-foyer', child: IconButton(tooltip: t.foyerRenommer, color: encre, icon: const Icon(LucideIcons.pencil, size: 26), onPressed: () => renommerFoyer(context))),
        ],
      ),
    );
  }
}

// Une place à table : l'assiette et le nom dessous ; en grand texte, le nom passe à côté.
class _Place {
  const _Place({required this.id, required this.nom, this.detail, required this.lu, required this.assiette, required this.onTap});

  final String id, nom, lu;
  final String? detail;
  final Widget assiette;
  final VoidCallback onTap;

  Widget _toucher(Widget contenu) => Semantics(
    key: ValueKey(id),
    identifier: id,
    button: true,
    label: lu,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(type: MaterialType.transparency, child: InkWell(onTap: onTap, child: contenu)),
  );

  Widget _textes(BuildContext context, {bool droite = false}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: droite ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(nom, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: droite ? TextAlign.right : null, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge?.copyWith(height: 1)),
        if (detail != null) Text(detail!, textScaler: echelleTitre(context), style: theme.textTheme.titleSmall),
      ],
    );
  }

  Widget autour(BuildContext context, {required bool droite}) => _toucher(
    Column(
      crossAxisAlignment: droite ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        assiette,
        // le nom s'arrête avant l'anse de la cocotte
        Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 4), child: SizedBox(width: 112, child: _textes(context, droite: droite))),
      ],
    ),
  );

  Widget enLigne(BuildContext context) => _toucher(
    Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 20, 6),
      child: Row(children: [assiette, const SizedBox(width: 16), Expanded(child: _textes(context))]),
    ),
  );
}

// Ce qu'il ne faut jamais oublier, à l'encre sous la table : qui est allergique, et à quoi.
class AllergiesFoyer extends StatelessWidget {
  const AllergiesFoyer({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    final lignes = [
      for (final m in s.membres)
        if (List<String>.from(profilDe(m)['allergenes']) case final a when a.isNotEmpty) context.t.foyEstAllergique(m['nom'], allergiesEnMots(s, a)),
    ];
    if (lignes.isEmpty) return const SizedBox.shrink();
    return Bande(
      couleur: fond,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [for (final l in lignes) Text(l, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 18, height: 23 / 18, fontWeight: FontWeight.w800, color: texte))],
      ),
    );
  }
}

// « aux arachides et au lait »
String allergiesEnMots(AppState s, List<String> codes) => enumerer([for (final c in codes) traduction.foyAllergieA(c, s.referentiel.allergene(c))]);
