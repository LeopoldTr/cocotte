import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/cocotte.dart';
import '../core/sejours_textes.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'sous_page.dart';

// L'initiale du foyer : « M » pour Ma famille, « L » pour Les Arcs, la maison tant que le nom n'est pas lu.
class InitialeFoyer extends StatelessWidget {
  const InitialeFoyer(this.nom, {super.key});

  final String nom;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initiale = nom.trim().characters.firstOrNull?.toUpperCase();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: 16,
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        child: initiale == null ? const Icon(LucideIcons.house, size: 18) : Text(initiale, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: scheme.onSecondaryContainer)),
      ),
    );
  }
}

// En tête de Semaine et du questionnaire : le foyer affiché, et au toucher les autres foyers de ce téléphone.
class BoutonFoyers extends StatelessWidget {
  const BoutonFoyers({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.selecteur == null) return const SizedBox.shrink();
    final nom = '${s.me?['foyer']?['nom'] ?? ''}';
    return Semantics(
      identifier: 'changer-foyer',
      child: IconButton(tooltip: context.t.foyersChanger(nom), icon: InitialeFoyer(nom), onPressed: () => ouvrirFoyers(context)),
    );
  }
}

Future<void> ouvrirFoyers(BuildContext context) {
  final AppState(:selecteur!, :maintenant) = AppScope.of(context);
  return ouvrirPage(context, (_) => _Foyers(selecteur, maintenant));
}

// Une cocotte par foyer de ce téléphone ; à l'ouverture, les autres foyers de la personne rejoignent la liste.
class _Foyers extends StatefulWidget {
  const _Foyers(this.selecteur, this.maintenant);

  final Selecteur selecteur;
  final DateTime maintenant;

  @override
  State<_Foyers> createState() => _FoyersState();
}

class _FoyersState extends State<_Foyers> {
  Selecteur get selecteur => widget.selecteur;

  @override
  void initState() {
    super.initState();
    selecteur.synchroniser().then((_) {
      if (mounted) setState(() {});
    });
  }

  // la page se ferme avant l'action : le foyer suivant s'affiche dessous
  void _puis(BuildContext context, VoidCallback action) {
    Navigator.pop(context);
    action();
  }

  Future<void> _oublier(BuildContext context, Espace e, String nom) async {
    final ok = await confirmer(context, titre: context.t.foyersOublierTitre(nom), texte: context.t.foyersOublierTexte, action: context.t.foyersOublierAction);
    if (ok && context.mounted) _puis(context, () => selecteur.oublier(e.id));
  }

  static const _fonds = [Teinte.ciel, Teinte.pois, Teinte.lavande, Teinte.radis, Teinte.menthe];
  static const _emaux = [Email.framboise, Email.cobalt, Email.sapin, Email.prune, Email.rose];

  Widget _foyer(BuildContext context, int i, Espace e) {
    final t = context.t;
    final theme = Theme.of(context);
    final s = AppScope.of(context);
    final nom = e.nom.isEmpty ? t.ongletFoyer : e.nom;
    final affiche = e.id == selecteur.actif;
    final plat = affiche ? (s.recettes.firstOrNull?['id'] as String?) : null;
    final email = _emaux[i % _emaux.length];
    return Material(
      color: _fonds[i % _fonds.length].de(context),
      clipBehavior: Clip.hardEdge,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              key: ValueKey('foyer-${e.id}'),
              identifier: 'foyer-${repere(nom)}',
              button: true,
              selected: affiche,
              child: InkWell(
                onTap: () => _puis(context, () => selecteur.basculer(e.id)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(left: -56, top: -10, child: affiche ? Cocotte(email: email, largeur: 176, contenu: plat == null ? null : ContenuRecette(plat)) : Cocotte.fermee(email: email, largeur: 176)),
                    // la bande grandit avec les dates d'un séjour
                    ConstrainedBox(
                      constraints: BoxConstraints(minHeight: texteAgrandi(context) ? 150 : 124),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(136, 10, 0, 10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(nom, maxLines: 3, overflow: TextOverflow.ellipsis, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall),
                            if (affiche) Text(t.foyersAffiche, textScaler: echelleTitre(context), style: theme.textTheme.titleSmall),
                            if (e.sejour case final x?) Text(datesSejour(x, widget.maintenant), textScaler: echelleTitre(context), style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Semantics(
            key: ValueKey('oublier-${e.id}'),
            identifier: 'oublier-foyer-${repere(nom)}',
            child: IconButton(tooltip: t.foyersOublier(nom), color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.x, size: 26), onPressed: () => _oublier(context, e, nom)),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Text(t.foyersTitre, style: Theme.of(context).textTheme.titleMedium),
                Semantics(container: true, header: true, namesRoute: true, child: Text(t.foyQuelFoyer, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.displayMedium)),
              ],
            ),
          ),
          // un séjour fini ou annulé quitte la liste ; il se relit depuis Foyer
          for (final (i, e) in selecteur.espaces.where((e) => e.id == selecteur.actif || (e.sejour?.ouvert(widget.maintenant) ?? true)).indexed) _foyer(context, i, e),
          LigneFoyer(t.foyersCreer, id: 'creer-autre-foyer', onTap: () => _puis(context, () => selecteur.ajouter(creer: true))),
          LigneFoyer(t.foyersRejoindre, id: 'rejoindre-autre-foyer', detail: t.foyersRejoindreDetail, trait: false, onTap: () => _puis(context, () => selecteur.ajouter(creer: false))),
        ],
      ),
    );
  }
}
