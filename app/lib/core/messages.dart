import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

// Un message flotte au-dessus de la barre du bas, d'où qu'il vienne ; quand la page pose sa propre bande sur cette barre, il doit aussi l'épargner.
// Home réserve cette hauteur (PlaceMessages), la bande la dit (BandeMesuree).
class Bande extends ValueNotifier<double> {
  Bande() : super(0);

  // d'une semaine à l'autre, la nouvelle bande se mesure avant que l'ancienne s'en aille
  Object? _posee;

  void poser(Object qui, double hauteur) {
    _posee = qui;
    value = hauteur;
  }

  void retirer(Object qui) {
    if (_posee == qui) value = 0;
  }

  @override
  void dispose() {
    _posee = null;
    super.dispose();
  }
}

class PlaceMessages extends InheritedWidget {
  const PlaceMessages({super.key, required this.bande, required super.child});

  final Bande bande;

  @override
  bool updateShouldNotify(PlaceMessages ancien) => ancien.bande != bande;
}

class BandeMesuree extends StatefulWidget {
  const BandeMesuree({super.key, required this.child});

  final Widget child;

  @override
  State<BandeMesuree> createState() => _BandeMesureeState();
}

class _BandeMesureeState extends State<BandeMesuree> {
  Bande? _bande;
  double _marge = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bande = context.getInheritedWidgetOfExactType<PlaceMessages>()?.bande;
    // la bande descend derrière la barre du bas : seul ce qui dépasse compte
    _marge = MediaQuery.paddingOf(context).bottom;
  }

  // après la mise en page : Home se reconstruit avec la nouvelle hauteur
  void _dire(double hauteur) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _bande?.poser(this, hauteur - _marge);
  });

  @override
  void dispose() {
    final bande = _bande;
    WidgetsBinding.instance.addPostFrameCallback((_) => bande?.retirer(this));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Mesure(onTaille: _dire, child: widget.child);
}

class _Mesure extends SingleChildRenderObjectWidget {
  const _Mesure({required this.onTaille, required super.child});

  final ValueChanged<double> onTaille;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenduMesure(onTaille);
}

class _RenduMesure extends RenderProxyBox {
  _RenduMesure(this.onTaille);

  final ValueChanged<double> onTaille;
  double? _dite;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height == _dite) return;
    _dite = size.height;
    onTaille(size.height);
  }
}
