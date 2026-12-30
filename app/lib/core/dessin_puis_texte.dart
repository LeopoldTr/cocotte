import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

// Un dessin, puis le texte de l'étape. Ensemble plus hauts que [hauteur], c'est le dessin qui rétrécit, d'un bloc et jusqu'à [mini] :
// la fin de l'étape se lit sans défiler. Au-delà, la page défile.
// Il laisse aussi la place d'un message sous le texte, tant que cela ne lui coûte pas plus d'un quart ; avec des [boutons] sous le texte, coûte que coûte.
class DessinPuisTexte extends MultiChildRenderObjectWidget {
  DessinPuisTexte({super.key, required this.hauteur, this.mini = .5, this.boutons = false, required Widget dessin, required Widget texte}) : super(children: [dessin, texte]);

  // un message de deux lignes, moins la marge déjà sous le texte
  static const message = 64.0;

  final double hauteur, mini;
  final bool boutons;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenduDessinPuisTexte(hauteur, mini, boutons);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenduDessinPuisTexte).regler(hauteur, mini, boutons);
}

class _Place extends ContainerBoxParentData<RenderBox> {}

class _RenduDessinPuisTexte extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Place>, RenderBoxContainerDefaultsMixin<RenderBox, _Place> {
  _RenduDessinPuisTexte(this._hauteur, this._mini, this._boutons);

  double _hauteur, _mini;
  bool _boutons;
  double _echelle = 1;

  void regler(double hauteur, double mini, bool boutons) {
    if (hauteur == _hauteur && mini == _mini && boutons == _boutons) return;
    _boutons = boutons;
    _hauteur = hauteur;
    _mini = mini;
    markNeedsLayout();
  }

  RenderBox get _dessin => firstChild!;
  RenderBox get _texte => lastChild!;

  // réduit vers le haut et le milieu
  Matrix4 get _reduction => Matrix4.diagonal3Values(_echelle, _echelle, 1)..setTranslationRaw(size.width * (1 - _echelle) / 2, 0, 0);

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Place) child.parentData = _Place();
  }

  @override
  void performLayout() {
    final largeur = BoxConstraints.tightFor(width: constraints.maxWidth);
    _dessin.layout(largeur, parentUsesSize: true);
    _texte.layout(largeur, parentUsesSize: true);
    final haut = _dessin.size.height;
    double echelle(double garde) => haut == 0 ? 1 : (_hauteur - garde - _texte.size.height) / haut;
    final avecMessage = echelle(DessinPuisTexte.message), serre = _boutons ? _mini : max(.75, _mini);
    _echelle = (avecMessage >= serre ? avecMessage : min(echelle(0), serre)).clamp(_mini, 1.0);
    (_texte.parentData! as _Place).offset = Offset(0, haut * _echelle);
    size = constraints.constrain(Size(constraints.maxWidth, max(0, haut * _echelle + _texte.size.height)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushTransform(needsCompositing, offset, _reduction, (context, offset) => context.paintChild(_dessin, offset), oldLayer: layer as TransformLayer?);
    context.paintChild(_texte, offset + (_texte.parentData! as _Place).offset);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (child == _dessin) {
      transform.multiply(_reduction);
    } else {
      super.applyPaintTransform(child, transform);
    }
  }

  // rien à toucher dans le dessin
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(offset: (_texte.parentData! as _Place).offset, position: position, hitTest: (result, p) => _texte.hitTest(result, position: p));
}
