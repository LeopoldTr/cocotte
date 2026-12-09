import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// La dépense réelle d'une semaine, saisie au retour des courses : c'est elle qui dit si la semaine tient dans le budget.
Future<bool> saisirDepense(BuildContext context, {required String semaine, num? actuelle}) async {
  final s = AppScope.of(context);
  final t = context.t;
  final controleur = TextEditingController(text: actuelle == null ? '' : decimal(actuelle, 2));
  num? lu() => num.tryParse(controleur.text.trim().replaceAll(',', '.').replaceAll('€', '').trim());
  final montant = await showDialog<num>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.depenseTitre),
      content: TextField(
        controller: controleur,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => Navigator.pop(context, lu()),
        decoration: InputDecoration(labelText: t.couTotalCourses, suffixText: '€'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.annuler)),
        Semantics(
          identifier: 'depense-enregistrer',
          child: FilledButton(onPressed: () => Navigator.pop(context, lu()), child: Text(t.enregistrer)),
        ),
      ],
    ),
  );
  if (montant == null || montant <= 0) return false;
  try {
    await s.api.put('/semaines/$semaine/depense', {'montant': montant});
  } on ApiError catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(snack(e.erreurs.join('\n')));
    return false;
  }
  await s.charger(semaine);
  s.programmerRappels();
  return true;
}

// Sous la liste quand tout est acheté : demander la dépense, puis dire si la semaine tient dans le budget.
class CarteDepense extends StatelessWidget {
  const CarteDepense(this.week, {super.key});

  final Json week;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final budget = week['budget'] as num;
    final depense = week['depense_reelle'] as num?;
    final ecart = depense == null ? 0 : budget - depense;
    final texte = switch (depense) {
      null => t.couNoteDepense(euros(budget)),
      _ when ecart >= 0 => t.couDepenseSous(euros(depense), euros(ecart)),
      _ => t.couDepenseAuDessus(euros(depense), euros(-ecart)),
    };
    return Card(
      color: scheme.tertiaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          spacing: 12,
          children: [
            const PictoImage(Picto.budget, taille: 32),
            Expanded(child: Text(texte, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onTertiaryContainer))),
            Semantics(
              identifier: 'saisir-depense',
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: scheme.onTertiaryContainer),
                onPressed: () => saisirDepense(context, semaine: week['semaine'] as String, actuelle: depense),
                child: Text(depense == null ? t.couNoter : t.recModifier),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// En tête de Semaine une fois le soir des courses passé, si la dépense manque : sans elle, la semaine ne compte pas pour l'objectif du mois.
// Le repli quand les notifications sont coupées ; « Plus tard » la cache jusqu'au lendemain, sur ce téléphone.
class DepenseAttendue extends StatefulWidget {
  const DepenseAttendue({super.key});

  static const cle = 'depense-plus-tard';

  @override
  State<DepenseAttendue> createState() => _DepenseAttendueState();
}

class _DepenseAttendueState extends State<DepenseAttendue> {
  bool lu = false;
  String? repousse;

  static String _jour(DateTime d) => '${d.year}-${d.month}-${d.day}';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        lu = true;
        repousse = prefs.getString(AppScope.of(context).cle(DepenseAttendue.cle));
      });
    });
  }

  Future<void> _plusTard(String aujourdhui) async {
    final cle = AppScope.of(context).cle(DepenseAttendue.cle);
    setState(() => repousse = aujourdhui);
    await (await SharedPreferences.getInstance()).setString(cle, aujourdhui);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final aujourdhui = _jour(s.maintenant);
    if (!lu || !s.depenseAttendue || repousse == aujourdhui) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final couleur = scheme.onTertiaryContainer;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: scheme.tertiaryContainer,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 12,
                children: [
                  const PictoImage(Picto.budget, taille: 40),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.depenseTitre, style: theme.textTheme.titleSmall?.copyWith(color: couleur)),
                        Text(t.couDepenseAttendue, style: theme.textTheme.bodyMedium?.copyWith(color: couleur)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  Semantics(
                    identifier: 'depense-plus-tard',
                    child: TextButton(style: TextButton.styleFrom(foregroundColor: couleur), onPressed: () => _plusTard(aujourdhui), child: Text(t.plusTard)),
                  ),
                  Semantics(
                    identifier: 'depense-saisir',
                    child: FilledButton.tonal(onPressed: () => saisirDepense(context, semaine: s.semaine), child: Text(t.couSaisir)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
