import 'package:material_ui/material_ui.dart';

import '../core/grand_champ.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Le nom du foyer se change sur sa propre page ; le serveur garde le nom rogné.
Future<void> renommerFoyer(BuildContext context) async {
  final s = AppScope.of(context);
  final t = context.t;
  final actuel = s.me!['foyer']['nom'] as String;
  final nom = await demander(
    context,
    titre: t.foyNomTitre,
    label: t.foyerNomChamp,
    action: t.enregistrer,
    valeur: actuel,
    idChamp: 'champ-nom-foyer',
    idAction: 'nom-foyer-enregistrer',
    fond: Teinte.radis,
    email: Email.sapin,
    longueurMax: 200,
  );
  if (nom == null || nom == actuel || !context.mounted) return;
  await run(context, () async {
    await s.api.put('/foyer', {'nom': nom});
    await s.refresh();
  });
}
