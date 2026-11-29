import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/avis_foyer.dart';
import '../recettes/filtres.dart';

// La semaine proposée (POST /proposer, sans LLM) en cours, ou ce qui l'a empêchée : rien ne tient (422) → les idées de l'assistant prennent le relais.
class CarteProposition extends StatelessWidget {
  const CarteProposition({super.key, required this.enCours, required this.erreur, required this.rienNeTient, required this.onAssistant, required this.onReessayer});

  final bool enCours;
  final String? erreur;
  // le serveur n'a trouvé aucune semaine qui tienne avec les favoris et le catalogue
  final bool rienNeTient;
  final VoidCallback onAssistant;
  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) {
    if (enCours) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [Text(context.t.semJeCompose), const LinearProgressIndicator()],
          ),
        ),
      );
    }
    return EmptyCard(
      erreur!,
      pose: rienNeTient ? Pose.reflechit : Pose.oups,
      action: rienNeTient
          ? Semantics(
              identifier: 'idees-assistant-vide',
              child: FilledButton.tonalIcon(icon: const Icon(LucideIcons.sparkles), label: Text(context.t.semIdeesAssistant), onPressed: onAssistant),
            )
          : TextButton(onPressed: onReessayer, child: Text(context.t.semReessayer)),
    );
  }
}

// les deux directions qu'on demande le plus souvent en remplaçant un plat (envies Jev, ?envie=)
Map<String, String> _directions(AppLocalizations t) => {'frais_leger': t.semPlusLeger, 'reconfortant': t.semPlusReconfortant};

// « Remplacer » sur un plat choisi : 2 ou 3 recettes qui tiennent à sa place, à portions égales, puis l'échange ; « Plus léger » ou « Plus réconfortant » les retrie.
// appliquer : l'échange dans le plan validé (PUT /plan/plats), à la place de celui de la sélection
Future<void> remplacer(BuildContext context, String semaine, Json r, {Future<dynamic> Function(String par)? appliquer}) async {
  final s = AppScope.of(context);
  final t = context.t;
  Future<List<Json>> charger(String? envie) =>
      s.api.get('/semaines/$semaine/remplacer/${r['id']}${envie == null ? '' : '?envie=$envie'}').then((x) => List<Json>.from(x as List));
  var alternatives = charger(null);
  String? direction;
  final par = await showModalBottomSheet<Json>(
    context: context,
    showDragHandle: true,
    // la feuille est une autre route : les miniatures y relisent l'API par AppScope
    builder: (sheet) => AppScope(
      state: s,
      child: SafeArea(
        child: StatefulBuilder(
          builder: (sheet, setSheet) => FutureBuilder<List<Json>>(
          future: alternatives,
          builder: (sheet, etat) {
            final theme = Theme.of(sheet);
            final liste = etat.data;
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Semantics(header: true, child: Text(t.semRemplacerTitre(r['nom']), style: theme.textTheme.titleLarge)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final MapEntry(key: id, value: libelle) in _directions(t).entries)
                        Semantics(
                          key: ValueKey('direction-$id'),
                          identifier: 'direction-$id',
                          child: ChoiceChip(
                            label: Text(libelle),
                            selected: direction == id,
                            onSelected: (oui) => setSheet(() {
                              direction = oui ? id : null;
                              alternatives = charger(direction);
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
                if (etat.hasError)
                  Padding(padding: const EdgeInsets.all(16), child: Text(t.semAlternativesErreur))
                else if (liste == null)
                  const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())
                else if (liste.isEmpty)
                  Padding(padding: const EdgeInsets.all(16), child: Text(t.semAucuneAlternative))
                else
                  for (final a in liste)
                    Semantics(
                      key: ValueKey('alternative-${a['id']}'),
                      identifier: 'alternative-${repere(a['nom'])}',
                      child: ListTile(
                        leading: IllustrationRecette(a['id'] as String, largeur: 56),
                        title: Text(a['nom'] as String),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${a['cuisine']} · ${duree(dureeRecette(a))} · ${t.semParPortion(euros(a['cout_portion'] as num))}'),
                            if (a['avis_foyer'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: BadgeFoyer(a)),
                          ],
                        ),
                        onTap: () => Navigator.pop(sheet, a),
                      ),
                    ),
              ],
            );
          },
        ),
        ),
      ),
    ),
  );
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
