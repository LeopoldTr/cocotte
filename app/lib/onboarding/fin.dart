import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../foyer/membres.dart';
import '../l10n/l10n.dart';

// La dernière question : les rappels de ce téléphone, et l'invitation des autres adultes.
class FinQuestions extends StatefulWidget {
  const FinQuestions({super.key});

  @override
  State<FinQuestions> createState() => _FinQuestionsState();
}

class _FinQuestionsState extends State<FinQuestions> {
  // la réponse d'Android à la demande de notifications
  bool? rappels;

  Future<void> _activer() async {
    final ok = await AppScope.of(context).rappels?.demanderPermission() ?? false;
    if (mounted) setState(() => rappels = ok);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final adulte = s.membres.where((m) => m['telephone'] != true && (profilDe(m)['part'] as num) >= 1).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // le navigateur n'a pas de notifications programmées : la fin n'y est que l'invitation
        if (!kIsWeb)
          Expanded(
            child: _Volet(
              couleur: theme.colorScheme.surface,
              picto: Picto.rappel,
              angle: .17,
              titre: t.qRappelsTitre,
              enfants: [
                Text(t.qRappelsIntro, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 6),
                Semantics(
                  liveRegion: true,
                  child: switch (rappels) {
                    null => LienSouligne(t.qActiverRappels, id: 'activer-rappels', onTap: _activer),
                    true => Mention(t.qRappelsActives),
                    false => Text(t.qRappelsRefuses, style: theme.textTheme.titleMedium),
                  },
                ),
              ],
            ),
          ),
        Expanded(
          child: _Volet(
            couleur: Teinte.radis.de(context),
            picto: Picto.inviter,
            angle: -.21,
            titre: adulte == null ? t.qInviteQuelquUn : t.qInvitePersonne(adulte['nom']),
            enfants: [
              Text(t.qInvitationTexte, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${s.me!['foyer']['code']}', textScaler: echelleTitre(context), style: theme.textTheme.displaySmall?.copyWith(letterSpacing: .5)),
              ),
              LienSouligne(t.qEnvoyerLien, id: 'envoyer-lien', onTap: () => s.partager(s.invitation)),
            ],
          ),
        ),
      ],
    );
  }
}

// Une moitié d'écran : un titre, sa phrase, son action, et un dessin qui sort du coin
class _Volet extends StatelessWidget {
  const _Volet({required this.couleur, required this.picto, required this.angle, required this.titre, required this.enfants});

  final Color couleur;
  final Picto picto;
  final double angle;
  final String titre;
  final List<Widget> enfants;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: couleur,
    child: ClipRect(
      child: Stack(
        children: [
          Positioned(right: -18, bottom: 2, child: Transform.rotate(angle: angle, child: PictoImage(picto, taille: 122))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 90, bottom: 7),
                  child: Semantics(container: true, header: true, child: Text(titre, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineMedium)),
                ),
                for (final e in enfants) Padding(padding: const EdgeInsets.only(right: 96), child: e),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
