import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import 'doses.dart';

class LigneEditee {
  LigneEditee({this.nom = '', String qte = '', this.unite = 'g'}) : qte = TextEditingController(text: qte);

  String nom;
  final TextEditingController qte;
  String unite;
}

class LigneEditeeRow extends StatelessWidget {
  const LigneEditeeRow(this.l, {super.key, required this.onRemove, required this.onChanged});

  final LigneEditee l;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final catalogue = AppScope.of(context).catalogue;
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Autocomplete<Json>(
            initialValue: TextEditingValue(text: l.nom),
            displayStringForOption: (c) => c['nom'],
            optionsBuilder: (value) {
              final q = fold(value.text.trim());
              if (q.length < 2) return const [];
              return catalogue.where((c) => [c['nom'], ...List<String>.from(c['alias'])].any((n) => fold(n).contains(q))).take(8);
            },
            optionsViewBuilder: (context, onSelected, options) => Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4,
                borderRadius: Arrondi.moyen,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320, maxWidth: 320),
                  child: ListView(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    children: [
                      for (final c in options)
                        ListTile(
                          dense: true,
                          leading: FoodIcon(c['nom'], size: 28),
                          title: Text(c['nom']),
                          subtitle: Text(c['rayon']),
                          onTap: () => onSelected(c),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            onSelected: (c) {
              l.nom = c['nom'];
              l.unite = c['unite'];
              onChanged();
            },
            fieldViewBuilder: (context, controller, focus, submit) => TextField(
              controller: controller,
              focusNode: focus,
              decoration: InputDecoration(labelText: context.t.recIngredient, hintText: context.t.recIngredientAstuce),
              onChanged: (v) => l.nom = v,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 64,
          child: TextField(
            controller: l.qte,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: context.t.recQte),
          ),
        ),
        const SizedBox(width: 4),
        DropdownButton<String>(
          value: l.unite,
          items: [for (final u in unites) DropdownMenuItem(value: u, child: Text(switch (u) { 'piece' => context.t.recUnitePiece, 'cs' => context.t.recUniteCs, 'cc' => context.t.recUniteCc, _ => u }))],
          onChanged: (v) {
            l.unite = v ?? l.unite;
            onChanged();
          },
        ),
        IconButton(tooltip: context.t.recRetirerIngredient, icon: const Icon(LucideIcons.x), onPressed: onRemove),
      ],
    );
  }
}
