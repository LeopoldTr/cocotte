import 'package:flutter/widgets.dart';

// Un bouton qui vient de changer sous le doigt n'écoute pas tout de suite : le second coup d'un double appui agirait sur un écran que personne n'a lu.
class VientDArriver extends StatefulWidget {
  const VientDArriver({super.key, required this.child});

  final Widget child;

  // un double appui d'Android tient en 300 ms
  static const attente = Duration(milliseconds: 400);

  @override
  State<VientDArriver> createState() => _VientDArriverState();
}

class _VientDArriverState extends State<VientDArriver> with SingleTickerProviderStateMixin {
  // la même attente quand le téléphone coupe les animations
  late final _attente = AnimationController(vsync: this, duration: VientDArriver.attente, animationBehavior: AnimationBehavior.preserve)..forward();

  @override
  void dispose() {
    _attente.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _attente,
    builder: (_, child) => AbsorbPointer(absorbing: !_attente.isCompleted, child: child),
    child: widget.child,
  );
}
