
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/feuille.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/bibliotheque.dart';
import '../recettes/recette_editor.dart';
import 'deja_cuisine.dart';

// les raisons proposées pour « Pas pour nous… », transmises telles quelles au brief de l'assistant ; la dernière ouvre la saisie libre
List<String> _raisons(AppLocalizations t) => [t.semRaisonEpice, t.semRaisonLong, t.semRaisonSaison, t.semRaisonDejaMange, t.semRaisonPasEnvie, t.semRaisonAutre];

// Écarte l'idée de la semaine et garde la raison pour les prochaines idées de l'assistant.
Future<void> pasPourNous(BuildContext context, Json r) async {
  final s = AppScope.of(context);
  final t = context.t;
  if (!await quitteCuisine(context, s.cible, r['id'] as String, r['nom'] as String) || !context.mounted) return;
  final raison = await feuille<String>(
    context,
    couleur: Teinte.radis.de(context),
    builder: (feuille) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Semantics(header: true, namesRoute: true, child: Text(t.semPourquoiPas, textScaler: echelleTitre(feuille), style: Theme.of(feuille).textTheme.headlineLarge)),
          Text(t.semPourquoiPasDetail(r['nom'] as String), style: Theme.of(feuille).textTheme.bodyLarge),
          ChoixMots([for (final x in _raisons(t)) (valeur: x, texte: x, id: null, lu: null)], choisis: const <String>{}, onChoisir: (x) => Navigator.pop(feuille, x)),
        ],
      ),
    ),
  );
  if (raison == null || !context.mounted) return;
  final texte = raison == t.semRaisonAutre ? await demander(context, titre: t.semPourquoiPas, label: t.semRaison, action: t.semOk, idChamp: 'raison', idAction: 'raison-ok', fond: Teinte.radis, email: Email.sapin, longueurMax: 200) : raison;
  if (texte == null || !context.mounted) return;
  await run(context, () async => s.setWeek(await s.api.delete('/semaines/${s.cible}/recettes/${r['id']}', {'raison': texte}) as Json));
}

// Retrait sans confirmation, annulable depuis le SnackBar : les portions réglées ne se perdent pas pour un toucher de trop.
// Déjà cuisiné, il prévient d'abord.
Future<void> retirerAvecAnnuler(BuildContext context, String semaine, String id, String nom, int avant, void Function(int) onPortions) async {
  if (!await quitteCuisine(context, semaine, id, nom) || !context.mounted) return;
  onPortions(0);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      snack(
        context.t.semRetiree(nom),
        annuler: () => onPortions(avant),
      ),
    );
}

// Une envie, cherchée partout dans le nom : « dinde » retrouve « Dinde tomate ».
Future<void> bibliotheque(BuildContext context, int Function(String) portions, Future<void> Function(String, int) choisir, int pas) async {
  final s = AppScope.of(context);
  final t = context.t;
  final recherche = TextEditingController();
  final hauteur = DraggableScrollableController();
  var montee = false;
  // le SnackBar « Ajoutée » attend que la feuille soit bien fermée : affiché pendant la transition, son délai ne se déclenche jamais
  final choisi = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // la feuille est une autre route : les miniatures y relisent l'API par AppScope
    builder: (sheet) => AppScope(
      state: s,
      child: StatefulBuilder(
      builder: (sheet, setSheet) {
        final recettes = recettesFiltrees(s.recettes, recherche.text);
        // le clavier prend le bas de l'écran : la feuille monte au-dessus de lui, jusqu'en haut, pour que les résultats se voient
        final clavier = MediaQuery.viewInsetsOf(sheet).bottom;
        if (clavier > 0 && !montee) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (hauteur.isAttached) hauteur.jumpTo(1);
          });
        }
        montee = clavier > 0;
        return Padding(
          padding: EdgeInsets.only(bottom: clavier),
          child: DraggableScrollableSheet(
          expand: false,
          controller: hauteur,
          builder: (_, controller) {
            final entete = [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 24, 0, 16),
                child: Semantics(header: true, namesRoute: true, child: Text(t.semToutesRecettes, textScaler: echelleTitre(sheet), style: Theme.of(sheet).textTheme.headlineLarge)),
              ),
              TextField(
                controller: recherche,
                decoration: InputDecoration(labelText: t.semRechercher, prefixIcon: const Icon(LucideIcons.search)),
                onChanged: (_) => setSheet(() {}),
              ),
              const SizedBox(height: 8),
              if (recherche.text.trim() case final q when q.isNotEmpty && recettes.isEmpty) ...[
                Semantics(liveRegion: true, child: Text(t.recRienAuNom(q), style: Theme.of(sheet).textTheme.titleLarge)),
                Text(t.recRechercheNom, style: Theme.of(sheet).textTheme.bodyLarge),
              ],
              // comme dans l'onglet Recettes : pendant une recherche qui trouve, la place va aux résultats
              if (recherche.text.trim().isEmpty || recettes.isEmpty) Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(LucideIcons.plus),
                  label: Text(t.semCreerRecette),
                  onPressed: () {
                    Navigator.pop(sheet);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AppScope(state: s, child: const RecetteEditor()),
                      ),
                    );
                  },
                ),
              ),
            ];
            // le catalogue fait ~250 recettes : seules les tuiles visibles se construisent
            return ListView.builder(
              controller: controller,
              // la dernière recette reste au-dessus de la barre de gestes
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewPaddingOf(sheet).bottom),
              itemCount: entete.length + recettes.length,
              itemBuilder: (_, i) {
                if (i < entete.length) return entete[i];
                final r = recettes[i - entete.length];
                return RecetteTile(
                  r,
                  trailing: portions(r['id']) > 0 ? Text(portionsDe(portions(r['id']))) : const Icon(LucideIcons.plus),
                  onTap: () => Navigator.pop(sheet, r['id'] as String),
                );
              },
            );
          },
          ),
        );
      },
    ),
    ),
  );
  // pas de dispose() ici : la feuille anime encore sa sortie quand ce code reprend, et utiliserait un contrôleur détruit
  if (choisi == null || portions(choisi) != 0 || !context.mounted) return;
  await choisir(choisi, 2 * pas);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      snack(
        t.semAjoutee,
        annuler: () => choisir(choisi, 0),
      ),
    );
}
