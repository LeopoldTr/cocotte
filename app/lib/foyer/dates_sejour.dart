import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// Un repas daté à choisir : le jour en grand, souligné, puis midi ou soir.
class ChampRepas extends StatelessWidget {
  const ChampRepas({super.key, required this.id, required this.question, required this.valeur, required this.onChange, this.auPlusTot});

  // « debut » ou « fin »
  final String id;
  final String question;
  final RepasDate valeur;
  final DateTime? auPlusTot;
  final ValueChanged<RepasDate> onChange;

  Future<void> _jour(BuildContext context) async {
    final m = AppScope.of(context).maintenant;
    final aujourdhui = DateTime(m.year, m.month, m.day);
    // un séjour déjà commencé garde son premier jour
    final premier = [auPlusTot ?? aujourdhui, valeur.jour].reduce((a, b) => a.isBefore(b) ? a : b);
    final d = await showDatePicker(context: context, initialDate: valeur.jour, firstDate: premier, lastDate: DateTime(m.year + 2, m.month, m.day), helpText: question);
    if (d != null) onChange((jour: d, moment: valeur.moment));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    final date = DateFormat.MMMEd(langue).format(valeur.jour);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(question, style: theme.textTheme.titleLarge)),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 16,
            children: [
              Semantics(
                key: ValueKey('sejour-$id'),
                identifier: 'sejour-$id',
                button: true,
                label: t.sejDateLue(question, DateFormat.yMMMMEEEEd(langue).format(valeur.jour)),
                excludeSemantics: true,
                onTap: () => _jour(context),
                child: InkWell(
                  onTap: () => _jour(context),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: encre, width: 5))),
                    child: Text(date, textScaler: echelleTitre(context), style: theme.textTheme.headlineMedium),
                  ),
                ),
              ),
              ChoixMots<String>(
                [for (final m in const ['midi', 'soir']) (valeur: m, texte: momentTexte(m), id: 'sejour-$id-$m', lu: '$question, ${momentTexte(m)}')],
                choisis: {valeur.moment},
                onChoisir: (m) => onChange((jour: valeur.jour, moment: m)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
