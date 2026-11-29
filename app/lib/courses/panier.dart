import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../l10n/l10n.dart';
import 'achats.dart';
import 'ligne.dart';

// La section repliable des articles déjà cochés.
class PanierCard extends StatelessWidget {
  const PanierCard({super.key, required this.nbPanier, required this.groupes, required this.cle, required this.ajoutsCoches, required this.ligneCourse, required this.onDecocherAjout});

  final int nbPanier;
  final Map<String, Groupe> groupes;
  final GlobalKey Function(String) cle;
  final List<Json> ajoutsCoches;
  final Widget Function(Json c, {String? quantite}) ligneCourse;
  final void Function(Json a) onDecocherAjout;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      // dépliée ou non, elle le reste quand un groupe apparaît au-dessus
      key: const PageStorageKey('panier'),
      leading: Semantics(identifier: 'panier', child: const PictoImage(Picto.courses)),
      shape: const Border(),
      title: Text(context.t.couDansLePanier(nbPanier)),
      children: [
        for (final entry in groupes.entries)
          GroupeCourses(
            repliKey: cle('panier:${entry.key}'),
            titre: entry.key,
            identifiant: 'panier-groupe',
            replie: false,
            items: [
              for (final it in entry.value) (key: cle('panier:${entry.key}:${it.c['ajout'] == true ? it.c['id'] : it.c['nom']}'), replie: false, child: ligneCourse(it.c, quantite: it.quantite)),
            ],
          ),
        if (ajoutsCoches.isNotEmpty)
          GroupeCourses(
            repliKey: cle('panier:ajouts'),
            titre: context.t.couAjouts,
            identifiant: 'panier-groupe',
            replie: false,
            items: [
              for (final a in ajoutsCoches)
                (key: cle('panier:ajouts:${a['id']}'), replie: false, child: LigneAjout(a, coche: true, onCocher: () => onDecocherAjout(a))),
            ],
          ),
      ],
    ),
  );
}
