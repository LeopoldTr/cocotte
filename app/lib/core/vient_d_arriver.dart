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

// Une page qui se ferme sur sa réponse : le second coup irait à ce qu'elle découvre, un article sous le bouton par exemple.
void ignorerLeSecondCoup(BuildContext context) {
  late final OverlayEntry voile;
  voile = OverlayEntry(builder: (_) => _Voile(onFini: () => voile
    ..remove()
    ..dispose()));
  Overlay.of(context, rootOverlay: true).insert(voile);
}

class _Voile extends StatefulWidget {
  const _Voile({required this.onFini});

  final VoidCallback onFini;

  @override
  State<_Voile> createState() => _VoileState();
}

class _VoileState extends State<_Voile> with SingleTickerProviderStateMixin {
  late final _attente = AnimationController(vsync: this, duration: VientDArriver.attente, animationBehavior: AnimationBehavior.preserve);

  @override
  void initState() {
    super.initState();
    _attente.forward().whenComplete(widget.onFini);
  }

  @override
  void dispose() {
    _attente.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const AbsorbPointer(child: SizedBox.expand());
}
