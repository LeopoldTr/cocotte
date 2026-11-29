import 'package:material_ui/material_ui.dart';

const repliDuree = Duration(milliseconds: 250);

// Un article coché se replie en hauteur au lieu de disparaître d'un coup : ce qui suit remonte en douceur, ce qui précède ne bouge pas.
class Repli extends StatelessWidget {
  const Repli({super.key, required this.replie, required this.child});

  final bool replie;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: replie ? 0 : 1),
    duration: repliDuree,
    curve: Curves.easeInOut,
    child: child,
    builder: (_, v, child) => ClipRect(
      child: Align(alignment: Alignment.topCenter, heightFactor: v, child: Opacity(opacity: v, child: child)),
    ),
  );
}
