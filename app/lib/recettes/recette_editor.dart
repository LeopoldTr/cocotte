
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/weeks.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'recette_editor_lignes.dart';

class _Etape {
  _Etape({String texte = '', String min = '10'}) : texte = TextEditingController(text: texte), min = TextEditingController(text: min);

  final TextEditingController texte;
  final TextEditingController min;
}

class RecetteEditor extends StatefulWidget {
  const RecetteEditor({super.key, this.existing, this.prefill});

  final Json? existing;
  // une recette importée, à relire avant d'enregistrer : préremplit comme existing mais s'enregistre en neuve (POST)
  final Json? prefill;

  @override
  State<RecetteEditor> createState() => _RecetteEditorState();
}

class _RecetteEditorState extends State<RecetteEditor> {
  late final Json? r = widget.existing;
  late final Json? donnees = r ?? widget.prefill;
  late final nom = TextEditingController(text: donnees?['nom'] ?? '');
  late final description = TextEditingController(text: donnees?['description'] ?? '');
  late String? cuisine = donnees?['cuisine'];
  late int portions = donnees?['portions'] ?? 4;
  late int frigo = donnees?['frigo_jours'] ?? 3;
  late bool congelable = donnees?['congelable'] ?? true;
  late bool froid = donnees?['froid'] ?? false;
  late final List<LigneEditee> lignes = donnees == null
      ? [LigneEditee()]
      : [for (final l in List<Json>.from(donnees!['ingredients'])) LigneEditee(nom: l['nom'], qte: '${l['qte']}', unite: l['unite'])];
  late final List<_Etape> etapes = donnees == null
      ? [_Etape()]
      : [for (final e in List<Json>.from(donnees!['etapes'])) _Etape(texte: e['texte'], min: '${e['min']}')];
  List<String> erreurs = [];
  bool busy = false;

  // Retrait sans confirmation, annulable depuis le SnackBar.
  void retirer<T>(List<T> liste, T item, String message) {
    final i = liste.indexOf(item);
    setState(() => liste.removeAt(i));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        snack(
          message,
          annuler: () => setState(() => liste.insert(i.clamp(0, liste.length), item)),
        ),
      );
  }

  Future<void> save() async {
    final s = AppScope.of(context);
    final t = context.t;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final body = {
      'nom': nom.text,
      'description': description.text.trim(),
      'cuisine': cuisine ?? '',
      'portions': portions,
      'frigo_jours': frigo,
      'congelable': congelable,
      'froid': froid,
      'jour_j': donnees?['jour_j'] ?? '',
      'rangement': donnees?['rangement'] ?? '',
      'ingredients': [
        for (final l in lignes.where((l) => l.nom.isNotEmpty)) {'nom': l.nom, 'qte': num.tryParse(l.qte.text.replaceAll(',', '.')) ?? 0, 'unite': l.unite},
      ],
      'etapes': [
        for (final e in etapes.where((e) => e.texte.text.trim().isNotEmpty)) {'texte': e.texte.text.trim(), 'min': num.tryParse(e.min.text) ?? 0},
      ],
    };
    setState(() {
      busy = true;
      erreurs = [];
    });
    try {
      final resultat = r == null ? null : await s.api.put('/recettes/${r!['id']}', body) as Json;
      if (r == null) await s.api.post('/recettes', body);
      await Future.wait([s.loadRecettes(), s.loadCatalogue()]);
      // une recette du catalogue modifiée devient une copie du foyer, d'un autre id, qui prend sa place dans les semaines à venir
      final copie = resultat != null && resultat['id'] != r!['id'];
      if (copie) await Future.wait([s.charger(s.semaine), s.charger(s.prochaine)]);
      navigator.pop(resultat?['id'] as String?);
      // la recette éditée fait partie du menu validé : la liste et le déroulé ne la reflètent pas tant qu'on ne recalcule pas
      if (resultat?['dans_semaine'] == true) {
        messenger.showSnackBar(
          snack(
            t.recDansSemaineValidee,
            action: SnackBarAction(
              label: t.recRecalculer,
              // l'éditeur est déjà fermé : le Navigator porte l'action, et ses erreurs (409 d'un plan bloqué) s'affichent comme sur la bannière de la semaine
              onPressed: () => run(navigator.context, () async {
                final inchange = await s.valider(s.semaine);
                messenger.showSnackBar(snack(inchange ? t.semRienChange : t.semDerouleRecalcule));
              }),
            ),
          ),
        );
      }
    } on ApiError catch (e) {
      setState(() => erreurs = e.erreurs);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final cuisines = List<String>.from(s.reglages['cuisines'] ?? const []);
    final theme = Theme.of(context);
    final dansSemaine = r != null && List<Json>.from(s.week?['menu']?['plats'] ?? const []).any((p) => p['id'] == r!['id']);
    return Scaffold(
      appBar: AppBar(title: Text(r == null ? t.recNouvelleRecette : t.recModifierRecette)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (dansSemaine)
            Card(
              color: theme.colorScheme.tertiaryContainer,
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(LucideIcons.info, color: theme.colorScheme.onTertiaryContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t.recDansSemaineValidee,
                        style: TextStyle(color: theme.colorScheme.onTertiaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (r?['catalogue'] == true)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                t.recDuCatalogue,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          TextField(
            controller: nom,
            decoration: InputDecoration(labelText: t.recNomRecette),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: description,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: t.recDescriptionFacultative, hintText: t.recDescriptionAstuce),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: cuisines.contains(cuisine) ? cuisine : null,
            decoration: InputDecoration(labelText: t.recCuisine),
            items: [for (final c in cuisines) DropdownMenuItem(value: c, child: Text(c))],
            onChanged: (v) => setState(() => cuisine = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: portions,
                  decoration: InputDecoration(labelText: t.recPortionsLabel),
                  items: [for (var i = 1; i <= 12; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                  onChanged: (v) => setState(() => portions = v ?? portions),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: frigo,
                  decoration: InputDecoration(labelText: t.recJoursFrigo),
                  items: [for (var i = 0; i <= 4; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                  onChanged: (v) => setState(() => frigo = v ?? frigo),
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.recSeCongeleSwitch),
            value: congelable,
            onChanged: (v) => setState(() => congelable = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.recSeMangeFroid),
            subtitle: Text(t.recSeMangeFroidAide),
            value: froid,
            onChanged: (v) => setState(() => froid = v),
          ),
          const SizedBox(height: 16),
          Text(t.recOngletIngredients, style: theme.textTheme.titleMedium),
          Text(
            t.recQuantitesPour(portionsDe(portions)),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          for (final l in lignes)
            LigneEditeeRow(
              l,
              key: ObjectKey(l),
              onRemove: () => retirer(lignes, l, t.recIngredientRetire),
              onChanged: () => setState(() {}),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LucideIcons.plus),
              label: Text(t.recAjouterIngredient),
              onPressed: () => setState(() => lignes.add(LigneEditee())),
            ),
          ),
          const SizedBox(height: 16),
          Text(t.recOngletEtapes, style: theme.textTheme.titleMedium),
          for (final (i, e) in etapes.indexed)
            Row(
              key: ObjectKey(e),
              children: [
                Expanded(
                  child: TextField(
                    controller: e.texte,
                    maxLines: null,
                    decoration: InputDecoration(labelText: t.recEtapeN(i + 1), hintText: t.recEtapeAstuce),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 64,
                  child: TextField(
                    controller: e.min,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: t.recDuree, suffixText: t.uniteMin),
                  ),
                ),
                IconButton(tooltip: t.recRetirerEtape, icon: const Icon(LucideIcons.x), onPressed: () => retirer(etapes, e, t.recEtapeRetiree)),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LucideIcons.plus),
              label: Text(t.recAjouterEtape),
              onPressed: () => setState(() => etapes.add(_Etape())),
            ),
          ),
          const SizedBox(height: 16),
          if (erreurs.isNotEmpty)
            Semantics(
              liveRegion: true,
              child: Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(LucideIcons.circleAlert, color: theme.colorScheme.onErrorContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(erreurs.join('\n'), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onErrorContainer)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : save,
            icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.check),
            label: Text(t.enregistrer),
          ),
        ],
      ),
    );
  }
}
