import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../foyer/membres.dart';
import '../foyer/profil_champs.dart';
import '../l10n/l10n.dart';

const fondsPersonnes = [Teinte.ciel, Teinte.pois, Teinte.lavande, Teinte.radis, Teinte.menthe];

// Une bande par personne : son assiette qui sort du bord, son nom et ce qu'on doit savoir d'elle ; au toucher, on le change.
class BandePersonne extends StatelessWidget {
  const BandePersonne({super.key, required this.identifier, required this.fond, required this.assiette, required this.nom, this.details = const [], this.mention, this.icone, required this.onTap});

  final String identifier, nom;
  // null : le beurre de l'app
  final Teinte? fond;
  // 148 de côté : un tiers reste hors de l'écran
  final Widget assiette;
  final List<String> details;
  // ce qu'il ne faut pas manquer : une allergie
  final String? mention;
  final IconData? icone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      identifier: identifier,
      button: true,
      enabled: onTap != null,
      label: [nom, ...details, ?mention].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: fond?.de(context) ?? theme.colorScheme.surface,
        child: InkWell(
          onTap: onTap,
          child: ClipRect(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 140),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned(left: -50, top: 0, bottom: 0, width: 148, child: OverflowBox(minHeight: 0, maxHeight: 148, child: assiette)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(114, 12, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            spacing: 3,
                            children: [Text(nom, textScaler: echelleTitre(context), style: theme.textTheme.headlineLarge), for (final d in details) Text(d, style: theme.textTheme.bodyLarge), if (mention != null) Mention(mention!)],
                          ),
                        ),
                        if (icone != null) Padding(padding: const EdgeInsets.only(left: 8), child: Icon(icone)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Ce que chaque personne évite, une bande chacune
class QuiEviteQuoi extends StatelessWidget {
  const QuiEviteQuoi({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, m) in s.membres.indexed)
          BandePersonne(
            key: ValueKey('evite-${repere(m['nom'])}'),
            identifier: 'evite-${repere(m['nom'])}',
            fond: fondsPersonnes[i % fondsPersonnes.length],
            assiette: AssietteMembre(m, largeur: 148),
            nom: m['nom'],
            icone: m['modifiable'] == true ? LucideIcons.pencil : null,
            details: _details(s, m, t),
            mention: _allergies(s, m, t),
            onTap: () => _ouvrir(context, s, m['id']),
          ),
      ],
    );
  }

  static List<String> _details(AppState s, Json m, AppLocalizations t) {
    final p = profilDe(m);
    final exclus = List<String>.from(preferencesDe(m)['exclus']);
    return [
      majuscule([s.referentiel.regimes[p['regime']]?.resume ?? '${p['regime']}', if (p['sans_porc'] == true) t.resumeSansPorc].join(', ')),
      if (exclus.isNotEmpty) t.qNeMangePas(exclus.join(', ')),
      if ((p['allergenes'] as List).isEmpty) t.qAucuneAllergie,
    ];
  }

  static String? _allergies(AppState s, Json m, AppLocalizations t) {
    final allergies = [for (final a in profilDe(m)['allergenes'] as List) s.referentiel.allergene('$a')];
    return allergies.isEmpty ? null : t.resumeAllergies(allergies.join(', '));
  }

  static void _ouvrir(BuildContext context, AppState s, String id) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: _CeQuEvite(id))));
}

// Le régime, les allergies et les refus d'une seule personne ; chaque réponse s'enregistre aussitôt
class _CeQuEvite extends StatelessWidget {
  const _CeQuEvite(this.id);

  final String id;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.membre(id);
    if (m == null) return const Scaffold();
    final t = context.t;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: EnteteAssiette(
              membre: m,
              fond: fondsPersonnes[s.membres.indexWhere((x) => x['id'] == id) % fondsPersonnes.length],
              titre: id == s.me?['membre']?['id'] ? t.qTuEvitesQuoi : t.qEviteQuoi(m['nom']),
              retour: true,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            sliver: SliverToBoxAdapter(child: RegimeAllergies(m)),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Semantics(identifier: 'evite-ok', child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(t.qCestNote))),
        ),
      ),
    );
  }
}

// L'en-tête d'une page sur une personne : sa couleur, son assiette qui sort du coin, une phrase en grand
class EnteteAssiette extends StatelessWidget {
  const EnteteAssiette({super.key, required this.membre, required this.fond, required this.titre, this.texte, this.retour = false, this.enTete});

  final Json membre;
  final Teinte fond;
  final String titre;
  final String? texte;
  final bool retour;
  // à la place de la flèche
  final Widget? enTete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: fond.de(context),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned(right: -58, top: -34, child: AssietteMembre(membre, largeur: 216)),
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: retour ? const BackButton() : Padding(padding: const EdgeInsets.only(left: 16), child: enTete ?? const SizedBox(height: 48)))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // la phrase garde la gauche tant qu'elle longe l'assiette
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 178, minHeight: 104),
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            heightFactor: 1,
                            child: Semantics(container: true, header: true, child: Text(titre, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1), style: theme.textTheme.displaySmall)),
                          ),
                        ),
                        if (texte != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(texte!, style: theme.textTheme.bodyLarge)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
