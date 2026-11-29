import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'gestes.dart';

// « Chili de bœuf aux haricots rouges étape 2 » → « Chili de bœuf étape 2 » : lisible de loin, assez pour savoir quelle cuisson
String nomMinuteur(String nom) {
  final m = RegExp(r'^(.+?) ((?:étape|step) \d+)$').firstMatch(nom);
  if (m == null) return nom;
  final court = m[1]!.split(RegExp(r' (?:aux?|à|avec|et|en|sauce|façon) ')).first;
  return '$court ${m[2]}';
}

// Les minuteurs de la session, sur tous les onglets comme en cuisine : celui qui a sonné reste rouge et vibre jusqu'à « Arrêter ».
// Toucher un minuteur ouvre sa recette ; un appui long l'annule, avec de quoi le remettre.
class BandeauMinuteurs extends StatefulWidget {
  const BandeauMinuteurs({super.key, this.onOuvrir, this.onArrete});

  final void Function(Json minuteur)? onOuvrir;
  // en cuisine : la recette dont la cuisson vient de finir passe devant
  final void Function(Json minuteur)? onArrete;

  @override
  State<BandeauMinuteurs> createState() => _BandeauMinuteursState();
}

class _BandeauMinuteursState extends State<BandeauMinuteurs> {
  // 1 s : anime le compte à rebours ; ne tourne que s'il y a un minuteur, sinon il ne s'arrêterait jamais
  Timer? _tick;

  void _gererTick(bool actif) {
    if (actif && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final s = AppScope.of(context);
        if (s.minuteurs.any((m) => !DateTime.parse(m['fin'] as String).isAfter(s.maintenant))) HapticFeedback.vibrate();
        setState(() {});
      });
    } else if (!actif && _tick != null) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _arreter(AppState s, Json m) async {
    await run(context, () => s.arreterMinuteur(m, s.maintenant));
    widget.onArrete?.call(m);
  }

  // annulé avant la sonnerie : remis au besoin avec le temps qu'il lui restait
  Future<void> _annuler(AppState s, Json m) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    final reste = DateTime.parse(m['fin'] as String).difference(s.maintenant);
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

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final minuteurs = s.minuteurs;
    _gererTick(minuteurs.isNotEmpty);
    if (minuteurs.isEmpty) return const SizedBox.shrink();
    final now = s.maintenant;
    final finis = minuteurs.where((m) => !DateTime.parse(m['fin'] as String).isAfter(now)).toList();
    final actifs = minuteurs.where((m) => DateTime.parse(m['fin'] as String).isAfter(now)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final m in finis)
          Material(
            color: scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(LucideIcons.timerOff, color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(context.t.cuiTermine(nomMinuteur(m['nom'] as String)), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: scheme.onErrorContainer)),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    identifier: 'minuteur-arreter',
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(96, 56), backgroundColor: scheme.error, foregroundColor: scheme.onError),
                      onPressed: () => _arreter(s, m),
                      child: Text(context.t.cuiArreter),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (actifs.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                for (final m in actifs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _Minuteur(m, reste: DateTime.parse(m['fin'] as String).difference(now), onTap: () => widget.onOuvrir?.call(m), onLongPress: () => _annuler(s, m)),
                  ),
              ],
            ),
          ),
      ],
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
    final scheme = theme.colorScheme;
    final nom = nomMinuteur(m['nom'] as String);
    return Semantics(
      button: true,
      label: context.t.cuiMinuteurLabel(nom, mmss(reste)),
      onLongPressHint: context.t.cuiAnnulerMinuteurHint,
      excludeSemantics: true,
      child: Material(
        color: scheme.tertiaryContainer.withValues(alpha: .35),
        shape: RoundedRectangleBorder(borderRadius: Arrondi.moyen, side: BorderSide(color: scheme.tertiaryContainer, width: 2)),
        child: InkWell(
          borderRadius: Arrondi.moyen,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 16, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PictoImage(Picto.minuteur, taille: 28),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(mmss(reste), style: theme.textTheme.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()], color: scheme.onSurface)),
                    Text(nom, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
