import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/grand_champ.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'allergies_page.dart';
import 'gouts.dart';
import 'habitudes.dart';
import 'membres.dart';
import 'profil_champs.dart';
import 'sous_page.dart';
import 'table.dart';

// Une personne du foyer : son assiette, ce qu'elle ne mange pas, ses goûts, ses repas. Tout s'enregistre au fil de l'eau : pas de bouton, rien de perdu au retour Android.
class ProfilPage extends StatefulWidget {
  const ProfilPage(this.id, {super.key});

  final String id;

  @override
  State<ProfilPage> createState() => _ProfilPageState();
}

class _ProfilPageState extends State<ProfilPage> {
  late final AppState s = context.findAncestorWidgetOfExactType<AppScope>()!.notifier!;
  late final notes = TextEditingController(text: preferencesDe(s.membre(widget.id) ?? const {})['notes']);
  // le texte part après une courte pause ; ce qui attend encore part en quittant la page
  Timer? _pause;
  Json _texte = {};

  void _changer(Json c) => run(context, () => s.modifierMembre(widget.id, c));

  void _taper(String texte) {
    _texte = {
      'preferences': {'notes': texte},
    };
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 800), () {
      final changements = _texte;
      _texte = {};
      _changer(changements);
    });
  }

  @override
  void dispose() {
    _pause?.cancel();
    // l'arbre est verrouillé pendant dispose : l'envoi part juste après
    final (id, texte) = (widget.id, _texte);
    if (texte.isNotEmpty) Future.microtask(() => s.modifierMembre(id, texte)).ignore();
    notes.dispose();
    super.dispose();
  }

  Future<void> _renommer(Json m, bool moi) async {
    final t = context.t;
    final nom = await demander(
      context,
      titre: moi ? t.onbTonPrenom : t.foyPrenomTitre,
      label: t.prenom,
      action: t.enregistrer,
      valeur: m['nom'],
      idChamp: 'champ-prenom',
      idAction: 'prenom-enregistrer',
      fond: Teinte.lavande,
      majuscules: TextCapitalization.words,
      verifier: (v) => v.isEmpty ? (moi ? t.onbIndiqueTonPrenom : t.personneIndiquePrenom) : null,
    );
    if (nom != null && nom != m['nom'] && mounted) _changer({'nom': nom});
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).membre(widget.id);
    if (m == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Padding(padding: const EdgeInsets.all(16), child: EmptyCard(context.t.personneAbsente)),
      );
    }
    final t = context.t;
    final theme = Theme.of(context);
    final modifiable = m['modifiable'] == true;
    final moi = m['id'] == s.me?['membre']?['id'];
    final nom = m['nom'] as String;
    final prefs = preferencesDe(m);
    // les listes vides se taisent : « Ajouter un goût » suffit
    final gouts = [
      for (final (cle, titre) in [('exclus', t.foyJamais), ('a_eviter', t.foyPlutotPas), ('aime', t.foyAdore(nom))])
        if (List<String>.from(prefs[cle]) case final l when l.isNotEmpty) ...[
          TitreRond(titre),
          ListeGouts(
            l,
            correspondances: cle != 'aime',
            onRetirer: modifiable
                ? (v) => _changer({
                    'preferences': {cle: [...l.where((x) => x != v)]},
                  })
                : null,
          ),
        ],
    ];
    return Scaffold(
      body: ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          _Entete(m, onRenommer: modifiable ? () => _renommer(m, moi) : null),
          _BandeAllergies(m, modifiable: modifiable),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!modifiable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      children: [
                        const PictoImage(Picto.cadenas, taille: 40),
                        const SizedBox(width: 12),
                        Expanded(child: Text(t.personneModifieDepuisTel(nom), style: theme.textTheme.titleMedium)),
                      ],
                    ),
                  ),
                ChoixRegime(m),
                TitreRond(t.foySaPart),
                ChoixPart(
                  profilDe(m)['part'] as num,
                  onChoisir: modifiable
                      ? (v) => _changer({
                          'profil': {'part': v},
                        })
                      : null,
                ),
                ...gouts,
                if (modifiable) Align(alignment: Alignment.centerLeft, child: BoutonPlus(t.foyAjouterGout, id: 'ajouter-gout', onTap: () => ajouterGout(context, m))),
                if (modifiable) ...[
                  TitreRond(t.foyAutreChose),
                  GrandChamp(controller: notes, label: t.personneNotes, id: 'profil-notes', indice: t.personneNotesHint, lignes: 6, autofocus: false, onChanged: _taper),
                ] else if ('${prefs['notes']}'.isNotEmpty) ...[
                  TitreRond(t.personneNotes),
                  Text(prefs['notes'], style: theme.textTheme.bodyLarge),
                ],
              ],
            ),
          ),
          _BandeRepas(m),
          if (!moi && m['retirable'] == true)
            Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 12), child: Align(alignment: Alignment.centerLeft, child: LienRetirer(m, apres: () => Navigator.of(context).pop()))),
        ],
      ),
    );
  }
}

// Son nom en grand, son assiette qui sort de l'écran.
class _Entete extends StatelessWidget {
  const _Entete(this.m, {required this.onRenommer});

  final Json m;
  final VoidCallback? onRenommer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final haut = MediaQuery.paddingOf(context).top;
    final nom = m['nom'] as String;
    return ColoredBox(
      color: Teinte.lavande.de(context),
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(right: -34, top: haut - 26, child: AssietteMembre(m, largeur: 228)),
            Padding(
              padding: EdgeInsets.only(top: haut),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: BackButton(color: theme.colorScheme.onSurface)),
                    Padding(
                      padding: const EdgeInsets.only(left: 20),
                      child: SizedBox(
                        width: 148,
                        child: Semantics(
                          header: true,
                          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(nom, textScaler: echelleTitre(context), style: theme.textTheme.displayLarge?.copyWith(fontSize: 52))),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 20, top: 4),
                      child: SizedBox(width: 130, child: Text((profilDe(m)['part'] as num) < 1 ? t.foyDemiPart : t.foyPartEntiere, textScaler: echelleTitre(context), style: theme.textTheme.titleMedium)),
                    ),
                    if (onRenommer != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Semantics(
                          identifier: 'renommer-personne',
                          child: IconButton(tooltip: t.foyRenommerPersonne(nom), color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.pencil, size: 24), onPressed: onRenommer),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Ses allergies à l'encre, toujours écrites ; le crayon ouvre la page des quatorze allergènes.
class _BandeAllergies extends StatelessWidget {
  const _BandeAllergies(this.m, {required this.modifiable});

  final Json m;
  final bool modifiable;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    final allergenes = List<String>.from(profilDe(m)['allergenes']);
    return Bande(
      couleur: fond,
      marge: const EdgeInsets.fromLTRB(20, 11, 6, 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(allergenes.isEmpty ? t.foyAucuneAllergie : t.foyAllergique(allergiesEnMots(s, allergenes)), style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: texte)),
                if (allergenes.isNotEmpty) Text(t.foyAllergieBloque, style: theme.textTheme.titleSmall?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: texte)),
              ],
            ),
          ),
          // référentiel jamais lu (premier lancement hors ligne) : pas de choix à proposer
          if (modifiable && s.referentiel.allergenes.isNotEmpty)
            Semantics(
              identifier: 'allergies-modifier',
              child: IconButton(tooltip: t.foyAllergiesModifier(m['nom']), color: texte, icon: const Icon(LucideIcons.pencil, size: 26), onPressed: () => ouvrirPage(context, (_) => PageAllergies(m['id']))),
            ),
        ],
      ),
    );
  }
}

// Combien de repas Cocotte lui prépare ; la semaine jour par jour au toucher.
class _BandeRepas extends StatelessWidget {
  const _BandeRepas(this.m);

  final Json m;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final plats = [for (final r in s.recettes.take(2)) r['id'] as String];
    return Semantics(
      identifier: 'profil-repas',
      button: true,
      child: Material(
        color: Teinte.menthe.de(context),
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: () => ouvrirPage(context, (_) => _PageRepas(m['id'])),
          child: Stack(
            children: [
              for (final (i, id) in plats.indexed) Positioned(right: i == 0 ? 66 : -20, top: 4, child: CocotteRecette(id, largeur: 104, angle: i * 20)),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 92, minWidth: double.infinity),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 172, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.foySesRepas, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall),
                      Text(t.foyRepasParSemaine(repasParSemaine(m, joursOffDe(s.reglages))), style: theme.textTheme.titleSmall?.copyWith(fontSize: 16)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageRepas extends StatelessWidget {
  const _PageRepas(this.id);

  final String id;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).membre(id);
    if (m == null) return const SizedBox.shrink();
    return PageFoyer(
      titre: context.t.foyRepasDe(m['nom']),
      fond: Teinte.menthe,
      enfants: [Padding(padding: const EdgeInsets.all(20), child: GrilleRepas(m))],
    );
  }
}
