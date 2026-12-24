import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';

// La pile de Découvrir : la page du dessus suit le doigt (rotation, légère perspective, tampon), la suivante attend dessous.
// Swipe et boutons partent par la même animation ; onReponse n'est appelé qu'une fois la carte sortie.
class Deck extends StatefulWidget {
  const Deck({super.key, required this.cartes, required this.i, required this.carte, required this.onReponse, this.semaine = false});

  final List<Json> cartes;
  final int i;
  final Widget Function(Json) carte;
  final void Function(String reponse) onReponse;
  // « Cette semaine » proposé : une action TalkBack de plus
  final bool semaine;

  @override
  State<Deck> createState() => DeckState();
}

const _rad = math.pi / 180;

class DeckState extends State<Deck> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController.unbounded(vsync: this)..addListener(_suivre);
  Offset _pos = Offset.zero;
  Offset _depart = Offset.zero;
  Offset _arrivee = Offset.zero;
  // prise dans la moitié basse : la carte pivote dans l'autre sens, comme une feuille tenue par le bas
  bool _basse = false;
  String? _sortie;
  // l'annulation en cours : avec moins d'animations, la carte réapparaît en fondu
  bool _retour = false;
  bool _armee = false;
  Size _taille = Size.zero;

  bool get occupe => _anim.isAnimating;
  double get _seuil => _taille.width * .35;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _suivre() => setState(() => _pos = Offset.lerp(_depart, _arrivee, _anim.value)!);

  bool get _reduit => MediaQuery.disableAnimationsOf(context);

  // reprendre la carte pendant son retour élastique ; une carte qui sort est perdue
  void _prendre(DragStartDetails d) {
    if (_sortie != null) return;
    _anim.stop();
    _retour = false;
    _basse = d.localPosition.dy > _taille.height / 2;
  }

  void _glisser(DragUpdateDetails d) {
    if (occupe) return;
    setState(() => _pos = Offset(_pos.dx + d.delta.dx, (_pos.dy + d.delta.dy).clamp(-40, 40)));
    // un clic au passage du seuil, avec 16 dp de marge pour ne pas vibrer en boucle autour
    final dx = _pos.dx.abs();
    if (!_armee && dx > _seuil) {
      _armee = true;
      HapticFeedback.selectionClick();
    } else if (_armee && dx < _seuil - 16) {
      _armee = false;
    }
  }

  void _lacher(DragEndDetails d) {
    if (occupe) return;
    final v = d.velocity.pixelsPerSecond.dx;
    final dx = _pos.dx;
    final vers = dx.abs() > _seuil ? dx.sign : (v.abs() > 900 && v.sign == dx.sign ? v.sign : 0.0);
    if (vers != 0) {
      _sortir(vers > 0 ? 'aime' : 'passe', vitesse: v.abs());
    } else {
      _revenir(v);
    }
  }

  void _revenir(double vitesse) {
    _armee = false;
    _depart = _pos;
    _arrivee = Offset.zero;
    final ressort = SpringDescription.withDampingRatio(mass: 1, stiffness: 500, ratio: .72);
    _anim.value = 0;
    // le ressort s'arrête à une tolérance près : la carte se pose pile au centre, sans ombre résiduelle
    _anim.animateWith(SpringSimulation(ressort, 0, 1, _depart.dx == 0 ? 0 : -vitesse / _depart.dx)).whenComplete(() {
      if (mounted && !occupe) setState(() => _pos = Offset.zero);
    });
  }

  // les boutons et le swipe : la carte part du côté de la réponse (vers le haut pour « Cette semaine »)
  Future<void> lancer(String reponse, {double vitesse = 0}) => occupe ? Future.value() : _sortir(reponse, vitesse: vitesse);

  Future<void> _sortir(String reponse, {double vitesse = 0}) async {
    // un bouton ne tient pas la carte : pas de rotation inversée héritée du dernier glisser
    if (vitesse == 0) _basse = false;
    setState(() => _sortie = reponse);
    switch (reponse) {
      case 'semaine':
        HapticFeedback.mediumImpact();
      default:
        HapticFeedback.lightImpact();
    }
    final w = _taille.width;
    _depart = _pos;
    _arrivee = switch (reponse) {
      'semaine' => Offset(0, -1.4 * _taille.height),
      'aime' => Offset(1.5 * w, _pos.dy),
      _ => Offset(-1.5 * w, _pos.dy),
    };
    final reste = (_arrivee - _depart).distance;
    final ms = _reduit ? 150 : (vitesse > 0 ? reste / vitesse * 1000 : 280).clamp(180, 300).round();
    _anim.value = 0;
    await _anim.animateTo(
      1,
      duration: Duration(milliseconds: ms),
      curve: vitesse > 0 ? Curves.linear : Easing.emphasizedAccelerate,
    );
    if (!mounted) return;
    widget.onReponse(reponse);
    setState(() {
      _pos = Offset.zero;
      _sortie = null;
      _armee = false;
    });
  }

  // l'annulation : la carte précédente revient du côté où elle était partie
  void revenirDe(String reponse) {
    _basse = false;
    _retour = true;
    _pos = _reduit
        ? Offset.zero
        : switch (reponse) {
            'semaine' => Offset(0, -1.4 * _taille.height),
            'aime' => Offset(1.5 * _taille.width, 0),
            _ => Offset(-1.5 * _taille.width, 0),
          };
    _depart = _pos;
    _arrivee = Offset.zero;
    _anim.value = 0;
    _anim
        .animateTo(
          1,
          duration: Duration(milliseconds: _reduit ? 150 : 250),
          curve: Easing.emphasizedDecelerate,
        )
        .whenComplete(() => _retour = false);
  }

  // 0 → 1 à mesure que la page du dessus approche du seuil
  double get _avance => _taille.width == 0 ? 0 : (_pos.distance / _seuil).clamp(0, 1).toDouble();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      _taille = c.biggest;
      final cartes = widget.cartes;
      return Stack(
        children: [
          if (widget.i + 1 < cartes.length) _derriere(cartes[widget.i + 1]),
          if (widget.i < cartes.length) _dessus(cartes[widget.i]),
        ],
      );
    },
  );

  // la page suivante, entière sous celle du dessus : on la découvre en la tirant
  Widget _derriere(Json r) => Positioned.fill(
    key: ValueKey(r['id']),
    child: ExcludeSemantics(child: IgnorePointer(child: RepaintBoundary(child: widget.carte(r)))),
  );

  Widget _dessus(Json r) {
    final w = _taille.width;
    final dx = _pos.dx;
    final sens = _basse ? -1 : 1;
    final reduit = _reduit;
    final enSortie = _sortie != null && _anim.isAnimating;
    final p = _avance;
    final ombre = Theme.of(context).colorScheme.shadow;
    final t = context.t;
    // moins d'animations : la carte s'efface sur place au lieu de partir de côté
    final matrice = Matrix4.identity();
    if (!(reduit && enSortie)) matrice.translateByDouble(_pos.dx, _pos.dy, 0, 1);
    if (!reduit && w > 0) {
      matrice
        ..setEntry(3, 2, .0012)
        ..rotateY((-dx / w * 10).clamp(-10, 10) * _rad)
        ..rotateX(_pos.dy / _taille.height * 4 * _rad)
        ..rotateZ((dx / w * 14 * sens).clamp(-22, 22) * _rad);
    }
    final reponse =
        _sortie ??
        (dx > 0
            ? 'aime'
            : dx < 0
            ? 'passe'
            : null);
    final force = _sortie != null ? 1.0 : ((dx.abs() - 24) / (_seuil - 24)).clamp(0, 1).toDouble();
    final carte = Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: widget.carte(r)),
        if (reponse != null && force > 0) _Tampon(reponse, force),
      ],
    );
    return Positioned.fill(
      key: ValueKey(r['id']),
      child: Semantics(
        customSemanticsActions: {
          CustomSemanticsAction(label: t.recJaime): () => lancer('aime'),
          CustomSemanticsAction(label: t.recPasser): () => lancer('passe'),
          if (widget.semaine) CustomSemanticsAction(label: t.recCetteSemaine): () => lancer('semaine'),
        },
        child: GestureDetector(
          onPanStart: _prendre,
          onPanUpdate: _glisser,
          onPanEnd: _lacher,
          child: Opacity(
            opacity: !reduit || !_anim.isAnimating
                ? 1
                : enSortie
                ? 1 - _anim.value.clamp(0, 1)
                : _retour
                ? _anim.value.clamp(0, 1)
                : 1,
            child: Transform(
              transform: matrice,
              alignment: Alignment.center,
              // la page se détache à mesure qu'on la tire : ses coins s'arrondissent, son ombre monte
              child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: Arrondi.grand * p,
                    boxShadow: [
                      if (p > 0)
                        BoxShadow(
                          color: ombre.withValues(alpha: .06 + .10 * p),
                          blurRadius: 12 + 16 * p,
                          offset: Offset(0, 4 + 8 * p),
                        ),
                    ],
                  ),
                  child: ClipRRect(borderRadius: Arrondi.grand * p, child: carte),
                ),
            ),
          ),
        ),
      ),
    );
  }
}

// le tampon posé sur la page : la réponse en toutes lettres, sur l'encre ; à gauche pour j'aime, à droite pour passer
class _Tampon extends StatelessWidget {
  const _Tampon(this.reponse, this.force);

  final String reponse;
  final double force;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final (texte, alignement, angle) = switch (reponse) {
      'aime' => (t.recJaime, Alignment.topLeft, -12.0),
      'semaine' => (t.recCetteSemaine, Alignment.topCenter, -6.0),
      _ => (t.recPasser, Alignment.topRight, 12.0),
    };
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: alignement,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 84, 24, 24),
            // en grand texte, « Cette semaine » rétrécit au lieu de déborder de la page
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Opacity(
                opacity: force,
                child: Transform.rotate(
                  angle: angle * _rad,
                  child: Transform.scale(
                    scale: .8 + .2 * force,
                    child: ColoredBox(
                      color: theme.colorScheme.onSurface,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                        child: Text(texte, style: theme.textTheme.displayMedium?.copyWith(color: theme.colorScheme.surface)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
