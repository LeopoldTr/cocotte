import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/compteur.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'recette_editor_lignes.dart';

num? _nombre(String texte) => num.tryParse(texte.trim().replaceAll(',', '.'));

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
  late final List<EtapeEditee> etapes = donnees == null
      ? [EtapeEditee()]
      : [for (final e in List<Json>.from(donnees!['etapes'])) EtapeEditee(texte: e['texte'], min: '${e['min']}')];
  // une recette garde le fond qu'elle a partout ; une nouvelle n'a pas encore d'identité
  late final _fond = r == null ? Teinte.ciel : couleursDe(r!['id'] as String).fond;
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

  // ce que la page envoie, et ce qui dit si on y a touché
  Json get _saisie => {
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
      for (final l in lignes.where((l) => l.nom.isNotEmpty)) {'nom': l.nom, 'qte': _nombre(l.qte.text) ?? 0, 'unite': l.unite},
    ],
    'etapes': [
      for (final e in etapes.where((e) => e.texte.text.trim().isNotEmpty)) {'texte': e.texte.text.trim(), 'min': num.tryParse(e.min.text) ?? 0},
    ],
  };

  // ce qui manque avant d'enregistrer, dit comme on le lit à l'écran : le serveur, lui, nomme ses champs
  List<String> _manques(AppLocalizations t) {
    final ingredients = lignes.where((l) => l.nom.isNotEmpty).toList();
    final sansQuantite = [for (final l in ingredients) if ((_nombre(l.qte.text) ?? 0) <= 0) l.nom];
    return [
      if (nom.text.trim().isEmpty) t.recManqueNom,
      if (ingredients.isEmpty) t.recManqueIngredient,
      if (sansQuantite.isNotEmpty) t.recManqueQuantite(sansQuantite.join(', ')),
      if (etapes.every((e) => e.texte.text.trim().isEmpty) && '${donnees?['jour_j'] ?? ''}'.isEmpty) t.recManqueEtape,
      if ((cuisine ?? '').isEmpty) t.recManqueCuisine,
    ];
  }

  late final String _depart = jsonEncode(_saisie);

  // une recette écrite à la main ne part pas sur un simple retour
  Future<void> _quitter() async {
    final t = context.t;
    if (jsonEncode(_saisie) != _depart && !await confirmer(context, titre: t.recQuitterTitre, texte: t.recQuitterTexte, action: t.recQuitter, garder: t.recContinuerRecette)) return;
    if (mounted) Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    _depart;
  }

  Future<void> save() async {
    final s = AppScope.of(context);
    final t = context.t;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final body = _saisie;
    final manques = _manques(t);
    if (manques.isNotEmpty) return setState(() => erreurs = manques);
    setState(() {
      busy = true;
      erreurs = [];
    });
    try {
      final resultat = r == null ? null : await s.api.put('/recettes/${r!['id']}', body) as Json;
      if (r == null) await s.api.post('/recettes', body);
      await Future.wait([s.loadRecettes(), s.loadCatalogue()]);
      // une recette du catalogue modifiée devient une copie du foyer, d'un autre id, qui prend sa place dans les semaines à venir ;
      // au menu validé, elle peut maintenant tenir moins longtemps que ses repas : la semaine le dit tout de suite
      final auMenu = resultat != null && (resultat['id'] != r!['id'] || resultat['dans_semaine'] == true);
      if (auMenu) await Future.wait([s.charger(s.semaine), s.charger(s.prochaine)]);
      if (mounted) navigator.pop(resultat?['id'] as String?);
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
    } on Exception {
      // la page reste ouverte, avec tout ce qui est écrit
      if (mounted) setState(() => erreurs = [t.pasDeConnexion]);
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
    // la cuisine d'une recette du catalogue peut ne pas être dans celles du foyer : elle reste choisie
    final choixCuisines = {...cuisines, ?cuisine}.where((c) => c.isNotEmpty).toList();
    final texte = theme.textTheme.bodyLarge;
    Widget titre(String t) => Semantics(container: true, header: true, child: Text(t, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall));
    final pois = Teinte.pois.de(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (sorti, _) {
        if (!sorti) _quitter();
      },
      child: Scaffold(
      appBar: AppBar(
        backgroundColor: _fond.de(context),
        titleTextStyle: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurface),
        title: Text(r == null ? t.recNouvelleRecette : t.recModifierRecette),
      ),
      bottomNavigationBar: _Pied(erreurs, fond: pois, busy: busy, onSave: save),
      body: ColoredBox(
        color: pois,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            EnteteEditeur(
              nom: nom,
              description: description,
              fond: _fond,
              cocotte: r == null
                  ? Cocotte(email: Email.framboise, largeur: 190, angle: -30, contenu: IngredientsDessines(ingredientsPrincipaux(s, {'ingredients': [for (final l in lignes) {'nom': l.nom, 'qte': _nombre(l.qte.text) ?? 1, 'unite': l.unite}]})))
                  : CocotteRecette(r!['id'] as String, largeur: 190, angle: -30),
            ),
            if (dansSemaine || r?['catalogue'] == true)
              Bande(
                couleur: BandeEncre.couleurs(context).$1,
                child: Text(
                  [if (dansSemaine) t.recDansSemaineValidee, if (r?['catalogue'] == true) t.recDuCatalogue].join('\n'),
                  style: texte?.copyWith(color: BandeEncre.couleurs(context).$2),
                ),
              ),
            Bande(
              couleur: theme.colorScheme.surface,
              marge: const EdgeInsets.fromLTRB(20, 10, 6, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Compteur(
                    t.recPourNParts(portions),
                    id: 'editeur-parts',
                    moins: t.recMoinsPortions,
                    plus: t.recPlusPortions,
                    onMoins: portions > 1 ? () => setState(() => portions--) : null,
                    onPlus: portions < 12 ? () => setState(() => portions++) : null,
                  ),
                  Text(t.recQuantitesPour, style: theme.textTheme.bodyMedium),
                  for (final l in lignes) LigneEditeeRow(l, key: ObjectKey(l), onRemove: () => retirer(lignes, l, t.recIngredientRetire), onChanged: () => setState(() {})),
                  _Ajouter(t.recUnIngredient, lu: t.recAjouterIngredient, id: 'editeur-ingredient', onTap: () => setState(() => lignes.add(LigneEditee()))),
                ],
              ),
            ),
            Bande(
              couleur: pois,
              marge: const EdgeInsets.fromLTRB(20, 14, 6, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titre(t.recOnFaitComment),
                  for (final (i, e) in etapes.indexed) EtapeEditeeRow(i + 1, e, key: ObjectKey(e), onRemove: () => retirer(etapes, e, t.recEtapeRetiree)),
                  _Ajouter(t.recUneEtape, lu: t.recAjouterEtape, id: 'editeur-etape', onTap: () => setState(() => etapes.add(EtapeEditee()))),
                ],
              ),
            ),
            Bande(
              couleur: Teinte.menthe.de(context),
              marge: const EdgeInsets.fromLTRB(20, 14, 6, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titre(t.recCaSeGarde),
                  Compteur(
                    t.recSeGardeJours(frigo),
                    id: 'editeur-frigo',
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 19),
                    moins: t.recMoinsJours,
                    plus: t.recPlusJours,
                    onMoins: frigo > 0 ? () => setState(() => frigo--) : null,
                    onPlus: frigo < 4 ? () => setState(() => frigo++) : null,
                  ),
                  ChoixMots<String>(
                    [(valeur: 'congele', texte: t.recMotSeCongele, id: 'editeur-congele', lu: null), (valeur: 'froid', texte: t.recMotSeMangeFroid, id: 'editeur-froid', lu: null)],
                    choisis: {if (congelable) 'congele', if (froid) 'froid'},
                    plusieurs: true,
                    onChoisir: (v) => setState(() => v == 'congele' ? congelable = !congelable : froid = !froid),
                  ),
                  Text(t.recSeMangeFroidAide, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            if (choixCuisines.isNotEmpty)
              Bande(
                couleur: Teinte.lavande.de(context),
                marge: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titre(t.recQuelleCuisine),
                    ChoixMots<String>([for (final c in choixCuisines) (valeur: c, texte: nomCuisine(c), id: 'editeur-cuisine-${repere(c)}', lu: null)], choisis: {?cuisine}, onChoisir: (c) => setState(() => cuisine = c)),
                  ],
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

// « + Un ingrédient » : la ligne de plus, sous les autres
class _Ajouter extends StatelessWidget {
  const _Ajouter(this.texte, {required this.lu, required this.id, required this.onTap});

  final String texte, lu, id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: id,
    child: TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(48, 52), padding: const EdgeInsets.only(right: 12), textStyle: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 20), alignment: Alignment.centerLeft),
      icon: const Icon(LucideIcons.plus, size: 26),
      label: Text(texte, semanticsLabel: lu),
      onPressed: onTap,
    ),
  );
}

// Enregistrer reste sous le pouce ; ce que le serveur refuse se lit juste au-dessus, sur l'encre.
class _Pied extends StatelessWidget {
  const _Pied(this.erreurs, {required this.fond, required this.busy, required this.onSave});

  final List<String> erreurs;
  final Color fond;
  final bool busy;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final (encre, clair) = BandeEncre.couleurs(context);
    return Material(
      color: fond,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (erreurs.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ColoredBox(
                  color: encre,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Semantics(liveRegion: true, child: Text(erreurs.join('\n'), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: clair))),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
              child: Semantics(
                identifier: 'editeur-enregistrer',
                child: FilledButton(
                  onPressed: busy ? null : onSave,
                  child: busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)) : Text(context.t.recEnregistrerRecette, textAlign: TextAlign.center),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
