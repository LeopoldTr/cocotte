import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../recettes/allergies.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'membres.dart';

// Le dessin de chaque allergène réglementaire ; le lupin n'en a pas, son nom suffit.
const _dessins = {
  'gluten': 'sourdough-bread',
  'crustaces': 'prawn-raw',
  'oeufs': 'brown-egg',
  'poissons': 'mackerel',
  'arachides': 'raw-peanuts',
  'soja': 'tofu-firm',
  'lait': 'milk',
  'fruits_a_coque': 'hazelnuts',
  'celeri': 'celery',
  'moutarde': 'dijon-mustard',
  'sesame': 'sesame-seed',
  'sulfites': 'red-wine-vinegar',
  'mollusques': 'blue-mussels',
};

// À quoi une personne est allergique : chaque allergène dessiné et nommé, celui qu'on touche passe à l'encre et s'enregistre.
class PageAllergies extends StatelessWidget {
  const PageAllergies(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.membre(id);
    if (m == null) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final choisis = List<String>.from(profilDe(m)['allergenes']);
    return Scaffold(
      appBar: AppBar(),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Semantics(
            identifier: 'allergies-fini',
            child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(choisis.isEmpty ? t.foyCestNoteAucune : t.foyCestNote(nommer(s, choisis)), textScaler: echelleTitre(context), textAlign: TextAlign.center)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Semantics(container: true, header: true, namesRoute: true, child: Text(t.foyAllergieQuoi(m['nom']), textScaler: echelleTitre(context), style: theme.textTheme.displaySmall)),
                Text(t.champAllergiesAide, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
          GrilleAllergenes(m),
        ],
      ),
    );
  }
}

class GrilleAllergenes extends StatelessWidget {
  const GrilleAllergenes(this.m, {super.key});

  final Json m;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final choisis = List<String>.from(profilDe(m)['allergenes']);
    final modifiable = m['modifiable'] == true;
    void basculer(String cle) => run(
      context,
      () => s.modifierMembre(m['id'], {
        'profil': {
          'allergenes': choisis.contains(cle) ? [...choisis.where((a) => a != cle)] : [...choisis, cle],
        },
      }),
    );
    final parLigne = texteAgrandi(context) ? 2 : 3;
    final cles = s.referentiel.allergenes.entries.toList();
    return Column(
      children: [
        for (var i = 0; i < cles.length; i += parLigne)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final MapEntry(:key, :value) in cles.skip(i).take(parLigne))
                  Expanded(child: _Allergene(id: 'allergie-${repere(m['nom'])}-$key', nom: value, dessin: _dessins[key], choisi: choisis.contains(key), onTap: modifiable ? () => basculer(key) : null)),
                for (var vide = cles.length - i; vide < parLigne; vide++) const Spacer(),
              ],
            ),
          ),
      ],
    );
  }
}

class _Allergene extends StatelessWidget {
  const _Allergene({required this.id, required this.nom, required this.dessin, required this.choisi, required this.onTap});

  final String id, nom;
  final String? dessin;
  final bool choisi;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (fond, clair) = BandeEncre.couleurs(context);
    final rond = theme.textTheme.titleLarge?.copyWith(fontSize: dessin == null ? 21 : 19, height: 1);
    return Semantics(
      key: ValueKey(id),
      identifier: id,
      label: nom,
      button: true,
      checked: choisi,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: choisi ? fond : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 99),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 3,
                children: [
                  if (dessin != null) DessinIngredient(dessin!, taille: 64),
                  Text(nom, textAlign: TextAlign.center, textScaler: echelleTitre(context), style: choisi ? rond?.copyWith(color: clair) : (dessin == null ? rond : theme.textTheme.titleSmall?.copyWith(fontSize: 16, height: 1.1))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
