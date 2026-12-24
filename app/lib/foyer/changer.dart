import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/sejours_textes.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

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
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _Foyers(selecteur, maintenant),
  );
}

// À l'ouverture, les autres foyers de la personne rejoignent la liste.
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

  // la feuille se ferme avant l'action : le foyer suivant s'affiche dessous
  void _puis(BuildContext context, VoidCallback action) {
    Navigator.pop(context);
    action();
  }

  Future<void> _oublier(BuildContext context, Espace e, String nom) async {
    final ok = await confirmer(context, titre: context.t.foyersOublierTitre(nom), texte: context.t.foyersOublierTexte, action: context.t.foyersOublierAction);
    if (ok && context.mounted) _puis(context, () => selecteur.oublier(e.id));
  }

  Widget _ligne(BuildContext context, Espace e) {
    final nom = e.nom.isEmpty ? context.t.ongletFoyer : e.nom;
    final affiche = e.id == selecteur.actif;
    return Semantics(
      key: ValueKey('foyer-${e.id}'),
      identifier: 'foyer-${repere(nom)}',
      child: ListTile(
        selected: affiche,
        leading: InitialeFoyer(e.nom),
        title: Text(nom),
        subtitle: switch ([if (affiche) context.t.foyersAffiche, if (e.sejour case final x?) datesSejour(x, widget.maintenant)]) {
          [] => null,
          final lignes => Text(lignes.join('. ')),
        },
        onTap: () => _puis(context, () => selecteur.basculer(e.id)),
        trailing: Semantics(
          key: ValueKey('oublier-${e.id}'),
          identifier: 'oublier-foyer-${repere(nom)}',
          child: IconButton(tooltip: context.t.foyersOublier(nom), icon: const Icon(LucideIcons.logOut), onPressed: () => _oublier(context, e, nom)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Semantics(header: true, child: Text(context.t.foyersTitre, style: theme.textTheme.titleLarge)),
          ),
          // un séjour fini ou annulé quitte la liste ; il se relit depuis Foyer
          for (final e in selecteur.espaces)
            if (e.id == selecteur.actif || (e.sejour?.ouvert(widget.maintenant) ?? true)) _ligne(context, e),
          const Divider(),
          Semantics(
            identifier: 'creer-autre-foyer',
            child: ListTile(
              leading: const Icon(LucideIcons.plus),
              title: Text(context.t.foyersCreer),
              onTap: () => _puis(context, () => selecteur.ajouter(creer: true)),
            ),
          ),
          Semantics(
            identifier: 'rejoindre-autre-foyer',
            child: ListTile(
              leading: const Icon(LucideIcons.userPlus),
              title: Text(context.t.foyersRejoindre),
              subtitle: Text(context.t.foyersRejoindreDetail),
              onTap: () => _puis(context, () => selecteur.ajouter(creer: false)),
            ),
          ),
        ],
      ),
    );
  }
}
