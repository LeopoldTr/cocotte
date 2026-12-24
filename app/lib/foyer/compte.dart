import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Inviter : le lien d'installation et le code partagés ensemble au toucher, le code seul à copier.
class InvitationTile extends StatelessWidget {
  const InvitationTile({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final code = s.me!['foyer']['code'] as String;
    return ListTile(
      leading: const PictoImage(Picto.inviter),
      title: Text(context.t.compteInviter),
      subtitle: Text(context.t.compteCodeInvitation(code)),
      onTap: () => s.partager(s.invitation),
      trailing: IconButton(
        tooltip: context.t.assistantCopierCode,
        icon: const Icon(LucideIcons.copy),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: code));
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(snack(context.t.assistantCodeCopie));
        },
      ),
    );
  }
}

// Ce qui sert rarement : changer le code, se déconnecter, quitter ou supprimer le foyer, la confidentialité.
class CompteFoyer extends StatelessWidget {
  const CompteFoyer({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final rouge = Theme.of(context).colorScheme.error;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(LucideIcons.keyRound),
            title: Text(context.t.compteNouveauCode),
            subtitle: Text(context.t.compteCodeActuel('${s.me!['foyer']['code']}')),
            onTap: () => _nouveauCode(context),
          ),
          ListTile(leading: const Icon(LucideIcons.logOut), title: Text(context.t.compteSeDeconnecterTelephone), onTap: () => _deconnecter(context)),
          ListTile(textColor: rouge, iconColor: rouge, leading: const Icon(LucideIcons.logOut), title: Text(context.t.compteQuitterFoyer), onTap: () => _quitter(context)),
          Semantics(
            identifier: 'supprimer-foyer',
            child: ListTile(
              textColor: rouge,
              iconColor: rouge,
              leading: const Icon(LucideIcons.trash2),
              title: Text(context.t.compteSupprimerFoyer),
              onTap: () => _supprimer(context),
            ),
          ),
          ListTile(
            leading: const Icon(LucideIcons.shieldCheck),
            title: Text(context.t.compteConfidentialite),
            trailing: const Icon(LucideIcons.externalLink),
            onTap: () => launchUrl(Uri.parse('${s.api.base}/confidentialite'), mode: LaunchMode.externalApplication),
          ),
        ],
      ),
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
Future<void> ouvrirSousPage(BuildContext context, String titre, List<Widget> contenu, {bool marge = true}) {
  final s = AppScope.of(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AppScope(
        state: s,
        child: Scaffold(
          appBar: AppBar(title: Text(titre)),
          body: ListView(padding: marge ? const EdgeInsets.all(16) : const EdgeInsets.only(bottom: 24), children: contenu),
        ),
      ),
    ),
  );
}
