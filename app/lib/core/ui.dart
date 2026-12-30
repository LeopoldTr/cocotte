import 'dart:async';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:http/http.dart' show ClientException;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/l10n.dart';
import 'api.dart';
import 'cocotte.dart';
import 'state.dart';
import 'theme.dart';
import 'weeks.dart';

// la fin d'une liste remonte au-dessus du geste système en plein écran, de la barre flottante dans un onglet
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
// arrondie, elle flotte de la largeur de la barre du bas ; dessus : l'écart à laisser au-dessus d'un bouton fixe en bas de page
// annuler : l'action « Annuler » qui défait ce que le message annonce
SnackBar snack(String texte, {SnackBarAction? action, VoidCallback? annuler, Duration duration = const Duration(seconds: 4), double dessus = 8}) =>
    SnackBar(content: Text(texte), persist: false, action: action ?? (annuler == null ? null : SnackBarAction(label: traduction.annuler, onPressed: annuler)), duration: duration,
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: Arrondi.grand),
      margin: EdgeInsets.fromLTRB(16, 0, 16, dessus),
    );

// Changer de semaine efface le message de celle qu'on quitte, avec son « Annuler »
void changerDeSemaine(BuildContext context, VoidCallback aller) {
  ScaffoldMessenger.of(context).clearSnackBars();
  aller();
}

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

// Une question avant une action qu'on ne défait pas ; vrai si l'utilisateur confirme. Une feuille d'où dépasse une cocotte vide ; garder est le choix mis en avant.
Future<bool> confirmer(BuildContext context, {required String titre, required String texte, required String action, String? garder}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Teinte.radis.de(context),
      clipBehavior: Clip.none,
      builder: (context) {
        final theme = Theme.of(context);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(top: -76, right: -34, child: Cocotte(email: Email.sapin, largeur: 178, angle: -24)),
            SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(padding: const EdgeInsets.only(right: 128), child: Semantics(header: true, namesRoute: true, child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.headlineLarge))),
                    // sous le ventre de la cocotte
                    const SizedBox(height: 14),
                    Text(texte, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Semantics(identifier: 'confirmer', child: TextButton(style: TextButton.styleFrom(minimumSize: const Size(64, 56), textStyle: theme.textTheme.titleLarge), onPressed: () => Navigator.pop(context, true), child: Text(action))),
                          Semantics(identifier: 'garder', child: FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(garder ?? context.t.annuler))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ) ==
    true;

// Rien à montrer, un échec ou une fin : une cocotte vide, ou couvercle posé quand c'est fini, et ce qu'on peut faire.
class EmptyCard extends StatelessWidget {
  const EmptyCard(this.message, {super.key, this.action, this.fini = false});

  final String message;
  final Widget? action;
  final bool fini;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          fini ? const Cocotte.fermee(email: Email.sapin, largeur: 160) : const Cocotte(email: Email.sapin, largeur: 160),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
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
