import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// La dépense réelle d'une semaine, saisie au retour des courses : c'est elle qui dit si la semaine tient dans le budget.
// Sans réseau, elle est gardée et part à son retour ; rend vrai quand le serveur l'a reçue.
Future<bool> saisirDepense(BuildContext context, {required String semaine, num? actuelle}) async {
  final s = AppScope.of(context);
  final t = context.t;
  num? lu(String v) => num.tryParse(v.replaceAll(',', '.').replaceAll('€', '').trim());
  final saisie = await demander(
    context,
    titre: t.depenseTitre,
    label: t.couDepenseTotal,
    aide: s.budget == null ? null : (s.sejour?.repasDuBudget == null ? t.couDepenseAide : t.couDepenseAideSejour)(euros(s.budget!)),
    action: t.enregistrer,
    valeur: actuelle == null ? '' : decimal(actuelle, 2),
    suffixe: '€',
    clavier: const TextInputType.numberWithOptions(decimal: true),
    idChamp: 'champ-depense',
    idAction: 'depense-enregistrer',
    fond: Teinte.menthe,
    email: Email.prune,
    verifier: (v) => (lu(v) ?? 0) > 0 ? null : t.couDepenseInvalide,
  );
  if (saisie == null) return false;
  final montant = lu(saisie)!;
  final bool partie;
  try {
    partie = await s.envoyer({'type': 'depense', 'semaine': semaine, 'montant': montant});
  } on ApiError catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(snack(e.erreurs.join('\n')));
    return false;
  }
  s.programmerRappels();
  if (!partie && context.mounted) ScaffoldMessenger.of(context).showSnackBar(snack(t.couDepenseGardee(euros(montant))));
  return partie;
}

// Sous la liste quand tout est acheté : demander la dépense, puis dire si la semaine tient dans le budget.
class CarteDepense extends StatelessWidget {
  const CarteDepense(this.week, {super.key});

  final Json week;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final budget = week['budget'] as num;
    final depense = week['depense_reelle'] as num?;
    final ecart = depense == null ? 0 : budget - depense;
    final texte = switch (depense) {
      null => t.couNoteDepense(euros(budget)),
      _ when ecart >= 0 => t.couDepenseSous(euros(depense), euros(ecart)),
      _ => t.couDepenseAuDessus(euros(depense), euros(-ecart)),
    };
    return Bande(
      couleur: Teinte.menthe.de(context),
      marge: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(depense == null ? t.depenseTitre : euros(depense), textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(texte, style: theme.textTheme.bodyLarge),
          LienSouligne(depense == null ? t.couNoter : t.recModifier, id: 'saisir-depense', onTap: () => saisirDepense(context, semaine: week['semaine'] as String, actuelle: depense)),
        ],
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
    final couleur = scheme.onSurface;
    return Bande(
      couleur: scheme.surfaceContainerLow,
      marge: const EdgeInsets.fromLTRB(20, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.depenseTitre, style: theme.textTheme.titleLarge?.copyWith(color: couleur)),
          const SizedBox(height: 4),
          Text(t.couDepenseAttendue, style: theme.textTheme.bodyMedium?.copyWith(color: couleur)),
          const SizedBox(height: 4),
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
                child: FilledButton(onPressed: () => saisirDepense(context, semaine: s.semaine), child: Text(t.couSaisir)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
