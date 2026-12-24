import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'invite_sejour.dart';
import 'membres.dart';

// Une assiette par personne de la maison, toutes à table ; un toucher la laisse à la maison. Puis les invités.
class QuiVient extends StatelessWidget {
  const QuiVient({super.key, required this.restent, required this.invites, required this.onChange});

  final Set<String> restent;
  final List<Json> invites;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final moi = s.me!['membre']['id'];
    final partants = [for (final m in s.membres) if (!restent.contains(m['id'])) m, ...invites];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(t.sejQui, style: theme.textTheme.headlineSmall)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 12,
          children: [
            for (final m in s.membres)
              _Place(
                id: 'vient-${repere('${m['nom']}')}',
                nom: '${m['nom']}',
                detail: m['id'] == moi ? t.sejToi : (restent.contains(m['id']) ? t.sejReste : t.sejVient),
                vient: !restent.contains(m['id']),
                assiette: AssietteMembre(m, largeur: _Place.largeur),
                // celui qui prévoit part toujours
                onTap: m['id'] == moi
                    ? null
                    : () {
                        if (!restent.remove(m['id'])) restent.add(m['id'] as String);
                        onChange();
                      },
              ),
            for (final (i, g) in invites.indexed)
              _Place(
                id: 'invite-${repere('${g['nom']}')}',
                nom: '${g['nom']}',
                detail: t.sejInviteEst,
                vient: true,
                assiette: Assiette(liseret: Email.values[(s.membres.length + i) % Email.values.length], largeur: _Place.largeur),
                onTap: () {
                  invites.removeAt(i);
                  onChange();
                },
              ),
            _Place(
              id: 'ajouter-invite',
              nom: t.sejInvite,
              lu: t.sejAjouterInvite,
              assiette: const Assiette.libre(largeur: _Place.largeur),
              onTap: () async {
                // sinon le clavier du lieu revient avec la page et cache les allergies
                FocusManager.instance.primaryFocus?.unfocus();
                final g = await demanderInvite(context);
                if (g == null) return;
                invites.add(g);
                onChange();
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        // une allergie s'écrit toujours en toutes lettres
        for (final m in partants)
          if (List<String>.from(profilDe(m)['allergenes'] as List) case final a when a.isNotEmpty)
            Text(t.sejAllergies('${m['nom']}', a.map(s.referentiel.allergene).join(', ')), style: theme.textTheme.titleMedium),
        Text(t.sejSuivent, style: theme.textTheme.bodyLarge),
      ],
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({required this.id, required this.nom, this.detail, this.lu, this.vient, required this.assiette, required this.onTap});

  static const largeur = 74.0;

  final String id, nom;
  final String? detail, lu;
  // null : la place libre ; sinon une case à cocher
  final bool? vient;
  final Widget assiette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      key: ValueKey(id),
      identifier: id,
      label: lu ?? '$nom, $detail',
      checked: vient,
      button: vient == null,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: largeur, maxWidth: MediaQuery.textScalerOf(context).scale(largeur)),
          child: Column(
            children: [
              Opacity(opacity: vient == false ? .35 : 1, child: assiette),
              Text(nom, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge?.copyWith(fontSize: 18, decoration: vient == false ? TextDecoration.lineThrough : null)),
              if (detail != null) Text(detail!, textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
            ],
          ),
        ),
      ),
    );
  }
}

// Un foyer relié d'avant les séjours a ses propres fiches : à qui correspond chacune, à la maison.
class QuiEstQui extends StatelessWidget {
  const QuiEstQui({super.key, required this.maison, required this.sources, required this.onChange});

  final List<Json>? maison;
  final Map<String, String?> sources;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    if (maison == null) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(t.sejQuiEstQui, style: theme.textTheme.headlineSmall)),
        const SizedBox(height: 6),
        Text(t.sejQuiEstQuiAide, style: theme.textTheme.bodyLarge),
        for (final m in s.membres) ...[
          Padding(padding: const EdgeInsets.only(top: 14), child: Text('${m['nom']}', style: theme.textTheme.titleLarge)),
          ChoixMots<String?>(
            [
              for (final g in maison!) (valeur: g['id'] as String, texte: '${g['nom']}', id: 'est-${repere('${m['nom']}')}-${repere('${g['nom']}')}', lu: '${m['nom']} : ${g['nom']}'),
              (valeur: null, texte: t.sejPersonne, id: 'est-${repere('${m['nom']}')}-autre', lu: '${m['nom']} : ${t.sejPersonne}'),
            ],
            choisis: {sources[m['id']]},
            // une personne de la maison n'a qu'une fiche ici
            actif: (g) => g == null || g == sources[m['id']] || !sources.containsValue(g),
            onChoisir: (g) {
              sources[m['id'] as String] = g;
              onChange();
            },
          ),
        ],
      ],
    );
  }
}
