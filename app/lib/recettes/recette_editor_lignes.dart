import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'doses.dart';

class LigneEditee {
  LigneEditee({this.nom = '', String qte = '', this.unite = 'g'}) : qte = TextEditingController(text: qte);

  String nom;
  final TextEditingController qte;
  String unite;
}

class EtapeEditee {
  EtapeEditee({String texte = '', String min = '10'}) : texte = TextEditingController(text: texte), min = TextEditingController(text: min);

  final TextEditingController texte;
  final TextEditingController min;
}

// Un texte à écrire posé sur un trait d'encre ; le nom du champ se lit dans l'indice, et par TalkBack.
class _ChampTrait extends StatelessWidget {
  const _ChampTrait(this.controller, {required this.label, this.indice, this.focus, this.style, this.trait = 3, this.lignes, this.clavier, this.centre = false, this.onChanged, this.id});

  final TextEditingController controller;
  final String label;
  final String? indice, id;
  final FocusNode? focus;
  final TextStyle? style;
  final double trait;
  final int? lignes;
  final TextInputType? clavier;
  final bool centre;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final encre = Theme.of(context).colorScheme.onSurface;
    final s = style?.copyWith(color: encre);
    final bord = UnderlineInputBorder(borderSide: BorderSide(color: encre, width: trait));
    return Semantics(
      identifier: id,
      label: label,
      child: TextField(
        controller: controller,
        focusNode: focus,
        style: s,
        cursorColor: encre,
        maxLines: lignes,
        keyboardType: clavier,
        textAlign: centre ? TextAlign.center : TextAlign.start,
        textCapitalization: clavier == null ? TextCapitalization.sentences : TextCapitalization.none,
        decoration: InputDecoration(
          filled: false,
          isDense: true,
          constraints: const BoxConstraints(minHeight: 48),
          contentPadding: const EdgeInsets.only(top: 12, bottom: 6),
          hintText: indice,
          hintMaxLines: 3,
          hintStyle: s?.copyWith(fontWeight: FontWeight.w500, color: encre.withValues(alpha: .7)),
          enabledBorder: bord,
          focusedBorder: bord,
        ),
        onChanged: onChanged,
      ),
    );
  }
}

// Le nom en grand sur le fond de la recette, sa cocotte coupée par le bord, la description dessous.
class EnteteEditeur extends StatelessWidget {
  const EnteteEditeur({super.key, required this.nom, required this.description, required this.fond, required this.cocotte});

  final TextEditingController nom, description;
  final Teinte fond;
  final Widget cocotte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    return ColoredBox(
      color: fond.de(context),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(top: -10, right: -44, child: cocotte),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 142),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 130),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      heightFactor: 1,
                      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: _ChampTrait(nom, id: 'editeur-nom', label: t.recNomRecette, indice: t.recNomRecette, style: theme.textTheme.headlineMedium, trait: 5)),
                    ),
                  ),
                ),
                _ChampTrait(description, label: t.recDescriptionFacultative, indice: t.recDescriptionAstuce, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600), trait: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Un ingrédient : son dessin, sa dose en grand, son nom cherché dans le catalogue, une croix.
class LigneEditeeRow extends StatelessWidget {
  const LigneEditeeRow(this.l, {super.key, required this.onRemove, required this.onChanged});

  final LigneEditee l;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  String _unite(BuildContext context, String u) => switch (u) {
    'piece' => context.t.recUnitePiece,
    'cs' => context.t.recUniteCs,
    'cc' => context.t.recUniteCc,
    _ => u,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final gros = theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.onSurface);
    final dose = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 58, child: _ChampTrait(l.qte, label: t.recQte, indice: '0', style: gros, clavier: const TextInputType.numberWithOptions(decimal: true), lignes: 1, centre: true, onChanged: (_) => onChanged())),
          DropdownButton<String>(
            value: l.unite,
            itemHeight: 48,
            underline: const SizedBox(),
            iconSize: 0,
            icon: const SizedBox(width: 6),
            padding: const EdgeInsets.only(left: 6),
            style: gros?.copyWith(fontSize: 18),
            borderRadius: Arrondi.moyen,
            items: [for (final u in unites) DropdownMenuItem(value: u, child: Text(_unite(context, u)))],
            onChanged: (v) {
              l.unite = v ?? l.unite;
              onChanged();
            },
          ),
        ],
      ),
    );
    final nom = _ChampIngredient(l, onChanged: onChanged);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          FoodIcon(l.nom, size: 44),
          const SizedBox(width: 10),
          if (texteAgrandi(context))
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [dose, nom]))
          else ...[
            dose,
            const SizedBox(width: 2),
            Expanded(child: nom),
          ],
          IconButton(tooltip: t.recRetirerIngredient, color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.x), onPressed: onRemove),
        ],
      ),
    );
  }
}

class _ChampIngredient extends StatelessWidget {
  const _ChampIngredient(this.l, {required this.onChanged});

  final LigneEditee l;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final catalogue = AppScope.of(context).catalogue;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 17);
    return Autocomplete<Json>(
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
          color: Theme.of(context).colorScheme.surface,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320, maxWidth: 260),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final c in options)
                  InkWell(
                    onTap: () => onSelected(c),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        spacing: 12,
                        children: [
                          FoodIcon(c['nom'], size: 40),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [Text(c['nom'], style: Theme.of(context).textTheme.titleMedium), Text(AppScope.of(context).referentiel.rayon(c['rayon'] as String), style: Theme.of(context).textTheme.bodyMedium)],
                            ),
                          ),
                        ],
                      ),
                    ),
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
      fieldViewBuilder: (context, controller, focus, submit) => _ChampTrait(controller, focus: focus, label: context.t.recIngredient, indice: context.t.recIngredient, style: style, trait: 1.5, clavier: TextInputType.text, onChanged: (v) => l.nom = v),
    );
  }
}

// Une étape : son grand chiffre, ce qu'on fait, ses minutes, une croix.
class EtapeEditeeRow extends StatelessWidget {
  const EtapeEditeeRow(this.numero, this.e, {super.key, required this.onRemove});

  final int numero;
  final EtapeEditee e;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final gros = theme.textTheme.titleLarge;
    final minutes = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          SizedBox(width: 48, child: _ChampTrait(e.min, label: t.recDuree, style: gros, clavier: TextInputType.number, lignes: 1, centre: true)),
          Text(t.uniteMin, style: gros?.copyWith(fontSize: 17)),
        ],
      ),
    );
    final texte = _ChampTrait(e.texte, label: t.recEtapeN(numero), indice: t.recEtapeAstuce, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17), trait: 1.5);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 36, child: Text('$numero', textScaler: echelleTitre(context), style: theme.textTheme.displaySmall)),
          if (texteAgrandi(context))
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [texte, minutes]))
          else ...[
            Expanded(child: texte),
            const SizedBox(width: 8),
            minutes,
          ],
          IconButton(tooltip: t.recRetirerEtape, color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.x), onPressed: onRemove),
        ],
      ),
    );
  }
}
