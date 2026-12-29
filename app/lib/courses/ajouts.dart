import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/grand_champ.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Un article ajouté à la main, coché ou retiré : montré tout de suite, gardé sans réseau et envoyé à son retour.
Future<void> _envoyer(BuildContext context, AppState s, Json op) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await s.envoyer({...op, 'semaine': s.semaineCourses});
  } on ApiError catch (e) {
    messenger.showSnackBar(snack(e.toString()));
  }
}

// Sur sa propre page, un grand champ ; le serveur range l'article dans son rayon quand il le connaît. montrer reçoit son id dès qu'il part.
Future<void> ajouterAjout(BuildContext context, AppState s, {required void Function(String id) montrer}) async {
  final t = context.t;
  final nom = await demander(
    context,
    titre: t.couAjouterArticle,
    label: t.couArticle,
    aide: t.couAjouterArticleAide,
    action: t.ajouter,
    idChamp: 'champ-article',
    idAction: 'courses-ajouter',
    fond: Teinte.pois,
    email: Email.cobalt,
  );
  if (nom == null || !context.mounted) return;
  final id = nouvelId();
  montrer(id);
  await _envoyer(context, s, {'type': 'ajout', 'id': id, 'nom': nom});
}

Future<void> cocherAjout(BuildContext context, AppState s, String id, bool coche) => _envoyer(context, s, {'type': 'cocher', 'id': id, 'coche': coche});

Future<void> supprimerAjout(BuildContext context, AppState s, Json a) async {
  final messenger = ScaffoldMessenger.of(context);
  final t = context.t;
  final envoi = _envoyer(context, s, {'type': 'retirer', 'id': a['id']});
  void remettre() => _envoyer(context, s, {'type': 'ajout', 'id': nouvelId(), 'nom': a['nom']});
  messenger.showSnackBar(snack(t.couSupprime(a['nom'] as String), annuler: remettre));
  await envoi;
}
