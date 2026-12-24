import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// Quelqu'un qui n'est pas de la maison : son prénom, et ce qu'il ne peut pas manger. Rend { nom, profil }.
Future<Json?> demanderInvite(BuildContext context) {
  final s = AppScope.of(context);
  return Navigator.of(context).push<Json>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AppScope(state: s, child: const _Invite())));
}

class _Invite extends StatefulWidget {
  const _Invite();

  @override
  State<_Invite> createState() => _InviteState();
}

class _InviteState extends State<_Invite> {
  final nom = TextEditingController();
  num part = 1;
  String regime = 'omnivore';
  bool sansPorc = false;
  final Set<String> allergies = {};
  String? erreur;

  @override
  void dispose() {
    nom.dispose();
    super.dispose();
  }

  void _ajouter() {
    if (nom.text.trim().isEmpty) return setState(() => erreur = context.t.personneIndiquePrenom);
    Navigator.pop(context, <String, dynamic>{
      'nom': nom.text.trim(),
      'profil': {'part': part, 'regime': regime, 'sans_porc': sansPorc, 'allergenes': [...allergies]},
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final ref = AppScope.of(context).referentiel;
    Widget titre(String texte) => Padding(padding: const EdgeInsets.only(top: 24, bottom: 4), child: Semantics(header: true, child: Text(texte, style: theme.textTheme.headlineSmall)));
    return PageQuestion(
      titre: t.sejInviteTitre,
      fond: Teinte.pois,
      cocotte: const Cocotte.fermee(email: Email.prune, largeur: 210, angle: -30),
      enfants: [
        GrandChamp(controller: nom, label: t.prenom, id: 'champ-invite', erreur: erreur, indice: t.prenom, majuscules: TextCapitalization.words, onChanged: (_) => erreur == null ? null : setState(() => erreur = null)),
        const SizedBox(height: 8),
        ChoixMots<num>([(valeur: 1, texte: majuscule(t.foyAdulte), id: 'invite-adulte', lu: null), (valeur: .5, texte: t.enfant, id: 'invite-enfant', lu: null)], choisis: {part}, onChoisir: (v) => setState(() => part = v)),
        if (ref.allergenes.isNotEmpty) ...[
          titre(t.sejInviteAllergies),
          Text(t.sejInviteAide, style: theme.textTheme.bodyLarge),
          ChoixMots<String>(
            [for (final MapEntry(:key, :value) in ref.allergenes.entries) (valeur: key, texte: value, id: 'invite-allergie-$key', lu: null)],
            choisis: allergies,
            plusieurs: true,
            onChoisir: (a) => setState(() => allergies.contains(a) ? allergies.remove(a) : allergies.add(a)),
          ),
        ],
        titre(t.champRegime),
        ChoixMots<String>([for (final MapEntry(:key, value: r) in ref.regimes.entries) (valeur: key, texte: r.court, id: 'invite-regime-$key', lu: null)], choisis: {regime}, onChoisir: (r) => setState(() => regime = r)),
        ChoixMots<bool>([(valeur: true, texte: majuscule(t.foySansPorc), id: 'invite-sans-porc', lu: null)], choisis: {if (sansPorc) true}, plusieurs: true, onChoisir: (_) => setState(() => sansPorc = !sansPorc)),
      ],
      action: Semantics(identifier: 'invite-ajouter', child: FilledButton(onPressed: _ajouter, child: Text(t.ajouter))),
    );
  }
}
