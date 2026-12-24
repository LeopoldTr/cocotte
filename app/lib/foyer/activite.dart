import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'foyer.dart';
import 'sous_page.dart';

// Les derniers événements du foyer, du plus récent au plus ancien.
class PageActivite extends StatefulWidget {
  const PageActivite({super.key});

  @override
  State<PageActivite> createState() => _PageActiviteState();
}

class _PageActiviteState extends State<PageActivite> {
  bool tout = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final evenements = List<Json>.from(s.me?['evenements'] ?? const []);
    final vus = tout ? evenements : evenements.take(5).toList();
    return PageFoyer(
      titre: t.foyQuoiDeNeuf,
      fond: Teinte.lavande,
      dessin: const PictoImage(Picto.historique, taille: 92),
      enfants: [
        if (evenements.isEmpty) EmptyCard(t.regActiviteVide),
        for (final (i, e) in vus.indexed)
          LigneFoyer(phrase(e), lecture: true, trait: i < vus.length - 1, detail: horodatage(DateTime.parse(e['cree_le']).toLocal(), s.maintenant)),
        if (vus.length < evenements.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Align(alignment: Alignment.centerLeft, child: LienSouligne(t.regToutAfficher(evenements.length), id: 'activite-tout', onTap: () => setState(() => tout = true))),
          ),
      ],
    );
  }
}

// Ingrédients appris dont l'aliment CIQUAL n'a pas été choisi avec assez de confiance : un membre tranche.
class AValider extends StatelessWidget {
  const AValider({super.key});

  Future<void> _trancher(BuildContext context, Json c) async {
    final s = AppScope.of(context);
    final t = context.t;
    final candidats = List<Json>.from(c['candidats']);
    final choix = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Teinte.menthe.de(context),
      builder: (feuille) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(top: 22, bottom: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Semantics(container: true, header: true, namesRoute: true, child: Text(c['nom'], textScaler: echelleTitre(feuille), style: Theme.of(feuille).textTheme.headlineLarge)),
            ),
            for (final k in candidats) LigneFoyer(k['nom'], lecture: true, onTap: () => Navigator.pop(feuille, {'ciqual': k['code']})),
            LigneFoyer(t.regAucunNeCorrespond, trait: false, onTap: () => Navigator.pop(feuille, {'ciqual': null})),
          ],
        ),
      ),
    );
    if (choix == null || !context.mounted) return;
    await run(context, () async {
      await s.api.put('/ingredients/${Uri.encodeComponent(c['nom'])}', choix);
      await s.loadCatalogue();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final items = s.catalogue.where((c) => c['statut'] == 'a_valider').toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BandeReglage(context.t.regAValider, enfants: [Padding(padding: const EdgeInsets.only(top: 4), child: Text(context.t.regAValiderAide, style: Theme.of(context).textTheme.bodyLarge))]),
        for (final (i, c) in items.indexed) LigneFoyer(c['nom'], avant: FoodIcon(c['nom'], size: 48), trait: i < items.length - 1, onTap: () => _trancher(context, c)),
      ],
    );
  }
}
