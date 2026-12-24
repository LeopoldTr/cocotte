import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'profil.dart';

// repas[(jour − 1) × 2 + soir] : "maison", "emporter", ou null quand la personne n'est pas concernée (cantine, restaurant…)
final prereglages = <String, List<String?>>{
  'midi-soir': [for (var i = 0; i < 14; i++) i < 10 ? 'maison' : null],
  'soir': [for (var i = 0; i < 14; i++) i < 10 && i.isOdd ? 'maison' : null],
  'tous': List.filled(14, 'maison'),
};

String libellePrereglage(BuildContext context, String cle) => switch (cle) {
  'midi-soir' => context.t.presetMidiSoir,
  'soir' => context.t.presetSoir,
  _ => context.t.presetTous,
};

// les valeurs par défaut du serveur complètent un profil venu d'un cache plus ancien
Json profilDe(Json m) => {
  'part': 1,
  'regime': 'omnivore',
  'sans_porc': false,
  'allergenes': const <String>[],
  'repas': prereglages['midi-soir'],
  'micro_ondes': true,
  ...?m['profil'] as Json?,
};

Json preferencesDe(Json m) => {'exclus': const <String>[], 'a_eviter': const <String>[], 'aime': const <String>[], 'notes': '', ...?m['preferences'] as Json?};

// sans les jours off du foyer (1 lundi … 7 dimanche), où personne n'est servi
int repasParSemaine(Json m, [List<int> off = const []]) => [
  for (final (i, r) in (profilDe(m)['repas'] as List).indexed)
    if (r != null && !off.contains(i ~/ 2 + 1)) r,
].length;

// l'objectif de la semaine, calculé comme le serveur : une portion par repas, une demi-portion pour un enfant
int portionsParSemaine(List<Json> membres, [List<int> off = const []]) =>
    max(1, membres.fold<num>(0, (n, m) => n + repasParSemaine(m, off) * (profilDe(m)['part'] as num)).round());

// insécables où la typographie les veut (avant « · » et « : », entre le nombre et son nom) ; ailleurs on coupe entre les mots, même en très grand texte
String resume(Json m, Referentiel ref) {
  final t = traduction;
  final p = profilDe(m);
  final allergies = [for (final a in p['allergenes'] as List) ref.allergene('$a')];
  return [
    (p['part'] as num) < 1 ? t.enfant : t.adulte,
    ref.regimes[p['regime']]?.resume ?? '${p['regime']}',
    if (p['sans_porc'] == true) t.resumeSansPorc,
    if (allergies.isNotEmpty) t.resumeAllergies(allergies.join(', ')),
    t.resumeRepas(repasParSemaine(m)),
  ].join('\u00a0· ');
}

void ouvrirProfil(BuildContext context, String id) {
  final s = AppScope.of(context);
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: ProfilPage(id))));
}

// Une personne du foyer sans téléphone : un enfant, ou un adulte qui rejoindra plus tard.
Future<Json?> ajouterPersonne(BuildContext context) async {
  final s = AppScope.of(context);
  final choix = await Navigator.of(context).push<(String, num)>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _NouvellePersonne()));
  if (choix == null || !context.mounted) return null;
  Json? m;
  await run(context, () async => m = await s.ajouterMembre(choix.$1, choix.$2));
  return m;
}

class _NouvellePersonne extends StatefulWidget {
  const _NouvellePersonne();

  @override
  State<_NouvellePersonne> createState() => _NouvellePersonneState();
}

class _NouvellePersonneState extends State<_NouvellePersonne> {
  final nom = TextEditingController();
  num part = 1;
  String? erreur;

  @override
  void dispose() {
    nom.dispose();
    super.dispose();
  }

  void _valider() {
    final v = nom.text.trim();
    if (v.isEmpty) return setState(() => erreur = context.t.personneIndiquePrenom);
    Navigator.pop(context, (v, part));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PageQuestion(
      titre: t.foyQuiEnPlus,
      fond: Teinte.radis,
      cocotte: Assiette(liseret: Email.framboise, largeur: 210, enfant: part < 1),
      enfants: [
        GrandChamp(
          controller: nom,
          label: t.prenom,
          id: 'champ-prenom',
          erreur: erreur,
          indice: t.prenom,
          majuscules: TextCapitalization.words,
          onChanged: (_) => erreur == null ? null : setState(() => erreur = null),
          onSubmitted: (_) => _valider(),
        ),
        const SizedBox(height: 12),
        ChoixPart(part, onChoisir: (v) => setState(() => part = v)),
      ],
      action: Semantics(identifier: 'personne-ajouter', child: FilledButton(onPressed: _valider, child: Text(t.ajouter))),
    );
  }
}

// Une part entière, ou une demi-part pour un enfant.
class ChoixPart extends StatelessWidget {
  const ChoixPart(this.part, {super.key, required this.onChoisir});

  final num part;
  final ValueChanged<num>? onChoisir;

  @override
  Widget build(BuildContext context) => ChoixMots<bool>(
    [(valeur: false, texte: context.t.foyAdulte, id: 'part-adulte', lu: null), (valeur: true, texte: context.t.foyEnfant, id: 'part-enfant', lu: null)],
    choisis: {part < 1},
    onChoisir: onChoisir == null ? null : (enfant) => onChoisir!(enfant ? .5 : 1),
  );
}

// Une ligne par personne : son résumé, son profil au toucher, et « Retirer » seulement quand le serveur le permet.
class PersonneTile extends StatelessWidget {
  const PersonneTile(this.m, {super.key});

  final Json m;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final moi = m['id'] == s.me?['membre']?['id'];
    return ListTile(
      leading: Icon((profilDe(m)['part'] as num) < 1 ? LucideIcons.baby : LucideIcons.user),
      title: Text(moi ? context.t.moiSuffixe(m['nom']) : m['nom']),
      subtitle: Text(resume(m, s.referentiel)),
      onTap: () => ouvrirProfil(context, m['id']),
      trailing: moi || m['retirable'] != true
          ? const Icon(LucideIcons.chevronRight)
          : BoutonRetirer(m),
    );
  }
}

// « Retirer » quelqu'un du foyer, après confirmation ; seulement quand le serveur le permet.
Future<void> _retirer(BuildContext context, Json m, [VoidCallback? apres]) async {
  final s = AppScope.of(context);
  final t = context.t;
  final ok = await confirmer(context, titre: t.personneRetirerTitre(m['nom']), texte: m['telephone'] == true ? t.personneRetirerTexteTel : t.personneRetirerTexte, action: t.retirer);
  if (!ok || !context.mounted) return;
  await run(context, () => s.retirerMembre(m['id']));
  if (s.membre(m['id']) == null) apres?.call();
}

class BoutonRetirer extends StatelessWidget {
  const BoutonRetirer(this.m, {super.key});

  final Json m;

  @override
  Widget build(BuildContext context) => IconButton(tooltip: context.t.personneRetirerDuFoyer(m['nom']), icon: const Icon(LucideIcons.userMinus), onPressed: () => _retirer(context, m));
}

// Au bas de son profil, qui se ferme une fois la personne retirée.
class LienRetirer extends StatelessWidget {
  const LienRetirer(this.m, {super.key, required this.apres});

  final Json m;
  final VoidCallback apres;

  @override
  Widget build(BuildContext context) => LienSouligne(context.t.personneRetirerDuFoyer(m['nom']), id: 'personne-retirer', onTap: () => _retirer(context, m, apres));
}
