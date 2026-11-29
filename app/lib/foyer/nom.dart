import 'package:material_ui/material_ui.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Le nom du foyer se change dans une boîte de dialogue ; le serveur garde le nom rogné.
Future<void> renommerFoyer(BuildContext context) async {
  final s = AppScope.of(context);
  final actuel = s.me!['foyer']['nom'] as String;
  final controller = TextEditingController(text: actuel)..selection = TextSelection(baseOffset: 0, extentOffset: actuel.length);
  final nom = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.t.foyerRenommer),
      content: Semantics(
        identifier: 'champ-nom-foyer',
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 200,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
          decoration: InputDecoration(labelText: context.t.foyerNomChamp),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t.annuler)),
        Semantics(
          identifier: 'nom-foyer-enregistrer',
          child: FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(context.t.enregistrer)),
        ),
      ],
    ),
  );
  if (nom == null || nom.isEmpty || nom == s.me!['foyer']['nom'] || !context.mounted) return;
  await run(context, () async {
    await s.api.put('/foyer', {'nom': nom});
    await s.refresh();
  });
}
