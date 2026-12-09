import 'dart:async';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:http/http.dart' show ClientException;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/l10n.dart';
import 'api.dart';
import 'pictos.dart';
import 'state.dart';
import 'weeks.dart';

// la barre de navigation flotte sur les onglets (Scaffold.extendBody) : la fin d'une liste d'onglet remonte au-dessus
EdgeInsets sousLaBarre(BuildContext context, EdgeInsets p) => p.copyWith(bottom: p.bottom + MediaQuery.paddingOf(context).bottom);

Future<void> partagerTexte(String texte) => SharePlus.instance.share(ShareParams(text: texte));

// TalkBack lit le message sans déplacer le focus : la fin d'une attente, un total qui change
void annoncer(String message) {
  final vue = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (vue != null) SemanticsService.sendAnnouncement(vue, message, TextDirection.ltr);
}

// la part variable d'un identifiant Semantics (resource-id lu par Maestro) : « Oignon jaune » → oignon-jaune
String repere(String texte) => texte.trim().toLowerCase().replaceAll(RegExp(r"[\s']+"), '-');

// espace insécable : le symbole ne part jamais seul à la ligne ; « 12,50 € » en français, « €12.50 » en anglais
String euros(num v) => langue == 'fr' ? '${decimal(v, 2)}\u00a0€' : '${v < 0 ? '-' : ''}€${decimal(v.abs(), 2)}';

// « 12 € » / « €12 » : un montant arrondi à l'euro
String eurosRond(int v) => traduction.montantRond('$v');

// Un ❤ (ou un « J'aime » de Découvrir) d'un membre, ou notée top par quelqu'un et pas bof par un autre.
bool aimeeDuFoyer(Json r) {
  final notes = r['notes'] as List? ?? const [];
  return (r['avis'] as List? ?? const []).any((a) => a['avis'] == 'aime') ||
      (notes.any((n) => n['note'] == 'top') && !notes.any((n) => n['note'] == 'bof'));
}

// Le seul constructeur de SnackBar : avec une action, persist par défaut la laisse affichée sous TalkBack et elle masque « Valider »
// au-dessus d'un bouton fixe en bas de page (dessus), elle flotte pour ne jamais le masquer
// annuler : l'action « Annuler » qui défait ce que le message annonce
SnackBar snack(String texte, {SnackBarAction? action, VoidCallback? annuler, Duration duration = const Duration(seconds: 4), double? dessus}) =>
    SnackBar(content: Text(texte), persist: false, action: action ?? (annuler == null ? null : SnackBarAction(label: traduction.annuler, onPressed: annuler)), duration: duration,
      behavior: dessus == null ? null : SnackBarBehavior.floating,
      margin: dessus == null ? null : EdgeInsets.fromLTRB(16, 0, 16, dessus),
    );

// Exécute une action réseau et affiche les erreurs de l'API en bas de l'écran.
Future<void> run(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  final t = context.t;
  // l'embarquement n'a pas encore d'état : pas de bannière hors ligne là
  final etat = context.getInheritedWidgetOfExactType<AppScope>()?.notifier;
  try {
    await action();
    etat?.enLigne();
  } on ApiError catch (e) {
    messenger.showSnackBar(snack(e.toString()));
  } on Exception catch (e) {
    if (e is! ClientException && e is! SocketException && e is! TimeoutException) rethrow;
    etat?.signalerHorsLigne();
    messenger.showSnackBar(snack(t.pasDeConnexion));
  }
}

// Une question avant une action qu'on ne défait pas ; vrai si l'utilisateur confirme.
Future<bool> confirmer(BuildContext context, {required String titre, required String texte, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titre),
        content: Text(texte),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t.annuler)),
          Semantics(identifier: 'confirmer', child: FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action))),
        ],
      ),
    ) ==
    true;

class EmptyCard extends StatelessWidget {
  const EmptyCard(this.message, {super.key, this.action, this.pose = Pose.repos});

  final String message;
  final Widget? action;
  // l'humeur de Cocotte : oups pour un échec, cherche pour une recherche vide, bravo pour une fin
  final Pose pose;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Cocotte(pose),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

// Un problème ou une précaution sur un plat, un article : l'icône le dit autant que la couleur.
class Alerte extends StatelessWidget {
  const Alerte(this.texte, {super.key, this.icone = LucideIcons.circleAlert, this.precaution = false});

  final String texte;
  final IconData icone;
  // une précaution (vérifier une étiquette) n'est pas un problème : pas en rouge, sinon le rouge ne veut plus rien dire
  final bool precaution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final couleur = precaution ? theme.colorScheme.tertiary : theme.colorScheme.error;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icone, size: 18, color: couleur),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(texte, style: theme.textTheme.bodyMedium?.copyWith(color: couleur)),
        ),
      ],
    );
  }
}

// Dans le navigateur d'un ordinateur, l'app garde la largeur d'un téléphone, centrée sur la page.
class LargeurTelephone extends StatelessWidget {
  const LargeurTelephone({super.key, required this.child});

  final Widget child;
  static const largeur = 520.0;

  @override
  Widget build(BuildContext context) {
    final ecran = MediaQuery.of(context);
    if (ecran.size.width <= largeur) return child;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: largeur,
          child: MediaQuery(data: ecran.copyWith(size: Size(largeur, ecran.size.height)), child: ClipRect(child: child)),
        ),
      ),
    );
  }
}
