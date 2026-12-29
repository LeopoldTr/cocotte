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
import '../recettes/avis_foyer.dart';
import '../recettes/filtres.dart';
import 'bandes.dart';

// « Remplacer » : 2 ou 3 recettes qui tiennent à la place du plat, à portions égales, puis l'échange ; une direction les retrie.
// repas : ceux du plat dans le plan validé, qui changent tous
// appliquer : l'échange dans le plan validé (PUT /plan/plats), à la place de celui de la sélection
Future<void> remplacer(BuildContext context, String semaine, Json r, {List<String> repas = const [], Future<dynamic> Function(String par)? appliquer}) async {
  final s = AppScope.of(context);
  final t = context.t;
  final par = await feuille<Json>(context, couleur: Theme.of(context).colorScheme.surface, builder: (_) => _Alternatives(semaine, r, repas));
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

class _Alternatives extends StatefulWidget {
  const _Alternatives(this.semaine, this.r, this.repas);

  final String semaine;
  final Json r;
  final List<String> repas;

  @override
  State<_Alternatives> createState() => _AlternativesState();
}

class _AlternativesState extends State<_Alternatives> {
  // les deux directions qu'on demande le plus souvent (envies Jev, ?envie=)
  String? direction;
  Future<List<Json>>? alternatives;

  Future<List<Json>> _charger() => AppScope.of(context).api
      .get('/semaines/${widget.semaine}/remplacer/${widget.r['id']}${direction == null ? '' : '?envie=$direction'}')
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
              Semantics(header: true, namesRoute: true, child: Text(t.semRemplacerTitre(widget.r['nom'] as String), textScaler: echelleTitre(context), style: theme.textTheme.headlineLarge)),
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
            if (etat.hasError) return message(t.semAlternativesErreur);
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
