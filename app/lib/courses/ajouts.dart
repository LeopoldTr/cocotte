import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Les articles ajoutés à la main : la semaine garde leur liste, chaque appel la remplace par la réponse du serveur.
void mergerAjout(AppState s, Json ajout) {
  final ajouts = List<Json>.from(s.listeCourses!['ajouts'] ?? const []).where((a) => a['id'] != ajout['id']).toList()..add(ajout);
  s.setWeek({...s.listeCourses!, 'ajouts': ajouts});
}

Future<void> ajouterAjout(BuildContext context, AppState s, TextEditingController champ) async {
  final nom = champ.text.trim();
  if (nom.isEmpty) return;
  champ.clear();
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

class ChampAjout extends StatelessWidget {
  const ChampAjout({super.key, required this.controller, required this.onAjouter});

  final TextEditingController controller;
  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Semantics(
          identifier: 'courses-ajout',
          child: TextField(
            controller: controller,
            decoration: InputDecoration(labelText: context.t.couAjouterArticle, isDense: true),
            onSubmitted: (_) => onAjouter(),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Semantics(identifier: 'courses-ajouter', child: IconButton(tooltip: context.t.couAjouterArticleTip, icon: const Icon(LucideIcons.plus), onPressed: onAjouter)),
    ],
  );
}
