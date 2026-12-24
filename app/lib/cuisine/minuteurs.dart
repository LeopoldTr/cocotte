import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'gestes.dart';
import 'seconde.dart';

DateTime finDe(Json m) => DateTime.parse(m['fin'] as String);

// « Chili de bœuf aux haricots rouges étape 2 » → « Chili de bœuf étape 2 » : lisible de loin, assez pour savoir quelle cuisson
String nomMinuteur(String nom) {
  final m = RegExp(r'^(.+?) ((?:étape|step) \d+)$').firstMatch(nom);
  if (m == null) return nom;
  final court = m[1]!.split(RegExp(r' (?:aux?|à|avec|et|en|sauce|façon) ')).first;
  return '$court ${m[2]}';
}

// annulé avant la sonnerie : remis au besoin avec le temps qu'il lui restait
Future<void> annulerMinuteur(BuildContext context, Json m) async {
  final s = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final t = context.t;
  final reste = finDe(m).difference(s.maintenant);
  await run(context, () => s.arreterMinuteur(m, s.maintenant));
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      snack(
        t.cuiMinuteurAnnule,
        annuler: () => s.demarrerMinuteur(m['nom'] as String, reste.inMilliseconds / 60000, plat: m['plat'] as String?, etape: m['etape'] as int?).catchError((_) {}),
      ),
    );
}

// Les minuteurs de la session, sur tous les onglets comme en cuisine : celui qui a sonné reste là et vibre jusqu'à « Arrêter ».
// Toucher un minuteur ouvre sa recette ; un appui long l'annule, avec de quoi le remettre.
class BandeauMinuteurs extends StatelessWidget {
  const BandeauMinuteurs({super.key, this.onOuvrir, this.onArrete, this.montrer});

  final void Function(Json minuteur)? onOuvrir;
  // en cuisine : la recette dont la cuisson vient de finir passe devant
  final void Function(Json minuteur)? onArrete;
  // en cuisine : la cocotte de la recette porte déjà son compte à rebours, seuls les autres se lisent ici
  final bool Function(Json minuteur)? montrer;

  Future<void> _arreter(BuildContext context, AppState s, Json m) async {
    await run(context, () => s.arreterMinuteur(m, s.maintenant));
    onArrete?.call(m);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ChaqueSeconde(
      actif: s.minuteurs.isNotEmpty,
      onSeconde: () {
        if (s.minuteurs.any((m) => !finDe(m).isAfter(s.maintenant))) HapticFeedback.vibrate();
      },
      builder: (context) {
        final now = s.maintenant;
        final finis = s.minuteurs.where((m) => !finDe(m).isAfter(now)).toList();
        final actifs = s.minuteurs.where((m) => finDe(m).isAfter(now) && (montrer?.call(m) ?? true)).toList();
        if (finis.isEmpty && actifs.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in finis) _Sonne(m, onArreter: () => _arreter(context, s, m)),
            if (actifs.isNotEmpty)
              Material(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(children: [for (final m in actifs) _Minuteur(m, reste: finDe(m).difference(now), onTap: () => onOuvrir?.call(m), onLongPress: () => annulerMinuteur(context, m))]),
                ),
              ),
          ],
        );
      },
    );
  }
}

// La cocotte de la recette, couvercle posé ; un minuteur sans recette n'a que son horloge.
class _Pot extends StatelessWidget {
  const _Pot(this.m);

  final Json m;

  @override
  Widget build(BuildContext context) => switch (m['plat']) {
    final String id => CocotteRecette(id, largeur: 62),
    _ => const SizedBox(width: 48, child: Icon(LucideIcons.timer, size: 32)),
  };
}

class _Sonne extends StatelessWidget {
  const _Sonne(this.m, {required this.onArreter});

  final Json m;
  final VoidCallback onArreter;

  @override
  Widget build(BuildContext context) {
    final (fond, texte) = BandeEncre.couleurs(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Bande(
        couleur: fond,
        marge: const EdgeInsets.fromLTRB(14, 8, 16, 8),
        child: IconTheme.merge(
          data: IconThemeData(color: texte),
          child: Row(
            spacing: 10,
            children: [
              _Pot(m),
              Expanded(child: Text(context.t.cuiTermine(nomMinuteur(m['nom'] as String)), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: texte))),
              Semantics(
                identifier: 'minuteur-arreter',
                child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(96, 56), backgroundColor: BandeEncre.bouton, foregroundColor: encre), onPressed: onArreter, child: Text(context.t.cuiArreter)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// le compte à rebours en grand, en chiffres de même largeur pour ne pas danser, puis la cuisson qu'il surveille
class _Minuteur extends StatelessWidget {
  const _Minuteur(this.m, {required this.reste, required this.onTap, required this.onLongPress});

  final Json m;
  final Duration reste;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nom = nomMinuteur(m['nom'] as String);
    return Semantics(
      button: true,
      label: context.t.cuiMinuteurLabel(nom, mmss(reste)),
      onLongPressHint: context.t.cuiAnnulerMinuteurHint,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              _Pot(m),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(mmss(reste), textScaler: echelleTitre(context), style: chiffres(theme.textTheme.headlineSmall)),
                  Text(nom, style: theme.textTheme.bodyMedium),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle? chiffres(TextStyle? style) => style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
