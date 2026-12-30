import 'package:flutter/widgets.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Un plat déjà cuisiné ne quitte pas la semaine sans qu'on le sache : il est au frigo, et ses portions n'auraient plus de repas. Vrai si l'on continue.
Future<bool> quitteCuisine(BuildContext context, String semaine, String id, String nom, {bool remplace = false}) async {
  final week = AppScope.of(context).semaineDe(semaine);
  if (!List<String>.from(week?['cuisines'] as List? ?? const []).contains(id)) return true;
  final t = context.t;
  return confirmer(context, titre: t.semDejaCuisineTitre(nom), texte: remplace ? t.semDejaCuisineRemplacer : t.semDejaCuisineRetirer, action: remplace ? t.semRemplacer : t.retirer, garder: t.semLeGarder);
}
