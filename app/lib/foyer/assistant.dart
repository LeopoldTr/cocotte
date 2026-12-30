import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'compte.dart';
import 'sous_page.dart';

// Les recettes se rédigent avec l'assistant de chacun (Claude, ChatGPT…), branché sur le MCP du foyer. La page se ferme quand on revient à l'écran d'où on l'a ouverte.
// week : la semaine affichée, que l'assistant doit rédiger ; sans elle (depuis Foyer), la prochaine non validée
Future<void> ouvrirAssistant(BuildContext context, [Json? week]) => ouvrirPage(context, (_) => PageAssistant(week: week));

class PageAssistant extends StatefulWidget {
  const PageAssistant({super.key, this.week});

  final Json? week;

  @override
  State<PageAssistant> createState() => _PageAssistantState();
}

class _PageAssistantState extends State<PageAssistant> {
  String? _code;
  bool _attente = false;

  Future<void> _demanderCode() async {
    final s = AppScope.of(context);
    setState(() => _attente = true);
    try {
      await run(context, () async {
        final r = await s.api.post('/moi/assistant');
        if (mounted) setState(() => _code = r['code'] as String);
      });
    } finally {
      if (mounted) setState(() => _attente = false);
    }
  }

  Future<void> _deconnecter() async {
    final s = AppScope.of(context);
    final ok = await confirmer(
      context,
      titre: context.t.assistantDeconnecterTitre,
      texte: context.t.assistantDeconnecterTexte,
      action: context.t.assistantDeconnecter,
    );
    if (!ok || !mounted) return;
    await run(context, () async {
      await s.api.delete('/moi/assistants');
      // le serveur a aussi effacé le code en cours
      if (mounted) setState(() => _code = null);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(snack(context.t.assistantsDeconnectes));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final adresse = '${s.api.base}/mcp';
    final code = _code;
    final week = widget.week;
    return PageFoyer(
      titre: t.foyTonAssistant,
      texte: t.assistantIntro,
      fond: Teinte.menthe,
      dessin: const PictoImage(Picto.recettes, taille: 116),
      enfants: [
        _Etape(
          numero: 1,
          titre: t.assistantEtape1,
          texte: t.assistantEtape1Texte,
          enfants: [
            Row(
              children: [
                Expanded(child: SelectableText(adresse, style: theme.textTheme.titleMedium)),
                IconButton(tooltip: t.assistantCopierAdresse, color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.copy, size: 26), onPressed: () => copier(context, adresse, t.assistantAdresseCopiee)),
              ],
            ),
          ],
        ),
        _Etape(
          numero: 2,
          titre: t.assistantEtape2,
          texte: t.assistantEtape2Texte,
          fond: Teinte.pois,
          enfants: [
            if (code == null)
              Semantics(identifier: 'assistant-code', child: FilledButton(onPressed: _attente ? null : _demanderCode, child: Text(t.assistantObtenirCode, textAlign: TextAlign.center)))
            else ...[
              CodeACopier(code),
              Align(alignment: Alignment.centerLeft, child: LienSouligne(t.assistantNouveauCode, id: 'assistant-nouveau-code', onTap: _attente ? null : _demanderCode)),
            ],
          ],
        ),
        _Etape(
          numero: 3,
          titre: week == null ? t.assistantEtape3Semaine : t.assistantEtape3Date(dateSemaine(week['semaine'] as String, dateDuJour(week, dejaPrevus(week) + 1))),
          texte: week == null ? t.assistantEtape3TexteSemaine : t.assistantEtape3TexteDate('${week['semaine']}'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Align(alignment: Alignment.centerLeft, child: LienSouligne(t.assistantDeconnecterBouton, id: 'assistant-deconnecter', onTap: _deconnecter)),
        ),
      ],
    );
  }
}

// Une étape à faire dans l'ordre : son chiffre en grand, ce qu'il faut faire, de quoi le faire.
class _Etape extends StatelessWidget {
  const _Etape({required this.numero, required this.titre, required this.texte, this.fond, this.enfants = const []});

  final int numero;
  final String titre, texte;
  final Teinte? fond;
  final List<Widget> enfants;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Bande(
      couleur: fond?.de(context) ?? theme.colorScheme.surface,
      marge: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Semantics(
            container: true,
            header: true,
            label: '$numero. $titre',
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$numero', textScaler: echelleTitre(context), style: theme.textTheme.displayMedium),
                const SizedBox(width: 12),
                Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall?.copyWith(fontSize: 23)))),
              ],
            ),
          ),
          Text(texte, style: theme.textTheme.bodyLarge),
          ...enfants,
        ],
      ),
    );
  }
}
