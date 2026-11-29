
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/bibliotheque.dart';
import '../recettes/recette_editor.dart';

// les raisons proposées pour « Pas pour nous… », transmises telles quelles au brief de l'assistant ; la dernière ouvre la saisie libre
List<String> _raisons(AppLocalizations t) => [t.semRaisonEpice, t.semRaisonLong, t.semRaisonSaison, t.semRaisonDejaMange, t.semRaisonPasEnvie, t.semRaisonAutre];

// Écarte l'idée de la semaine et garde la raison pour les prochaines idées de l'assistant.
Future<void> pasPourNous(BuildContext context, Json r) async {
  final s = AppScope.of(context);
  final t = context.t;
  final raison = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => ListView(
      shrinkWrap: true,
      children: [for (final x in _raisons(t)) ListTile(title: Text(x), onTap: () => Navigator.pop(sheet, x))],
    ),
  );
  if (raison == null || !context.mounted) return;
  var texte = raison;
  if (raison == t.semRaisonAutre) {
    final saisie = await _saisirRaison(context);
    if (saisie == null || saisie.isEmpty || !context.mounted) return;
    texte = saisie;
  }
  await run(context, () async => s.setWeek(await s.api.delete('/semaines/${s.cible}/recettes/${r['id']}', {'raison': texte}) as Json));
}

Future<String?> _saisirRaison(BuildContext context) async {
  final controller = TextEditingController();
  final texte = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(dialog.t.semPourquoiPas),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(hintText: dialog.t.semRaison),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(dialog.t.annuler)),
        FilledButton(onPressed: () => Navigator.pop(dialog, controller.text.trim()), child: Text(dialog.t.semOk)),
      ],
    ),
  );
  // pas de dispose() ici : la boîte de dialogue anime encore sa sortie quand ce code reprend, et utiliserait un contrôleur détruit
  return texte;
}

// Retrait sans confirmation, annulable depuis le SnackBar : les portions réglées ne se perdent pas pour un toucher de trop.
void retirerAvecAnnuler(BuildContext context, String nom, int avant, void Function(int) onPortions) {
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
  // le SnackBar « Ajoutée » attend que la feuille soit bien fermée : affiché pendant la transition, son délai ne se déclenche jamais
  final choisi = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    // la feuille est une autre route : les miniatures y relisent l'API par AppScope
    builder: (sheet) => AppScope(
      state: s,
      child: StatefulBuilder(
      builder: (sheet, setSheet) {
        final recettes = recettesFiltrees(s.recettes, recherche.text);
        return DraggableScrollableSheet(
          expand: false,
          builder: (_, controller) {
            final entete = [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(t.semToutesRecettes, style: Theme.of(sheet).textTheme.titleLarge),
              ),
              TextField(
                controller: recherche,
                decoration: InputDecoration(labelText: t.semRechercher, prefixIcon: const Icon(LucideIcons.search)),
                onChanged: (_) => setSheet(() {}),
              ),
              const SizedBox(height: 8),
              Align(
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
              padding: const EdgeInsets.symmetric(horizontal: 16),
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
