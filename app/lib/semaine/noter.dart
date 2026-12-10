
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'semaine_page.dart';

// Une semaine passée se relit comme la liste de ses plats et de mon avis : noté, il s'affiche ; sinon un pouce suffit, ça nourrit les idées suivantes.
class PlatsDeLaSemaine extends StatelessWidget {
  const PlatsDeLaSemaine(this.semaine, this.plats, {super.key});

  final String semaine;
  final List<Json> plats;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final moi = s.me?['membre']?['nom'];
    final recettes = [for (final p in plats) ?s.recette(p['id'])];
    String? avis(Json r) => (r['notes'] as List).where((n) => n['membre'] == moi && n['semaine'] == semaine).firstOrNull?['note'];
    Future<void> noter(Json r, String note) => run(context, () async {
      await s.api.put('/recettes/${r['id']}/note', {'semaine': semaine, 'note': note});
      await s.loadRecettes();
    });
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(t.semNosPlats, style: theme.textTheme.titleMedium)),
            for (final r in recettes)
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: () => ouvrirRecette(context, r['id']),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            children: [
                              Padding(padding: const EdgeInsets.only(right: 12), child: IllustrationRecette(r['id'] as String, largeur: 40)),
                              Expanded(child: Text(r['nom'])),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t.semPasAime(r['nom']),
                    isSelected: avis(r) == 'bof',
                    icon: const Icon(LucideIcons.thumbsDown),
                    onPressed: () => noter(r, 'bof'),
                  ),
                  IconButton(
                    tooltip: t.semAime(r['nom']),
                    isSelected: avis(r) == 'top',
                    icon: const Icon(LucideIcons.thumbsUp),
                    onPressed: () => noter(r, 'top'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class Noter extends StatefulWidget {
  const Noter({super.key});

  @override
  State<Noter> createState() => _NoterState();
}

class _NoterState extends State<Noter> {
  // « Plus tard » tient jusqu'à la semaine suivante
  bool plusTard = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => plusTard = prefs.getBool(AppScope.of(context).cle('noter-plus-tard-${AppScope.of(context).semaine}')) ?? false);
    });
  }

  Future<void> _plusTard() async {
    final s = AppScope.of(context);
    final cle = s.cle('noter-plus-tard-${s.semaine}');
    setState(() => plusTard = true);
    await (await SharedPreferences.getInstance()).setBool(cle, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final passee = shiftWeek(s.semaine, -1);
    final moi = s.me?['membre']?['nom'];
    final plats = [
      for (final p in List<Json>.from(s.semainePassee?['menu']?['plats'] ?? const []))
        if (s.recette(p['id']) case final r? when !(r['notes'] as List).any((n) => n['membre'] == moi && n['semaine'] == passee)) r,
    ];
    if (plusTard || plats.isEmpty) return const SizedBox();
    Future<void> noter(Json r, String note) => run(context, () async {
      await s.api.put('/recettes/${r['id']}/note', {'semaine': passee, 'note': note});
      await s.loadRecettes();
    });
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(t.semEtLaSemaineDerniere, style: theme.textTheme.titleMedium)),
              for (final r in plats)
                Row(
                  children: [
                    Expanded(child: Text(r['nom'])),
                    IconButton(tooltip: t.semPasAime(r['nom']), icon: const Icon(LucideIcons.thumbsDown), onPressed: () => noter(r, 'bof')),
                    IconButton(tooltip: t.semAime(r['nom']), icon: const Icon(LucideIcons.thumbsUp), onPressed: () => noter(r, 'top')),
                  ],
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: _plusTard, child: Text(t.plusTard)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
