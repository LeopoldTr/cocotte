import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'cocotte.dart';
import 'state.dart';
import 'theme.dart';

// Une personne, une assiette vue de dessus : l'aile claire, un liseré à sa couleur, son plat au milieu ; un enfant a une petite portion.
class Assiette extends StatelessWidget {
  const Assiette({super.key, required this.liseret, required this.largeur, this.contenu, this.enfant = false}) : _plus = false;

  // la place libre, en pointillés, avec un plus
  const Assiette.libre({super.key, required this.largeur}) : liseret = null, contenu = null, enfant = false, _plus = true;

  // une place que personne n'occupe : les pointillés seuls
  const Assiette.vide({super.key, required this.largeur}) : liseret = null, contenu = null, enfant = false, _plus = false;

  final Email? liseret;
  final double largeur;
  final Widget? contenu;
  final bool enfant;
  final bool _plus;

  @override
  Widget build(BuildContext context) {
    final part = largeur * (enfant ? .44 : .62);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: largeur,
        child: CustomPaint(
          painter: liseret == null ? _PlaceLibre(Theme.of(context).colorScheme.onSurface, plus: _plus) : _Porcelaine(liseret!),
          child: contenu == null ? null : Center(child: ClipOval(child: SizedBox.square(dimension: part, child: contenu))),
        ),
      ),
    );
  }
}

// L'assiette d'une personne du foyer, dans la couleur de sa place à table.
class AssietteMembre extends StatelessWidget {
  const AssietteMembre(this.membre, {super.key, required this.largeur});

  final Json membre;
  final double largeur;

  static const _liserets = [Email.cobalt, Email.sapin, Email.framboise, Email.prune, Email.rose];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final place = max(0, s.membres.indexWhere((m) => m['id'] == membre['id']));
    final plat = platPour(s, membre, place);
    return Assiette(
      liseret: _liserets[place % _liserets.length],
      largeur: largeur,
      enfant: (membre['profil']?['part'] as num? ?? 1) < 1,
      contenu: plat == null ? _legumesDe(membre, place) : ContenuRecette(plat),
    );
  }
}

// Sans plat sûr (un foyer tout neuf), des légumes : ni allergène réglementaire ni viande, et rien de ce que la personne refuse.
Widget? _legumesDe(Json membre, int place) {
  const legumes = {'carrot': 'carott', 'tomato': 'tomat', 'spinach': 'épinard', 'red-bell-pepper': 'poivron', 'yellow-onion': 'oignon', 'sweet-potato': 'patate'};
  final exclus = [for (final x in List<String>.from(membre['preferences']?['exclus'] ?? const [])) x.toLowerCase()];
  final permis = [for (final MapEntry(key: dessin, value: mot) in legumes.entries) if (!exclus.any((x) => x.contains(mot))) dessin];
  if (permis.length < 3) return null;
  return IngredientsDessines([for (var i = 0; i < 3; i++) permis[(place * 2 + i) % permis.length]]);
}

// Un plat que la personne peut manger, au menu de la semaine de préférence : son assiette ne montre jamais ce qu'elle évite. null sans plat sûr.
String? platPour(AppState s, Json membre, int place) {
  final p = membre['profil'] as Json? ?? const {};
  final allergies = {...List<String>.from(p['allergenes'] ?? const [])};
  final exclus = [for (final x in List<String>.from(membre['preferences']?['exclus'] ?? const [])) x.toLowerCase()];
  bool convient(Json r) {
    final e = r['etiquettes'] as Json?;
    if (e == null) return false;
    final regime = switch (p['regime']) {
      'vegetarien' || 'pescetarien' => e['vegetarien'] == true || e['vegetalien'] == true,
      'vegetalien' => e['vegetalien'] == true,
      _ => true,
    };
    return regime &&
        (p['sans_porc'] != true || e['sans_porc'] == true) &&
        !List<String>.from(e['allergenes'] ?? const []).any(allergies.contains) &&
        (allergies.isEmpty || (e['inconnus'] as List? ?? const []).isEmpty) &&
        !List<Json>.from(r['ingredients'] ?? const []).any((l) => exclus.any('${l['nom']}'.toLowerCase().contains));
  }

  final auMenu = {for (final x in List<Json>.from(s.week?['menu']?['plats'] ?? const [])) x['id']};
  final possibles = s.recettes.where(convient).toList();
  final choix = possibles.where((r) => auMenu.contains(r['id'])).toList();
  final liste = choix.length > place ? choix : possibles;
  return liste.isEmpty ? null : liste[place % liste.length]['id'] as String;
}

class _Porcelaine extends CustomPainter {
  const _Porcelaine(this.liseret);

  final Email liseret;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    const c = Offset(100, 100);
    canvas.drawCircle(const Offset(105, 108), 92, Paint()..color = encre.withValues(alpha: .2));
    canvas.drawCircle(c, 96, Paint()..color = porcelaine);
    canvas.drawCircle(
      c,
      88,
      Paint()
        ..color = liseret.couleur
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    canvas.drawCircle(c, 71, Paint()..color = creuxAssiette);
  }

  @override
  bool shouldRepaint(_Porcelaine old) => old.liseret != liseret;
}

class _PlaceLibre extends CustomPainter {
  const _PlaceLibre(this.couleur, {required this.plus});

  final Color couleur;
  final bool plus;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    final trait = Paint()
      ..color = couleur
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = plus ? 5 : 14;
    final n = plus ? 20 : 12;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: const Offset(100, 100), radius: 92), i * 2 * pi / n, pi / n, false, trait);
    }
    if (!plus) return;
    trait.strokeWidth = 10;
    canvas.drawLine(const Offset(100, 70), const Offset(100, 130), trait);
    canvas.drawLine(const Offset(70, 100), const Offset(130, 100), trait);
  }

  @override
  bool shouldRepaint(_PlaceLibre old) => old.couleur != couleur || old.plus != plus;
}
