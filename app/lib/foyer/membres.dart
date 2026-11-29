import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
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
  final nom = TextEditingController();
  num part = 1;
  String? erreur;
  final choix = await showDialog<(String, num)>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void valider() {
          if (nom.text.trim().isEmpty) {
            setState(() => erreur = context.t.personneIndiquePrenom);
          } else {
            Navigator.pop(context, (nom.text.trim(), part));
          }
        }

        return AlertDialog(
          title: Text(context.t.foyerAjouterPersonne),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                identifier: 'champ-prenom',
                child: TextField(
                controller: nom,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => erreur = null),
                onSubmitted: (_) => valider(),
                decoration: InputDecoration(labelText: context.t.prenom, errorText: erreur),
              ),
              ),
              const SizedBox(height: 8),
              // des boutons radio : dans la boîte étroite et en grand texte, deux segments coupaient « Adulte ou ado »
              RadioGroup<num>(
                groupValue: part,
                onChanged: (v) => setState(() => part = v!),
                child: Column(
                  children: [
                    Semantics(identifier: 'part-adulte', child: RadioListTile<num>(value: 1, title: Text(context.t.adulteOuAdo), contentPadding: EdgeInsets.zero)),
                    Semantics(identifier: 'part-enfant', child: RadioListTile<num>(value: 0.5, title: Text(context.t.enfant), contentPadding: EdgeInsets.zero)),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t.annuler)),
            Semantics(identifier: 'personne-ajouter', child: FilledButton(onPressed: valider, child: Text(context.t.ajouter))),
          ],
        );
      },
    ),
  );
  if (choix == null || !context.mounted) return null;
  Json? m;
  await run(context, () async => m = await s.ajouterMembre(choix.$1, choix.$2));
  return m;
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
class BoutonRetirer extends StatelessWidget {
  const BoutonRetirer(this.m, {super.key, this.apres});

  final Json m;
  // la page de profil se ferme une fois la personne retirée
  final VoidCallback? apres;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.t.personneRetirerDuFoyer(m['nom']),
    icon: const Icon(LucideIcons.userMinus),
    onPressed: () async {
      final s = AppScope.of(context);
      final ok = await confirmer(
        context,
        titre: context.t.personneRetirerTitre(m['nom']),
        texte: m['telephone'] == true ? context.t.personneRetirerTexteTel : context.t.personneRetirerTexte,
        action: context.t.retirer,
      );
      if (!ok || !context.mounted) return;
      await run(context, () => s.retirerMembre(m['id']));
      if (s.membre(m['id']) == null) apres?.call();
    },
  );
}
