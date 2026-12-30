import '../core/api.dart';
import '../core/state.dart';
import '../l10n/l10n.dart';

// Une personne allergique devant une recette : ce que la recette contient pour elle, et les ingrédients dont on ne sait rien.
typedef Allergie = ({String nom, List<String> codes, List<String> presents, List<String> inconnus});

// Les allergies du foyer face à cette recette ; vide quand personne n'est allergique ou que le serveur ne sait pas étiqueter.
List<Allergie> allergiesDuFoyer(AppState s, Json? r) {
  final e = r?['etiquettes'] as Json?;
  if (e == null) return const [];
  final contenus = List<String>.from(e['allergenes'] ?? const []);
  final inconnus = List<String>.from(e['inconnus'] ?? const []);
  return [
    for (final m in s.membres)
      if (List<String>.from(m['profil']?['allergenes'] ?? const []) case final codes when codes.isNotEmpty)
        (nom: m['nom'] as String, codes: codes, presents: [for (final a in contenus) if (codes.contains(a)) a], inconnus: inconnus),
  ];
}

// Ce qui, dans cet ingrédient, est interdit à quelqu'un du foyer
List<String> allergenesEvites(AppState s, String ingredient) {
  final evites = {for (final m in s.membres) ...List<String>.from(m['profil']?['allergenes'] ?? const [])};
  return [for (final a in List<String>.from(s.articles[ingredient]?['allergenes'] ?? const [])) if (evites.contains(a)) a];
}

// « Lina », « Lina et Sam », « Lina, Sam et Camille »
String enumerer(List<String> noms) => noms.length < 2 ? noms.join() : traduction.recEtJoint(noms.sublist(0, noms.length - 1).join(', '), noms.last);

String nommer(AppState s, List<String> codes) => codes.map(s.referentiel.allergene).join(', ');

// « arachides, pas pour Lina » : une mention par groupe de personnes qui évitent la même chose
List<String> mentionsAllergie(AppState s, Json r) {
  final groupes = <String, List<String>>{};
  for (final a in allergiesDuFoyer(s, r)) {
    if (a.presents.isNotEmpty) (groupes[nommer(s, a.presents)] ??= []).add(a.nom);
  }
  return [for (final MapEntry(:key, :value) in groupes.entries) traduction.recPasPour(key, enumerer(value))];
}

// Ce qu'on sait dire à une personne que la recette ne contredit pas : jamais « sans arachides », seulement ce que montrent les ingrédients.
String constatAllergie(Allergie a) => a.inconnus.isNotEmpty
    ? traduction.recAVerifierPour(a.nom, a.inconnus.join(', '))
    : traduction.recAucunDansIngredients(a.nom, a.codes.map(traduction.recAucunAllergeneNomme).join(', '));

// « Lina préfère éviter courgettes : courgette », phrases du serveur : à lire avant de choisir le plat
List<String> aEviter(Json r) => List<String>.from(r['a_eviter'] ?? const []);
