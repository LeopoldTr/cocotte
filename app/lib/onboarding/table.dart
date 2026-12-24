import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../foyer/membres.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;

// La table du foyer : une assiette par personne autour de la cocotte, et une place libre pour la suivante.
class TableDuFoyer extends StatelessWidget {
  const TableDuFoyer({super.key});

  static const _cocotte = ['chicken-leg-raw', 'chickpeas', 'carrot', 'yellow-onion'];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final largeur = min(MediaQuery.sizeOf(context).width, 480.0);
    final places = <Widget Function(bool droite)>[
      for (final m in s.membres) (droite) => _personne(context, s, m, droite, largeur * .38),
      (droite) => _libre(context, droite, largeur * .3),
    ];
    return Center(
      child: SizedBox(
        width: largeur,
        child: Stack(
          children: [
            // en grand texte les noms prennent toute la place : la cocotte se retire
            if (!texteAgrandi(context))
              Positioned(
                left: largeur * .19,
                top: largeur * .36,
                child: Cocotte(email: Email.sapin, largeur: largeur * .62, angle: 8, contenu: const IngredientsDessines(_cocotte)),
              ),
            Column(
              children: [
                for (var i = 0; i < places.length; i += 2)
                  Padding(
                    padding: EdgeInsets.only(bottom: largeur * .15),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: places[i](false)),
                        Expanded(child: i + 1 < places.length ? places[i + 1](true) : const SizedBox()),
                      ],
                    ),
                  ),
                // une seule rangée laisse la cocotte dépasser dessous
                if (places.length < 3) SizedBox(height: largeur * .36),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _personne(BuildContext context, AppState s, Json m, bool droite, double cote) {
    final moi = m['id'] == s.me?['membre']?['id'];
    final enfant = (profilDe(m)['part'] as num) < 1;
    return _place(
      context,
      id: 'personne-${repere(m['nom'])}',
      droite: droite,
      assiette: AssietteMembre(m, largeur: cote),
      nom: m['nom'],
      detail: moi ? context.t.qToi : (enfant ? context.t.enfant.toLowerCase() : null),
      lu: '${moi ? context.t.moiSuffixe(m['nom']) : m['nom']}, ${resume(m, s.referentiel)}',
      onTap: () => ouvrirProfil(context, m['id']),
    );
  }

  Widget _libre(BuildContext context, bool droite, double cote) => _place(
    context,
    id: 'ajouter-personne',
    droite: droite,
    assiette: Assiette.libre(largeur: cote),
    nom: context.t.ajouter,
    detail: context.t.qUneAssiette,
    lu: context.t.foyerAjouterPersonne,
    onTap: () => ajouterPersonne(context),
  );

  Widget _place(BuildContext context, {required String id, required bool droite, required Widget assiette, required String nom, String? detail, required String lu, required VoidCallback onTap}) {
    final theme = Theme.of(context);
    final cote = droite ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    return Semantics(
      key: ValueKey(id),
      identifier: id,
      button: true,
      label: lu,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(droite ? 0 : 10, 0, droite ? 10 : 0, 0),
          child: Column(
            crossAxisAlignment: cote,
            children: [
              assiette,
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: Column(
                  crossAxisAlignment: cote,
                  children: [
                    // un long prénom rétrécit plutôt que de passer sur la cocotte
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: texteAgrandi(context) ? double.infinity : 92),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(nom, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge)),
                    ),
                    if (detail != null) Text(detail, style: theme.textTheme.titleSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
