import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'state.dart';
import 'theme.dart';

// La forme fétiche : une cocotte émaillée à deux anses, vue de dessus. Ouverte, elle montre une photo ronde, des ingrédients dessinés
// ou rien ; couvercle posé, le plat est mangé ou fini. Décorative : le nom du plat est toujours écrit à côté, comme ses allergènes.
class Cocotte extends StatelessWidget {
  // contenu : ce qu'on voit dedans, coupé en rond ; absent, l'intérieur crème
  const Cocotte({super.key, required this.email, required this.largeur, this.contenu, this.angle = -18}) : fermee = false;

  const Cocotte.fermee({super.key, required this.email, required this.largeur, this.angle = -18}) : fermee = true, contenu = null;

  final Email email;
  // anses comprises ; la hauteur suit
  final double largeur;
  final Widget? contenu;
  final bool fermee;
  // l'inclinaison des anses, en degrés
  final double angle;

  static double hauteur(double largeur) => largeur * 220 / 270;

  // le rond du contenu, dans les 270 × 220 du dessin
  static const _centre = Offset(135, 110);
  static const _rayon = 86.0;

  @override
  Widget build(BuildContext context) {
    final e = largeur / 270;
    return ExcludeSemantics(
      child: SizedBox(
        width: largeur,
        height: hauteur(largeur),
        child: CustomPaint(
          painter: _Corps(email, angle),
          foregroundPainter: fermee ? _Couvercle(email) : const _Relief(),
          child: contenu == null || fermee
              ? null
              : Stack(
                  children: [
                    Positioned(
                      left: (_centre.dx - _rayon) * e,
                      top: (_centre.dy - _rayon) * e,
                      width: _rayon * 2 * e,
                      height: _rayon * 2 * e,
                      child: ClipOval(child: contenu),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// La cocotte d'une recette, dans ses couleurs : la photo quand l'API en a une, sinon ses ingrédients dessinés, sinon vide.
class CocotteRecette extends StatelessWidget {
  const CocotteRecette(this.id, {super.key, required this.largeur, this.fermee = false, this.angle = -18});

  final String id;
  final double largeur;
  final bool fermee;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final email = couleursDe(id).email;
    if (fermee) return Cocotte.fermee(email: email, largeur: largeur, angle: angle);
    return Cocotte(email: email, largeur: largeur, angle: angle, contenu: ContenuRecette(id));
  }
}

// Le plat seul, sans son récipient : la photo quand l'API en a une, sinon ses ingrédients dessinés.
class ContenuRecette extends StatelessWidget {
  const ContenuRecette(this.id, {super.key});

  final String id;

  // le côté de la petite photo, en pixels
  static const _petite = 320;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final recette = s.recette(id);
    final dessins = IngredientsDessines(ingredientsPrincipaux(s, recette));
    // l'API dit quand une recette n'a pas de photo ; un plat du menu sorti de la bibliothèque, on essaie
    if (recette != null && recette['photo'] != true) return dessins;
    final densite = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (_, c) => Image.network(
        '${s.api.base}/photos/$id${c.maxWidth * densite <= _petite ? '-petite' : ''}.webp',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => dessins,
        frameBuilder: (_, image, frame, synchrone) => synchrone || frame != null ? image : dessins,
      ),
    );
  }
}

// La cocotte d'une recette en grand, posée sur le fond de la recette : l'en-tête d'une fiche ou d'une carte.
class FondRecette extends StatelessWidget {
  const FondRecette(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: couleursDe(id).fond.de(context),
    child: LayoutBuilder(
      builder: (_, c) => Center(child: CocotteRecette(id, largeur: min(c.maxWidth * .9, c.maxHeight * .92 * 270 / 220))),
    ),
  );
}

// Les quatre ingrédients les plus lourds qui ont un dessin : ils viennent de la recette, donc rien d'absent ne se voit.
List<String> ingredientsPrincipaux(AppState s, Json? recette) {
  num poids(Json l) => (l['qte'] as num? ?? 0) * (l['unite'] == 'piece' ? (s.articles[l['nom']]?['poids_piece'] as num? ?? 100) : 1);
  final lignes = [
    for (final l in List<Json>.from(recette?['ingredients'] ?? const []))
      if (s.icones.containsKey(l['nom'])) l,
  ]..sort((a, b) => poids(b).compareTo(poids(a)));
  return {for (final l in lignes) s.icones[l['nom']]!}.take(4).toList();
}

// Le dessin d'un ingrédient par le nom de son fichier : celui de l'app, sinon celui de l'API ; repli quand il manque partout.
class DessinIngredient extends StatelessWidget {
  const DessinIngredient(this.icone, {super.key, this.taille, this.repli = const SizedBox()});

  final String icone;
  final double? taille;
  final Widget repli;

  @override
  Widget build(BuildContext context) {
    // l'accueil n'a pas encore de foyer, donc pas d'API : il ne montre que des dessins de l'app
    final base = context.getInheritedWidgetOfExactType<AppScope>()?.notifier?.api.base;
    return Image.asset(
      'assets/food-icons/$icone.webp',
      width: taille,
      height: taille,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => base == null ? repli : Image.network('$base/icones/$icone.webp', width: taille, height: taille, excludeFromSemantics: true, errorBuilder: (_, _, _) => repli),
    );
  }
}

// Le plus gros au centre, les autres autour ; ils se répètent pour que la cocotte ait l'air pleine.
class IngredientsDessines extends StatelessWidget {
  const IngredientsDessines(this.icones, {super.key});

  final List<String> icones;

  // (gauche, haut, côté) en part du rond, du fond vers le devant
  static const _places = [(-.08, -.05, .58), (.43, -.09, .62), (.55, .42, .54), (-.09, .45, .55)];
  static const _milieu = (.21, .31, .60);

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: creme,
    child: icones.isEmpty
        ? const SizedBox.expand()
        : LayoutBuilder(
            builder: (_, c) {
              final d = c.maxWidth;
              final autour = icones.length == 1 ? icones : icones.sublist(1);
              Widget dessin(String icone, (double, double, double) p) => Positioned(
                left: p.$1 * d,
                top: p.$2 * d,
                child: DessinIngredient(icone, taille: p.$3 * d),
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, p) in _places.indexed) dessin(autour[i % autour.length], p),
                  dessin(icones.first, _milieu),
                ],
              );
            },
          ),
  );
}

// Les peintres travaillent dans le repère des maquettes : 270 × 220, le centre de la cocotte en (135, 110).
abstract class _Peintre extends CustomPainter {
  const _Peintre();

  static const c = Cocotte._centre;

  void dessiner(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 270);
    dessiner(canvas);
    canvas.restore();
  }

  Paint trait(Color couleur, double epaisseur) => Paint()
    ..color = couleur
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = epaisseur;

  // le reflet suit l'émail, en haut à gauche
  void refletSur(Canvas canvas, double rayon, double opacite, double epaisseur) =>
      canvas.drawArc(Rect.fromCircle(center: c, radius: rayon), 190 * pi / 180, 50 * pi / 180, false, trait(reflet.withValues(alpha: opacite), epaisseur));
}

class _Corps extends _Peintre {
  const _Corps(this.email, this.angle);

  final Email email;
  final double angle;

  void _anses(Canvas canvas, Color couleur, double epaisseur) {
    canvas.save();
    canvas.translate(_Peintre.c.dx, _Peintre.c.dy);
    canvas.rotate(angle * pi / 180);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-124, -28, 248, 56), Arrondi.grand.topLeft), trait(couleur, epaisseur));
    canvas.restore();
  }

  @override
  void dessiner(Canvas canvas) {
    const c = _Peintre.c;
    // un seul calque : les anses et le rond se superposent sans noircir l'ombre
    canvas.saveLayer(null, Paint()..color = encre.withValues(alpha: .2));
    canvas.translate(5, 9);
    _anses(canvas, encre, 15);
    canvas.drawCircle(c, 100, Paint()..color = encre);
    canvas.restore();
    _anses(canvas, email.bord, 15);
    _anses(canvas, email.couleur, 10);
    canvas.drawCircle(c, 100, Paint()..color = email.bord);
    canvas.drawCircle(c, 97, Paint()..color = email.couleur);
    canvas.drawCircle(c, 89, Paint()..color = email.bord);
    canvas.drawCircle(c, 86, Paint()..color = creme);
  }

  @override
  bool shouldRepaint(_Corps old) => old.email != email || old.angle != angle;
}

// Par-dessus le contenu : l'ombre du bord et le reflet
class _Relief extends _Peintre {
  const _Relief();

  @override
  void dessiner(Canvas canvas) {
    const c = _Peintre.c;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 86)));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: c, radius: 92))
        ..addOval(Rect.fromCircle(center: c + const Offset(5, 6), radius: 87)),
      Paint()..color = encre.withValues(alpha: .34),
    );
    canvas.restore();
    refletSur(canvas, 93, .6, 4);
  }

  @override
  bool shouldRepaint(_Relief old) => false;
}

class _Couvercle extends _Peintre {
  const _Couvercle(this.email);

  final Email email;

  @override
  void dessiner(Canvas canvas) {
    const c = _Peintre.c;
    canvas.drawCircle(c, 97, Paint()..color = email.couleur);
    canvas.drawCircle(c, 84, trait(email.bord, 3));
    canvas.drawCircle(c, 56, trait(email.bord, 3));
    canvas.drawCircle(c + const Offset(4, 7), 21, Paint()..color = email.bord);
    canvas.drawCircle(c, 20, Paint()..color = boutonCouvercle);
    refletSur(canvas, 74, .55, 7);
  }

  @override
  bool shouldRepaint(_Couvercle old) => old.email != email;
}
