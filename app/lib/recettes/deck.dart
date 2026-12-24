import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';

// La pile de Découvrir : la carte du dessus suit le doigt (rotation, légère perspective, tampon), les deux suivantes attendent dessous.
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

  // 0 → 1 à mesure que la carte du dessus approche du seuil : la suivante monte d'autant
  double get _avance => _taille.width == 0 ? 0 : (_pos.distance / _seuil).clamp(0, 1).toDouble();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      _taille = Size(c.maxWidth, c.maxHeight - 24);
      final cartes = widget.cartes;
      final p = _avance;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var k = math.min(2, cartes.length - widget.i - 1); k >= 1; k--) _derriere(cartes[widget.i + k], k - p),
          if (widget.i < cartes.length) _dessus(cartes[widget.i]),
        ],
      );
    },
  );

  // rang 1 : juste dessous ; la carte monte vers 0 pendant le geste
  Widget _derriere(Json r, double rang) => Positioned(
    key: ValueKey(r['id']),
    left: 0,
    right: 0,
    top: 0,
    height: _taille.height,
    child: ExcludeSemantics(
      child: IgnorePointer(
        child: Transform.translate(
          offset: Offset(0, 12 * rang),
          child: Transform.scale(
            scale: 1 - .05 * rang,
            alignment: Alignment.bottomCenter,
            child: RepaintBoundary(child: widget.carte(r)),
          ),
        ),
      ),
    ),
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
        if (reponse != null && force > 0) _Teinte(reponse, force),
        if (reponse != null && force > 0) _Tampon(reponse, force),
      ],
    );
    return Positioned(
      key: ValueKey(r['id']),
      left: 0,
      right: 0,
      top: 0,
      height: _taille.height,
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
              // la carte se soulève à mesure qu'on la tire : l'ombre et l'échelle montent avec le geste
              child: Transform.scale(
                scale: reduit ? 1 : 1 + .02 * p,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: Arrondi.grand,
                    boxShadow: [
                      if (p > 0)
                        BoxShadow(
                          color: ombre.withValues(alpha: .06 + .10 * p),
                          blurRadius: 12 + 16 * p,
                          offset: Offset(0, 4 + 8 * p),
                        ),
                    ],
                  ),
                  child: carte,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color _couleur(ColorScheme c, String reponse) => switch (reponse) {
  'aime' => c.primary,
  'semaine' => c.tertiary,
  _ => c.onSurfaceVariant,
};

// un voile et un bord de la couleur de la réponse, sur toute la carte
class _Teinte extends StatelessWidget {
  const _Teinte(this.reponse, this.force);

  final String reponse;
  final double force;

  @override
  Widget build(BuildContext context) {
    final couleur = _couleur(Theme.of(context).colorScheme, reponse);
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: Arrondi.grand,
          // le voile gris de « Passer » ferait paraître la carte désactivée : bord et tampon seulement
          color: reponse == 'passe' ? null : couleur.withValues(alpha: .08 * force),
          border: Border.all(color: couleur.withValues(alpha: force), width: 2),
        ),
      ),
    );
  }
}

// le tampon posé sur la carte : « J'aime » à gauche, « Passer » à droite, « Cette semaine » au centre en lavande
class _Tampon extends StatelessWidget {
  const _Tampon(this.reponse, this.force);

  final String reponse;
  final double force;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final semaine = reponse == 'semaine';
    final couleur = semaine ? c.onTertiaryContainer : _couleur(c, reponse);
    final t = context.t;
    final (texte, alignement, angle) = switch (reponse) {
      'aime' => (t.recTamponAime, Alignment.topLeft, -12.0),
      'semaine' => (t.recTamponSemaine, Alignment.topCenter, -6.0),
      _ => (t.recTamponPasser, Alignment.topRight, 12.0),
    };
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: alignement,
          // en grand texte, « CETTE SEMAINE » rétrécit au lieu de déborder de la carte
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Opacity(
                opacity: force,
                child: Transform.rotate(
                  angle: angle * _rad,
                  child: Transform.scale(
                    scale: .8 + .2 * force,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: semaine ? c.tertiaryContainer : c.surface.withValues(alpha: .85),
                        border: Border.all(color: couleur, width: 4),
                        borderRadius: Arrondi.petit,
                      ),
                      child: Text(
                        texte,
                        style: theme.textTheme.headlineMedium?.copyWith(color: couleur, fontWeight: FontWeight.w800, letterSpacing: 1.5),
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
