import 'dart:async';

import 'package:material_ui/material_ui.dart';

// Se redessine chaque seconde tant qu'un minuteur tourne ; au repos, rien ne tourne.
class ChaqueSeconde extends StatefulWidget {
  const ChaqueSeconde({super.key, required this.actif, required this.builder, this.onSeconde});

  final bool actif;
  final WidgetBuilder builder;
  final VoidCallback? onSeconde;

  @override
  State<ChaqueSeconde> createState() => _ChaqueSecondeState();
}

class _ChaqueSecondeState extends State<ChaqueSeconde> {
  Timer? _tick;

  void _regler() {
    if (widget.actif) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => setState(() => widget.onSeconde?.call()));
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _regler();
  }

  @override
  void didUpdateWidget(ChaqueSeconde old) {
    super.didUpdateWidget(old);
    _regler();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
