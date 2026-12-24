import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/grand_champ.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Les articles ajoutés à la main : la semaine garde leur liste, chaque appel la remplace par la réponse du serveur.
void mergerAjout(AppState s, Json ajout) {
  final ajouts = List<Json>.from(s.listeCourses!['ajouts'] ?? const []).where((a) => a['id'] != ajout['id']).toList()..add(ajout);
  s.setWeek({...s.listeCourses!, 'ajouts': ajouts});
}

// Sur sa propre page, un grand champ ; le serveur range l'article dans son rayon quand il le connaît
Future<void> ajouterAjout(BuildContext context, AppState s) async {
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
  await run(context, () async => mergerAjout(s, await s.api.post('/semaines/${s.semaineCourses}/courses/ajouts', {'nom': nom}) as Json));
}

Future<void> cocherAjout(BuildContext context, AppState s, String id, bool coche) =>
    run(context, () async => mergerAjout(s, await s.api.patch('/semaines/${s.semaineCourses}/courses/ajouts/$id', {'coche': coche}) as Json));

Future<void> supprimerAjout(BuildContext context, AppState s, Json a) => run(context, () async {
  final messenger = ScaffoldMessenger.of(context);
  final t = context.t;
  await s.api.delete('/semaines/${s.semaineCourses}/courses/ajouts/${a['id']}');
  s.setWeek({...s.listeCourses!, 'ajouts': List<Json>.from(s.listeCourses!['ajouts'] ?? const []).where((x) => x['id'] != a['id']).toList()});
  void remettre() => run(context, () async => mergerAjout(s, await s.api.post('/semaines/${s.semaineCourses}/courses/ajouts', {'nom': a['nom']}) as Json));
  messenger.showSnackBar(snack(t.couSupprime(a['nom'] as String), annuler: remettre));
});
