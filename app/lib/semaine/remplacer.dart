import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/feuille.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/allergies.dart';
import '../recettes/avis_foyer.dart';
import '../recettes/filtres.dart';
import 'bandes.dart';
import 'deja_cuisine.dart';

// « Remplacer » : 2 ou 3 recettes qui tiennent à la place du plat, à portions égales, puis l'échange ; une direction les retrie.
// repas : ceux du plat dans le plan validé, qui changent tous
// appliquer : l'échange dans le plan validé (PUT /plan/plats), à la place de celui de la sélection
Future<void> remplacer(BuildContext context, String semaine, Json r, {List<String> repas = const [], Future<dynamic> Function(String par)? appliquer}) async {
  final s = AppScope.of(context);
  final t = context.t;
  if (!await quitteCuisine(context, semaine, r['id'] as String, r['nom'] as String, remplace: true) || !context.mounted) return;
  final par = await _choisir(context, titre: t.semRemplacerTitre(r['nom'] as String), route: appliquer == null ? '/semaines/$semaine/remplacer/${r['id']}' : '/semaines/$semaine/plan/plats/${r['id']}', repas: repas);
  if (par == null || !context.mounted) return;
  await run(context, () async {
    final id = par['id'] as String;
    s.setWeek(await (appliquer ?? (par) => s.api.post('/semaines/$semaine/remplacer/${r['id']}', {'par': par}))(id) as Json);
    // une alternative du catalogue pas encore lue (bibliothèque en cache) : sa fiche s'ouvre quand même
    if (s.recette(id) == null) await s.loadRecettes();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(snack(t.semRemplaceePar(r['nom'], par['nom'])));
    }
  });
}

// Un repas du plan validé resté vide : les mêmes propositions, et la choisie s'ajoute au plan pour ce seul repas. quand : « vendredi soir »
Future<void> remplirRepas(BuildContext context, String semaine, {required int jour, required String moment, required String quand}) async {
  final s = AppScope.of(context);
  final t = context.t;
  final route = '/semaines/$semaine/plan/repas/$jour/$moment';
  final par = await _choisir(context, titre: t.semUnPlatPour(quand), route: route);
  if (par == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  await run(context, () async {
    s.setWeek(await s.api.post(route, {'par': par['id']}) as Json);
    if (s.recette(par['id'] as String) == null) await s.loadRecettes();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        snack(
          t.semPlatPrevu(par['nom'] as String, quand),
          annuler: () async {
            try {
              s.setWeek(await s.api.delete('/semaines/$semaine/plan/plats/${par['id']}') as Json);
            } on Exception catch (e) {
              messenger.showSnackBar(snack(e is ApiError ? '$e' : t.pasDeConnexion));
            }
          },
        ),
      );
  });
}

Future<Json?> _choisir(BuildContext context, {required String titre, required String route, List<String> repas = const []}) =>
    feuille<Json>(context, couleur: Theme.of(context).colorScheme.surface, builder: (_) => _Alternatives(titre, route, repas));

class _Alternatives extends StatefulWidget {
  const _Alternatives(this.titre, this.route, this.repas);

  final String titre;
  final String route;
  final List<String> repas;

  @override
  State<_Alternatives> createState() => _AlternativesState();
}

class _AlternativesState extends State<_Alternatives> {
  // les deux directions qu'on demande le plus souvent (envies Jev, ?envie=)
  String? direction;
  Future<List<Json>>? alternatives;

  Future<List<Json>> _charger() => AppScope.of(context).api
      .get('${widget.route}${direction == null ? '' : '?envie=$direction'}')
      .then((x) => List<Json>.from(x as List));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    alternatives ??= _charger();
  }

  // le mot déjà choisi se retire : on revient à l'ordre du foyer
  void _diriger(String id) => setState(() {
    direction = direction == id ? null : id;
    alternatives = _charger();
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    Widget message(String texte) => Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), child: Text(texte, style: theme.textTheme.bodyLarge));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, namesRoute: true, child: Text(widget.titre, textScaler: echelleTitre(context), style: theme.textTheme.headlineLarge)),
              if (widget.repas.length > 1) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t.semRemplacerRepas(widget.repas.length, widget.repas.join(', ')), style: theme.textTheme.bodyLarge)),
              ChoixMots(
                [
                  (valeur: 'frais_leger', texte: t.semPlusLeger, id: 'direction-frais_leger', lu: null),
                  (valeur: 'reconfortant', texte: t.semPlusReconfortant, id: 'direction-reconfortant', lu: null),
                ],
                choisis: {direction},
                onChoisir: (d) => _diriger(d!),
              ),
            ],
          ),
        ),
        FutureBuilder<List<Json>>(
          future: alternatives,
          builder: (context, etat) {
            if (etat.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.fromLTRB(20, 24, 20, 40), child: LinearProgressIndicator());
            // ce que le serveur refuse, il dit pourquoi (« valide-les d'abord »)
            if (etat.hasError) {
              return message(switch (etat.error) {
                final ApiError e when e.parApi && e.status == 409 => majuscule('$e'),
                _ => t.semAlternativesErreur,
              });
            }
            final liste = etat.data!;
            if (liste.isEmpty) return message(t.semAucuneAlternative);
            final teintes = teintesVoisines([for (final a in liste) a['id'] as String]);
            return Column(children: [for (final (i, a) in liste.indexed) _Alternative(a, teintes[i])]);
          },
        ),
      ],
    );
  }
}

class _Alternative extends StatelessWidget {
  const _Alternative(this.a, this.teinte);

  final Json a;
  final Teinte teinte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final cocotte = CocotteRecette(a['id'] as String, largeur: 124);
    final mots = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(a['nom'] as String, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge),
        Text([nomCuisine(a['cuisine']), duree(dureeRecette(a)), t.semParPortion(euros(a['cout_portion'] as num))].join(', '), style: theme.textTheme.bodyMedium),
        for (final x in aEviter(a)) LigneIcone(LucideIcons.circleAlert, x),
        if (a['avis_foyer'] != null) BadgeFoyer(a),
      ],
    );
    return Semantics(
      key: ValueKey('alternative-${a['id']}'),
      identifier: 'alternative-${repere(a['nom'])}',
      button: true,
      child: Material(
        color: teinte.de(context),
        child: InkWell(
          onTap: () => Navigator.pop(context, a),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
            // en grand texte, la cocotte passe au-dessus : un mot long ne se coupe pas
            child: texteAgrandi(context)
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [cocotte, Padding(padding: const EdgeInsets.only(left: 12), child: mots)])
                : Row(spacing: 12, children: [cocotte, Expanded(child: mots)]),
          ),
        ),
      ),
    );
  }
}
