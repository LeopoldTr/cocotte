import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'compte.dart';

// Les recettes se rédigent avec l'assistant de chacun (Claude, ChatGPT…), branché sur le MCP du foyer
class AssistantTile extends StatelessWidget {
  const AssistantTile({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'foyer-assistant',
    child: ListTile(
      leading: const PictoImage(Picto.recettes),
      title: Text(context.t.assistantConnecter),
      subtitle: Text(context.t.assistantResume),
      trailing: const Icon(LucideIcons.chevronRight),
      onTap: () => ouvrirAssistant(context),
    ),
  );
}

// La page qui connecte un assistant ; se ferme quand on revient à l'écran d'où on l'a ouverte
// week : la semaine affichée, que l'assistant doit rédiger ; sans elle (depuis Foyer), la prochaine non validée
Future<void> ouvrirAssistant(BuildContext context, [Json? week]) => ouvrirSousPage(context, context.t.assistantConnecter, [ConnecterAssistant(week: week)]);

class ConnecterAssistant extends StatefulWidget {
  const ConnecterAssistant({super.key, this.week});

  final Json? week;

  @override
  State<ConnecterAssistant> createState() => _ConnecterAssistantState();
}

class _ConnecterAssistantState extends State<ConnecterAssistant> {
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

  Future<void> _copier(String texte, String message) async {
    await Clipboard.setData(ClipboardData(text: texte));
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(snack(message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final adresse = '${s.api.base}/mcp';
    final code = _code;
    final week = widget.week;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.t.assistantIntro,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        _Etape(
          numero: 1,
          titre: context.t.assistantEtape1,
          texte: context.t.assistantEtape1Texte,
          child: Card.outlined(
            margin: EdgeInsets.zero,
            child: ListTile(
              title: SelectableText(adresse, style: theme.textTheme.bodyLarge),
              trailing: IconButton(tooltip: context.t.assistantCopierAdresse, icon: const Icon(LucideIcons.copy), onPressed: () => _copier(adresse, context.t.assistantAdresseCopiee)),
            ),
          ),
        ),
        const SizedBox(height: 24),
        _Etape(
          numero: 2,
          titre: context.t.assistantEtape2,
          texte: context.t.assistantEtape2Texte,
          child: code == null
              ? Semantics(
                  identifier: 'assistant-code',
                  child: FilledButton.icon(
                    onPressed: _attente ? null : _demanderCode,
                    icon: const Icon(LucideIcons.keyRound),
                    label: Text(context.t.assistantObtenirCode),
                  ),
                )
              : Card.filled(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    title: Semantics(
                      label: context.t.assistantCodeSemantique(code.split('').join(' ')),
                      excludeSemantics: true,
                      child: Text(code, style: theme.textTheme.headlineMedium?.copyWith(letterSpacing: 4, fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                    trailing: IconButton(tooltip: context.t.assistantCopierCode, icon: const Icon(LucideIcons.copy), onPressed: () => _copier(code, context.t.assistantCodeCopie)),
                  ),
                ),
        ),
        if (code != null) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _attente ? null : _demanderCode, child: Text(context.t.assistantNouveauCode))),
        const SizedBox(height: 24),
        _Etape(
          numero: 3,
          titre: week == null ? context.t.assistantEtape3Semaine : context.t.assistantEtape3Date(dateSemaine(week['semaine'] as String, debutPlan(week))),
          texte: week == null ? context.t.assistantEtape3TexteSemaine : context.t.assistantEtape3TexteDate('${week['semaine']}'),
        ),
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(onPressed: _deconnecter, icon: const Icon(LucideIcons.unplug), label: Text(context.t.assistantDeconnecterBouton)),
        ),
      ],
    );
  }
}

class _Etape extends StatelessWidget {
  const _Etape({required this.numero, required this.titre, required this.texte, this.child});

  final int numero;
  final String titre;
  final String texte;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('$numero. $titre', style: theme.textTheme.titleMedium)),
        const SizedBox(height: 4),
        Text(texte, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        if (child case final c?) ...[const SizedBox(height: 12), c],
      ],
    );
  }
}
