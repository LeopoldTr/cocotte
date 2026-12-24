import 'package:material_ui/material_ui.dart';

// Pictogrammes gouache (data/style/pictogramme.txt) pour ce qui informe : en-têtes, équipements, façons de faire ses courses.
// Les boutons, les onglets et les petits statuts prennent un glyphe Lucide.
enum Picto {
  airfryer('airfryer'),
  autocuiseur('autocuiseur'),
  blender('blender'),
  boite('boite'),
  cadenas('cadenas'),
  compte('compte'),
  courses('courses'),
  cuiseurVapeur('cuiseur-vapeur'),
  drive('drive'),
  four('four'),
  historique('historique'),
  inviter('inviter'),
  marche('marche'),
  microOndes('micro-ondes'),
  mijoteuse('mijoteuse'),
  mixeur('mixeur'),
  plancha('plancha'),
  rappel('rappel'),
  recettes('recettes'),
  robotCuiseur('robot-cuiseur'),
  robotPatissier('robot-patissier'),
  supermarche('supermarche'),
  toque('toque');

  const Picto(this.fichier);
  final String fichier;
}

// décoratif : le texte voisin dit déjà ce que montre le pictogramme
class PictoImage extends StatelessWidget {
  const PictoImage(this.picto, {super.key, this.taille = 24});

  final Picto picto;
  final double taille;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/pictos/${picto.fichier}.webp', width: taille, height: taille, excludeFromSemantics: true, filterQuality: FilterQuality.medium);
}
