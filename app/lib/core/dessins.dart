import 'package:material_ui/material_ui.dart';

// Les quatre onglets, dessinés pour Cocotte : une marmite, un cabas, un livre à la cuillère, une maison dont le toit est un couvercle.
enum Onglet { semaine, courses, recettes, foyer }

// Dessins dans un carré de 28, trait de 2,4 ; plein, les détails se creusent dans la couleur de la barre.
class DessinOnglet extends CustomPainter {
  const DessinOnglet(this.onglet, this.plein, this.couleur, this.fond);

  final Onglet onglet;
  final bool plein;
  final Color couleur, fond;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28);
    Paint trait(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void forme(Path p) {
      if (plein) canvas.drawPath(p, Paint()..color = couleur);
      canvas.drawPath(p, trait(couleur));
    }

    void ligne(double x1, double y1, double x2, double y2, {bool creux = false}) => canvas.drawLine(Offset(x1, y1), Offset(x2, y2), trait(creux && plein ? fond : couleur));
    void detail(Path p, {bool rempli = false}) {
      if (rempli && plein) canvas.drawPath(p, Paint()..color = fond);
      canvas.drawPath(p, trait(plein ? fond : couleur));
    }

    const r4 = Radius.circular(4);
    switch (onglet) {
      case Onglet.semaine:
        forme(Path()..addRRect(RRect.fromLTRBAndCorners(5, 13, 23, 24, bottomLeft: r4, bottomRight: r4)));
        forme(Path()..moveTo(5, 13)..cubicTo(5, 9, 9, 6.5, 14, 6.5)..cubicTo(19, 6.5, 23, 9, 23, 13)..close());
        ligne(12, 4, 16, 4);
        ligne(2, 16, 5, 16);
        ligne(23, 16, 26, 16);
        ligne(5, 13, 23, 13, creux: true);
      case Onglet.courses:
        const coin = Radius.circular(2.5);
        forme(Path()..moveTo(5, 11)..lineTo(23, 11)..lineTo(21.7, 22)..arcToPoint(const Offset(19.2, 24), radius: coin)..lineTo(8.8, 24)..arcToPoint(const Offset(6.3, 22), radius: coin)..close());
        canvas.drawPath(Path()..moveTo(9.5, 11)..lineTo(9.5, 8.5)..arcToPoint(const Offset(18.5, 8.5), radius: const Radius.circular(4.5))..lineTo(18.5, 11), trait(couleur));
        detail(Path()..moveTo(10, 15.5)..cubicTo(11.5, 19, 16.5, 19, 18, 15.5));
      case Onglet.recettes:
        const dos = Radius.circular(3);
        forme(Path()..addRRect(RRect.fromLTRBAndCorners(6, 4, 22, 24, topLeft: dos, bottomLeft: dos)));
        detail(Path()..addOval(Rect.fromCircle(center: const Offset(14, 10.5), radius: 2.5)), rempli: true);
        ligne(14, 13, 14, 20, creux: true);
      case Onglet.foyer:
        forme(Path()..moveTo(4, 13)..cubicTo(4, 8.5, 8.5, 6, 14, 6)..cubicTo(19.5, 6, 24, 8.5, 24, 13)..close());
        forme(Path()..addRect(const Rect.fromLTRB(6, 13, 22, 24)));
        ligne(12.5, 3.5, 15.5, 3.5);
        detail(Path()..moveTo(11.5, 24)..lineTo(11.5, 19.5)..arcToPoint(const Offset(16.5, 19.5), radius: const Radius.circular(2.5))..lineTo(16.5, 24)..close(), rempli: true);
        ligne(4, 13, 24, 13, creux: true);
    }
  }

  @override
  bool shouldRepaint(DessinOnglet old) => old.onglet != onglet || old.plein != plein || old.couleur != couleur || old.fond != fond;
}
