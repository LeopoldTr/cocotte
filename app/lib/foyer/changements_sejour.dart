import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../core/weeks.dart';
import 'sejours.dart';

// Ce qu'a donné un séjour prévu, changé ou annulé : qui est attendu à deux endroits, et les semaines validées que cela dérange.
typedef BilanSejour = ({String titre, List<Json> chevauche, List<Json> changements});

// ce que disent les semaines validées de la maison affichée, après un séjour prévu depuis elle
List<Json> changementsDici(AppState s) => [
  for (final w in [s.week, s.suivante])
    if (w != null)
      if ([for (final c in List<Json>.from(w['changements'] as List? ?? const [])) ...List<String>.from(c['textes'] as List)] case final textes when textes.isNotEmpty)
        {'foyer': {'id': s.me!['foyer']['id'], 'nom': s.me!['foyer']['nom']}, 'semaine': w['semaine'], 'textes': textes},
];

class ChangementsSejour extends StatelessWidget {
  const ChangementsSejour(this.bilan, {super.key});

  final BilanSejour bilan;

  Future<void> _voir(BuildContext context, Json c) async {
    final s = AppScope.of(context);
    final espace = s.selecteur?.espaces.where((e) => e.foyer == c['foyer']['id']).firstOrNull;
    Navigator.popUntil(context, (r) => r.isFirst);
    if (espace == null || espace.id == s.espace) return s.voir(c['semaine'] as String);
    await s.selecteur!.basculer(espace.id);
  }

  static const _fonds = [Teinte.radis, Teinte.ciel, Teinte.menthe, Teinte.lavande];
  static const _emaux = [Email.framboise, Email.cobalt, Email.prune, Email.sapin];

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Semantics(header: true, child: Text(bilan.titre, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium)),
                if (bilan.changements.isNotEmpty) Text(t.sejChangeAide(bilan.changements.length), style: theme.textTheme.bodyLarge),
                for (final c in bilan.chevauche) Text(t.sejChevauche('${c['qui']}', c['nom'] as String? ?? t.sejAutreSejour), style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          for (final (i, c) in bilan.changements.indexed)
            BandeCocotte(
              fond: _fonds[i % _fonds.length].de(context),
              titre: '${c['foyer']['nom']}',
              textes: [semaineDu(c['semaine'] as String, c['foyer']['id'] == s.me?['foyer']?['id'] ? s.debutDe(c['semaine'] as String) : null), ...List<String>.from(c['textes'] as List)],
              cocotte: Cocotte(email: _emaux[i % _emaux.length], largeur: 160),
              lien: LienSouligne(t.sejVoirSemaine, id: 'voir-semaine-changee', onTap: () => _voir(context, c)),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Semantics(identifier: 'sejour-compris', child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(t.sejOk))),
      ),
    );
  }
}
