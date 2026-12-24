import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/bande.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'sous_page.dart';

// Copie un texte et le dit : un code, une adresse.
Future<void> copier(BuildContext context, String texte, String message) async {
  await Clipboard.setData(ClipboardData(text: texte));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(snack(message));
}

// Un code à dicter ou à recopier : en grand, épelé par TalkBack, copié au toucher.
class CodeACopier extends StatelessWidget {
  const CodeACopier(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          label: context.t.assistantCodeSemantique(code.split('').join(' ')),
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(code, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.displayMedium?.copyWith(letterSpacing: 1)),
          ),
        ),
      ),
      IconButton(tooltip: context.t.assistantCopierCode, color: Theme.of(context).colorScheme.onSurface, icon: const Icon(LucideIcons.copy, size: 26), onPressed: () => copier(context, code, context.t.assistantCodeCopie)),
    ],
  );
}

// Inviter : le lien d'installation et le code partagés ensemble, ou le code seul à copier.
class PageInvitation extends StatelessWidget {
  const PageInvitation({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    return PageFoyer(
      titre: t.foyQuiVient,
      fond: Teinte.radis,
      dessin: const PictoImage(Picto.inviter, taille: 128),
      enfants: [
        Bande(
          couleur: Theme.of(context).colorScheme.surface,
          marge: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(t.foyInviterTexte, style: Theme.of(context).textTheme.bodyLarge),
              CodeACopier(s.me!['foyer']['code'] as String),
              Semantics(identifier: 'inviter-envoyer', child: FilledButton(onPressed: () => s.partager(s.invitation), child: Text(t.foyEnvoyerLien))),
            ],
          ),
        ),
      ],
    );
  }
}

// Ce qui sert rarement : changer le code, la confidentialité, puis se déconnecter, quitter ou supprimer le foyer.
class PageCompte extends StatelessWidget {
  const PageCompte({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    return PageFoyer(
      titre: t.foyerCompte,
      fond: Teinte.ciel,
      dessin: const PictoImage(Picto.compte, taille: 104),
      enfants: [
        LigneFoyer(t.compteChangerCode, id: 'compte-code', detail: t.compteCodeActuel('${s.me!['foyer']['code']}'), onTap: () => _nouveauCode(context)),
        LigneFoyer(
          t.compteConfidentialite,
          id: 'compte-confidentialite',
          trait: false,
          apres: const Icon(LucideIcons.externalLink, size: 24),
          onTap: () => launchUrl(Uri.parse('${s.api.base}/confidentialite'), mode: LaunchMode.externalApplication),
        ),
        ColoredBox(
          color: Teinte.radis.de(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneFoyer(t.compteSeDeconnecterTelephone, id: 'compte-deconnexion', onTap: () => _deconnecter(context)),
              LigneFoyer(t.compteQuitterFoyer, id: 'compte-quitter', onTap: () => _quitter(context)),
              LigneFoyer(t.compteSupprimerFoyer, id: 'supprimer-foyer', trait: false, onTap: () => _supprimer(context)),
            ],
          ),
        ),
      ],
    );
  }

  static Future<void> _nouveauCode(BuildContext context) async {
    final s = AppScope.of(context);
    final ok = await confirmer(
      context,
      titre: context.t.compteChangerCodeTitre,
      texte: context.t.compteChangerCodeTexte,
      action: context.t.compteChangerCode,
    );
    if (!ok || !context.mounted) return;
    await run(context, () async {
      await s.api.post('/foyer/code');
      await s.refresh();
    });
  }

  static Future<void> _deconnecter(BuildContext context) async {
    final s = AppScope.of(context);
    final ok = await confirmer(
      context,
      titre: context.t.compteSeDeconnecterTitre,
      texte: context.t.compteSeDeconnecterTexte('${s.me!['foyer']['code']}'),
      action: context.t.compteSeDeconnecter,
    );
    if (!ok || !context.mounted) return;
    await run(context, () async {
      await s.api.post('/moi/deconnexion');
      s.onLogout();
    });
  }

  static Future<void> _quitter(BuildContext context) async {
    final s = AppScope.of(context);
    final ok = await confirmer(
      context,
      titre: context.t.compteQuitterTitre,
      texte: context.t.compteQuitterTexte,
      action: context.t.compteQuitter,
    );
    if (!ok || !context.mounted) return;
    await run(context, () async {
      await s.api.delete('/membres/${s.me!['membre']['id']}');
      s.onLogout();
    });
  }

  static Future<void> _supprimer(BuildContext context) async {
    final s = AppScope.of(context);
    final ok = await confirmer(
      context,
      titre: context.t.compteSupprimerTitre('${s.me!['foyer']['nom']}'),
      texte: context.t.compteSupprimerTexte,
      action: context.t.supprimer,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    await run(context, () async {
      await s.api.delete('/foyer');
      s.onLogout();
      messenger.showSnackBar(snack(t.compteFoyerSupprime));
    });
  }
}

// Une sous-page du foyer : même état, même marge que la page Foyer.
Future<void> ouvrirSousPage(BuildContext context, String titre, List<Widget> contenu) {
  final s = AppScope.of(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AppScope(
        state: s,
        child: Scaffold(
          appBar: AppBar(title: Text(titre)),
          body: ListView(padding: const EdgeInsets.all(16), children: contenu),
        ),
      ),
    ),
  );
}
