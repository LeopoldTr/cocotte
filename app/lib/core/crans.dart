import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'grand_champ.dart';
import 'ui.dart';

// Un nombre réglé cran par cran, ou tapé en touchant sa valeur ; il part après une courte pause, un seul envoi pour plusieurs crans.
class Crans extends StatefulWidget {
  const Crans({super.key, required this.id, required this.valeur, required this.pas, required this.min, required this.max, required this.question, required this.suffixe, required this.onValide, required this.builder});

  final String id, question, suffixe;
  final int valeur, pas, min, max;
  final Future<void> Function(int) onValide;
  final Widget Function(BuildContext, CransState) builder;

  @override
  State<Crans> createState() => CransState();
}

class CransState extends State<Crans> {
  late int n = widget.valeur;
  Timer? _pause;

  @override
  void didUpdateWidget(Crans oldWidget) {
    super.didUpdateWidget(oldWidget);
    // changé ailleurs (autre téléphone) ou refusé par le serveur, sauf pendant le réglage
    if (_pause == null && widget.valeur != oldWidget.valeur) n = widget.valeur;
  }

  // « Suivant » juste après un cran : le réglage part quand même, après dispose où l'arbre est verrouillé
  @override
  void dispose() {
    if (_pause != null) {
      _pause!.cancel();
      final (onValide, valeur) = (widget.onValide, n);
      Future.microtask(() => onValide(valeur)).ignore();
    }
    super.dispose();
  }

  void _regler(int valeur) {
    setState(() => n = valeur.clamp(widget.min, widget.max));
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 600), () async {
      _pause = null;
      await run(context, () => widget.onValide(n));
      if (mounted && _pause == null) setState(() => n = widget.valeur);
    });
  }

  // un cran retombe sur un multiple du pas : 200 min passe à 210, pas à 230
  void _cran(int sens) => _regler(sens > 0 ? (n ~/ widget.pas + 1) * widget.pas : ((n - 1) ~/ widget.pas) * widget.pas);

  Future<void> _taper() async {
    final t = context.t;
    final v = await demander(
      context,
      titre: widget.question,
      label: widget.question,
      action: t.enregistrer,
      valeur: '$n',
      suffixe: widget.suffixe,
      clavier: TextInputType.number,
      idChamp: '${widget.id}-champ',
      idAction: '${widget.id}-enregistrer',
      verifier: (v) {
        final x = int.tryParse(v);
        return x == null || x < widget.min || x > widget.max ? t.orgEntreEt(widget.min, widget.max, widget.suffixe) : null;
      },
    );
    if (v != null && mounted) _regler(int.parse(v));
  }

  Widget valeur(String lu, Widget enfant) => Semantics(
    identifier: widget.id,
    button: true,
    liveRegion: true,
    label: lu,
    onTap: _taper,
    excludeSemantics: true,
    child: InkWell(
      onTap: _taper,
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: enfant),
    ),
  );

  Widget moins(String label, {Color? couleur}) => _bouton('moins', LucideIcons.minus, label, couleur, n > widget.min ? () => _cran(-1) : null);
  Widget plus(String label, {Color? couleur}) => _bouton('plus', LucideIcons.plus, label, couleur, n < widget.max ? () => _cran(1) : null);

  Widget _bouton(String sens, IconData icone, String label, Color? couleur, VoidCallback? onPressed) => Semantics(
    key: ValueKey('${widget.id}-$sens'),
    identifier: '${widget.id}-$sens',
    child: IconButton(tooltip: label, color: couleur ?? Theme.of(context).colorScheme.onSurface, icon: Icon(icone, size: 30), onPressed: onPressed),
  );

  @override
  Widget build(BuildContext context) => widget.builder(context, this);
}
