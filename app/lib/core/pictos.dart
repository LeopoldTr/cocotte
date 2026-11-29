import 'package:material_ui/material_ui.dart';

// Pictogrammes gouache (data/style/pictogramme.txt) pour ce qui informe : onglets, en-têtes, étiquettes, moments du repas.
// Les boutons d'action et les petits statuts gardent un glyphe Material arrondi.
enum Picto {
  airfryer('airfryer'),
  allergenes('allergenes'),
  autocuiseur('autocuiseur'),
  blender('blender'),
  boite('boite'),
  budget('budget'),
  cadenas('cadenas'),
  compte('compte'),
  congelateur('congelateur'),
  courses('courses'),
  cuiseurVapeur('cuiseur-vapeur'),
  cuisine('cuisine'),
  drive('drive'),
  etiquette('etiquette'),
  fibres('fibres'),
  four('four'),
  foyer('foyer'),
  frigo('frigo'),
  historique('historique'),
  inviter('inviter'),
  marche('marche'),
  microOndes('micro-ondes'),
  midi('midi'),
  mijoteuse('mijoteuse'),
  minuteur('minuteur'),
  mixeur('mixeur'),
  peuSale('peu-sale'),
  piment('piment'),
  placard('placard'),
  plancha('plancha'),
  proteines('proteines'),
  rappel('rappel'),
  recettes('recettes'),
  repas('repas'),
  robotCuiseur('robot-cuiseur'),
  robotPatissier('robot-patissier'),
  sansPorc('sans-porc'),
  semaine('semaine'),
  soir('soir'),
  supermarche('supermarche'),
  toque('toque'),
  vegetal('vegetal');

  const Picto(this.fichier);
  final String fichier;
}

// décoratif : le texte voisin dit déjà ce que montre le pictogramme
class PictoImage extends StatelessWidget {
  const PictoImage(this.picto, {super.key, this.taille = 24, this.estompe = false});

  final Picto picto;
  final double taille;
  // onglet non sélectionné : présent mais en retrait
  final bool estompe;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset('assets/pictos/${picto.fichier}.webp', width: taille, height: taille, excludeFromSemantics: true, filterQuality: FilterQuality.medium);
    return estompe ? Opacity(opacity: .55, child: image) : image;
  }
}

// Cocotte, la mascotte (data/style/mascotte.txt) : elle habite les états vides, les échecs et les fins de session.
enum Pose { bonjour, reflechit, cherche, bravo, oups, repos }

class Cocotte extends StatelessWidget {
  const Cocotte(this.pose, {super.key, this.taille = 96});

  final Pose pose;
  final double taille;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/mascotte/${pose.name}.webp', width: taille, height: taille, excludeFromSemantics: true, filterQuality: FilterQuality.medium);
}
