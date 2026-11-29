import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/weeks.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../semaine/semaine_page.dart';
import 'bibliotheque.dart';
import 'decouvrir.dart';
import 'filtres.dart';

// Toutes les recettes du foyer, en plein écran : jusque-là, seule la feuille ouverte depuis Semaine (idees.dart) y donnait accès.
class RecettesPage extends StatefulWidget {
  const RecettesPage({super.key});

  @override
  State<RecettesPage> createState() => _RecettesPageState();
}

class _RecettesPageState extends State<RecettesPage> {
  final recherche = TextEditingController();
  final defilement = ScrollController();
  final enBas = ValueNotifier(false);
  var filtres = Filtres();

  @override
  void initState() {
    super.initState();
    defilement.addListener(() => enBas.value = defilement.offset > 600);
  }

  @override
  void dispose() {
    recherche.dispose();
    defilement.dispose();
    enBas.dispose();
    super.dispose();
  }

  // la semaine en cours n'est modifiable que tant qu'elle n'a pas été transformée en menu (plan de cuisine)
  Future<void> _choisir(String id, int portions) async {
    final s = AppScope.of(context);
    await run(context, () async => s.choisir(s.cible, id, portions));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final week = s.semaineDe(s.cible);
    final addable = week != null && week['menu'] == null;
    final pas = (week?['pas'] as num?)?.round() ?? 2;
    int portions(String id) => (List<Json>.from(week?['propositions'] ?? const []).where((p) => p['recette']['id'] == id).firstOrNull?['portions'] as int?) ?? 0;
    final trouvees = recettesFiltrees(s.recettes, recherche.text);
    final recettes = trouvees.where(filtres.garde).toList();
    final cuisines = {for (final r in s.recettes) r['cuisine'] as String}.toList()..sort();
    final entete = [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: TextField(
          controller: recherche,
          decoration: InputDecoration(labelText: context.t.recRechercher, prefixIcon: const Icon(LucideIcons.search)),
          onChanged: (_) => setState(() {}),
        ),
      ),
      BarreFiltres(filtres, recettes: trouvees, cuisines: cuisines, onChange: (f) => setState(() => filtres = f)),
      // le catalogue partagé en cartes, hors de toute semaine : les réponses de chacun font le match du foyer
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Semantics(
          identifier: 'decouvrir',
          child: FilledButton.tonalIcon(
            icon: const Icon(LucideIcons.layers),
            label: Text(context.t.recDecouvrirDesRecettes),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: const Decouvrir()))),
          ),
        ),
      ),
      if (recettes.isEmpty) Padding(padding: const EdgeInsets.all(16), child: EmptyCard(context.t.recAucuneAvecFiltres, pose: Pose.cherche)),
    ];
    // le catalogue fait ~250 recettes : seules les tuiles visibles se construisent
    final liste = ListView.builder(
      controller: defilement,
      padding: sousLaBarre(context, EdgeInsets.zero),
      itemCount: entete.length + recettes.length,
      itemBuilder: (context, i) {
        if (i < entete.length) return entete[i];
        final r = recettes[i - entete.length];
        return RecetteTile(
          r,
          trailing: addable && portions(r['id']) > 0 ? Text(portionsDe(portions(r['id']))) : null,
          onTap: () => ouvrirRecette(
            context,
            r['id'] as String,
            portions: portions(r['id']),
            onPortions: addable ? (p) => _choisir(r['id'] as String, p) : null,
            pas: pas,
          ),
        );
      },
    );
    return Stack(
      children: [
        liste,
        // au-dessus de la barre flottante, à portée de pouce : le bouton n'apparaît qu'une fois la recherche hors de vue
        Positioned(
          right: 16,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
          child: ValueListenableBuilder(
            valueListenable: enBas,
            builder: (context, visible, _) => IgnorePointer(
              ignoring: !visible,
              child: ExcludeSemantics(
              excluding: !visible,
              child: AnimatedScale(
              scale: visible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Semantics(
                identifier: 'haut-de-liste',
                child: FloatingActionButton.small(
                  heroTag: null,
                  tooltip: context.t.recRevenirEnHaut,
                  onPressed: () => defilement.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic),
                  child: const Icon(LucideIcons.arrowUp),
                ),
              ),
            ),
            ),
            ),
          ),
        ),
      ],
    );
  }
}
