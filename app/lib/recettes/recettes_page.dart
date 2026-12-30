import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/ecran_vide.dart';
import '../core/feuille.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../semaine/semaine_page.dart';
import 'bande_recette.dart';
import 'bibliotheque.dart';
import 'decouvrir.dart';
import 'filtres.dart';
import 'recette_editor.dart';
import 'recherche.dart';

// Toutes les recettes du foyer, en bandes : la recherche par nom, les filtres, et la porte de Découvrir.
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

  void _effacer() => setState(recherche.clear);

  void _decouvrir() {
    final s = AppScope.of(context);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: const Decouvrir())));
  }

  void _creer() {
    final s = AppScope.of(context);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: const RecetteEditor())));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    if (s.me == null && !s.loading) return EcranNonCharge(t.recErreurTitre, onReessayer: s.refresh);
    final week = s.semaineDe(s.cible);
    final addable = week != null && week['menu'] == null;
    final pas = (week?['pas'] as num?)?.round() ?? 2;
    int portions(String id) => (List<Json>.from(week?['propositions'] ?? const []).where((p) => p['recette']['id'] == id).firstOrNull?['portions'] as int?) ?? 0;
    final q = recherche.text.trim();
    final trouvees = recettesFiltrees(s.recettes, q);
    final recettes = trouvees.where(filtres.garde).toList();
    final teintes = teintesDe(recettes);
    final filtree = filtres.puces.isNotEmpty;
    final cuisines = {for (final r in s.recettes) r['cuisine'] as String}.toList()..sort((a, b) => nomCuisine(a).compareTo(nomCuisine(b)));
    final titre = switch ((q.isEmpty, recettes.length)) {
      (true, final n) when filtree => n == 0 ? t.recAucunPlatNeVa : t.recPlatsVont(n),
      (true, _) => t.recEnvie,
      (false, 0) when trouvees.isEmpty => t.recRienAuNom(q),
      (false, final n) => t.recPlatsPour(n, q),
    };
    final rien = recettes.isEmpty && !s.loading;
    final entete = [
      Padding(
        // les jambages du titre dépassent de sa ligne
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 7),
        child: Semantics(container: true, header: true, liveRegion: q.isNotEmpty, child: Text(titre, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 38))),
      ),
      ChampRecherche(recherche, onChange: () => setState(() {}), onEffacer: _effacer, filtres: BoutonFiltres(filtres, court: q.isNotEmpty, recettes: trouvees, cuisines: cuisines, onChange: (f) => setState(() => filtres = f))),
      if (filtree) FiltresActifs(filtres, onChange: (f) => setState(() => filtres = f)),
      const SizedBox(height: 12),
      // le catalogue partagé en cartes, hors de toute semaine : les réponses de chacun font le match du foyer
      if (q.isEmpty) BandeDecouvrir(s.recettes, onTap: _decouvrir),
      // toujours à la même place, et là où on constate qu'elle manque
      if (q.isEmpty || trouvees.isEmpty) ActionFeuille(LucideIcons.plus, t.semCreerRecette, id: 'creer-recette', onTap: _creer),
      if (rien)
        RienTrouve(
          texte: trouvees.isEmpty
              ? t.recRechercheNom
              : q.isEmpty
              ? t.recFiltresTropSerres
              : t.recFiltresCachent(trouvees.length),
          action: trouvees.isEmpty ? t.recEffacerRecherche : t.recRetirerFiltres,
          onAction: trouvees.isEmpty ? _effacer : () => setState(() => filtres = Filtres()),
          onDecouvrir: q.isEmpty ? null : _decouvrir,
        ),
    ];
    final fin = filtree && recettes.isNotEmpty;
    // le catalogue fait ~250 recettes : seules les bandes visibles se construisent
    final liste = ListView.builder(
      controller: defilement,
      padding: sousLaBarre(context, EdgeInsets.zero),
      itemCount: entete.length + recettes.length + (fin ? 1 : 0),
      itemBuilder: (context, i) {
        // l'en-tête garde son fond quand la page est verte ; toujours le même arbre, sinon la recherche perdrait le clavier au premier mot sans résultat
        if (i < entete.length) return ColoredBox(color: Theme.of(context).colorScheme.surface, child: entete[i]);
        final n = i - entete.length;
        if (n == recettes.length) return Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), child: Text(t.recCestToutFiltres(filtres.puces.length), style: Theme.of(context).textTheme.bodyLarge));
        final r = recettes[n];
        final id = r['id'] as String;
        return BandeRecette(
          r,
          teinte: teintes[n],
          aGauche: n.isOdd,
          choisies: addable ? portions(id) : 0,
          onTap: () => ouvrirRecette(context, id, portions: portions(id), onPortions: addable ? (p) => _choisir(id, p) : null, pas: pas),
        );
      },
    );
    return Stack(
      children: [
        // rien trouvé : la page est verte jusqu'en bas
        ColoredBox(color: rien ? Teinte.pois.de(context) : Theme.of(context).colorScheme.surface, child: liste),
        Positioned(right: 16, bottom: MediaQuery.paddingOf(context).bottom + 16, child: _HautDeListe(enBas, defilement)),
      ],
    );
  }
}

// Au-dessus de la barre du bas, à portée de pouce : le bouton n'apparaît qu'une fois la recherche hors de vue.
class _HautDeListe extends StatelessWidget {
  const _HautDeListe(this.enBas, this.defilement);

  final ValueNotifier<bool> enBas;
  final ScrollController defilement;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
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
            child: IconButton.filled(
              constraints: const BoxConstraints.tightFor(width: 52, height: 52),
              tooltip: context.t.recRevenirEnHaut,
              onPressed: () => defilement.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic),
              icon: const Icon(LucideIcons.arrowUp),
            ),
          ),
        ),
      ),
    ),
  );
}
