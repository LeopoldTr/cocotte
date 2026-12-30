import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'dessin_puis_texte.dart';
import 'cocotte.dart';
import 'theme.dart';

// Ce qu'on verse à une étape : « 450 g », « lentilles corail », et le dessin de l'ingrédient s'il existe (AppState.icones).
// Sans quantité connue, le nom seul.
typedef Dose = ({String quantite, String nom, String? icone});

// Jusqu'à trois doses, lues à 50 cm : posées dans la cocotte, vue en entier.
class CocotteDoses extends StatelessWidget {
  const CocotteDoses(this.doses, {super.key, required this.email, required this.largeur});

  final List<Dose> doses;
  final Email email;
  // anses comprises : plus large que l'écran, la cocotte déborde des deux côtés
  final double largeur;

  // au-delà, ou quand le texte est agrandi, on se penche : CocottePenchee
  static bool tiennent(BuildContext context, List<Dose> doses) => doses.length <= 3 && MediaQuery.textScalerOf(context).scale(10) <= 13;

  @override
  Widget build(BuildContext context) {
    // le carré inscrit dans le rond de la cocotte, un peu élargi : une ligne de texte n'en touche pas les coins
    final cote = largeur * 172 / 270;
    return Stack(
      alignment: Alignment.center,
      children: [
        Cocotte(email: email, largeur: largeur, angle: -12),
        SizedBox(
          width: cote * .82,
          height: cote * .84,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            // mesuré à 360 de large, réduit ensuite d'un bloc : une dose ne se coupe pas en deux
            child: SizedBox(width: 270, child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [for (final d in doses) _LigneDose(d, email: email, grande: true)])),
          ),
        ),
      ],
    );
  }
}

// On se penche sur la cocotte : son bord sort de l'écran, l'intérieur prend toute la largeur et la liste s'y lit de haut en bas.
class CocottePenchee extends StatelessWidget {
  const CocottePenchee(this.doses, {super.key, required this.email, required this.hauteur, required this.dessous});

  final List<Dose> doses;
  final Email email;
  // celle de l'écran : la liste se resserre pour que le texte y tienne
  final double hauteur;
  // le texte de l'étape, écrit dans la cocotte
  final Widget dessous;

  static const _ligne = 62.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final l = c.maxWidth, e = l / 360, haut = (_Bord.haut + _Bord.exterieur - _Bord.interieur + 16) * e;
      // le bord est rond : les premières lignes s'écartent de la courbe
      double retrait(int i) => max(24, l / 2 - sqrt(2 * _Bord.interieur * e * (22 + i * _ligne)) + 18);
      return CustomPaint(
        painter: _Bord(email),
        child: Padding(
          padding: EdgeInsets.only(top: haut, bottom: 16),
          child: DessinPuisTexte(
            hauteur: hauteur - haut - 16,
            // un texte agrandi l'est exprès : il ne se resserre pas
            mini: MediaQuery.textScalerOf(context).scale(10) <= 13 ? .7 : 1,
            dessin: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final (i, d) in doses.indexed) Padding(padding: EdgeInsets.fromLTRB(retrait(i), 0, 16, 8), child: _LigneDose(d, email: email, grande: false))],
              ),
            ),
            texte: dessous,
          ),
        ),
      );
    },
  );
}

class _LigneDose extends StatelessWidget {
  const _LigneDose(this.d, {required this.email, required this.grande});

  final Dose d;
  final Email email;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cote = grande ? 80.0 : 54.0;
    // l'intérieur de la cocotte reste clair, en sombre aussi : le texte y est à l'encre
    return MergeSemantics(
      child: Row(
        spacing: 14,
        children: [
          SizedBox.square(dimension: cote, child: d.icone == null ? Center(child: Cocotte(email: email, largeur: cote * .9)) : DessinIngredient(d.icone!)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: grande ? 5 : 2,
              children: [
                if (d.quantite.isNotEmpty) Text(d.quantite, textScaler: echelleTitre(context), style: (grande ? t.displayLarge : t.headlineLarge)?.copyWith(color: encre)),
                Text(d.nom, textScaler: echelleTitre(context), style: t.titleMedium?.copyWith(color: encre, fontSize: 20, height: 1.1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Le haut d'une cocotte plus large que l'écran, puis sa crème jusqu'en bas ; mesures pour 360 de large
class _Bord extends CustomPainter {
  const _Bord(this.email);

  final Email email;

  static const haut = 10.0, exterieur = 368.0, interieur = 316.0;

  @override
  void paint(Canvas canvas, Size size) {
    final e = size.width / 360;
    final centre = Offset(size.width / 2, (haut + exterieur) * e);
    canvas.clipRect(Offset.zero & size);
    void rond(double rayon, Color couleur) => canvas.drawCircle(centre, rayon * e, Paint()..color = couleur);
    rond(exterieur, email.bord);
    rond(exterieur - 8, email.couleur);
    rond(interieur + 10, email.bord);
    rond(interieur, creme);
    // l'ombre du bord, comme dans une cocotte vue de dessus
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: centre, radius: interieur * e)));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: centre, radius: (interieur + 20) * e))
        ..addOval(Rect.fromCircle(center: centre + Offset(8 * e, 12 * e), radius: interieur * e)),
      Paint()..color = encre.withValues(alpha: .3),
    );
    canvas.restore();
    canvas.drawRect(Rect.fromLTRB(0, centre.dy, size.width, size.height), Paint()..color = creme);
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: (exterieur - 22) * e),
      236 * pi / 180,
      9 * pi / 180,
      false,
      Paint()
        ..color = reflet.withValues(alpha: .6)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 11 * e,
    );
  }

  @override
  bool shouldRepaint(_Bord old) => old.email != email;
}
