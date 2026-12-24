
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'semaine_page.dart';

// Une semaine passée se relit comme la liste de ses plats et de mon avis : noté, il s'affiche ; sinon un mot suffit, ça nourrit les idées suivantes.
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
    final teintes = teintesVoisines([for (final r in recettes) r['id'] as String]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Semantics(header: true, child: Text(t.semNosPlats, textScaler: echelleTitre(context), style: theme.textTheme.displaySmall)),
        ),
        for (final (i, r) in recettes.indexed) BandeAvis(r, teintes[i], avis: avis(r), onNoter: (note) => noter(r, note), ferme: true),
      ],
    );
  }
}

// Un plat déjà mangé et mon avis : deux mots à choisir ; le nom ouvre la recette.
class BandeAvis extends StatelessWidget {
  const BandeAvis(this.r, this.teinte, {super.key, required this.avis, required this.onNoter, this.ferme = false});

  final Json r;
  final Teinte teinte;
  final String? avis;
  final ValueChanged<String> onNoter;
  // une semaine passée : le couvercle est posé
  final bool ferme;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final nom = r['nom'] as String;
    return Material(
      color: teinte.de(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 20, 4),
        child: Row(
          spacing: 12,
          children: [
            CocotteRecette(r['id'] as String, largeur: 104, fermee: ferme),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => ouvrirRecette(context, r['id'] as String),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(alignment: Alignment.centerLeft, widthFactor: 1, heightFactor: 1, child: Text(nom, style: Theme.of(context).textTheme.titleMedium)),
                      ),
                    ),
                  ),
                  ChoixMots(
                    [
                      (valeur: 'top', texte: t.semAime, id: 'aime-${r['id']}', lu: t.semAimeNom(nom)),
                      (valeur: 'bof', texte: t.semPasAime, id: 'pas-aime-${r['id']}', lu: t.semPasAimeNom(nom)),
                    ],
                    choisis: {avis},
                    onChoisir: (note) => onNoter(note!),
                  ),
                ],
              ),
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
    final teintes = teintesVoisines([for (final r in plats) r['id'] as String]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 10, 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(header: true, child: Text(t.semEtLaSemaineDerniere, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge)),
              Semantics(identifier: 'noter-plus-tard', child: TextButton(onPressed: _plusTard, child: Text(t.plusTard))),
            ],
          ),
        ),
        for (final (i, r) in plats.indexed) BandeAvis(r, teintes[i], avis: null, onNoter: (note) => noter(r, note)),
      ],
    );
  }
}
