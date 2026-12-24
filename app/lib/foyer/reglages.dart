import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../l10n/l10n.dart';
import 'habitudes.dart';
import 'organisation.dart';

class Reglages extends StatelessWidget {
  const Reglages({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.reglages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Organisation(budget: false),
        const SizedBox(height: 16),
        Padding(padding: margeBande, child: TitreBande(context.t.orgJourSession)),
        const JourSession(),
        const SizedBox(height: 16),
        const JoursOff(),
        const SizedBox(height: 16),
        const CoursesChoix(),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [TitreBande(context.t.regTonEquipement), Text(context.t.regEquipementAide, style: Theme.of(context).textTheme.bodyLarge)],
          ),
        ),
        const EquipementChoix(),
        const SizedBox(height: 24),
        Padding(
          padding: margeBande,
          child: ChampNombre(
            label: context.t.regPlaceCongelateur,
            suffixe: context.t.unitePortions,
            aide: context.t.regCongelateurAide,
            valeur: r['congelateur'],
            min: 0,
            max: 200,
            facultatif: true,
            onValide: (n) => s.regler({'congelateur': n}),
          ),
        ),
      ],
    );
  }
}

// Un nombre entier, enregistré quand on valide ou quitte le champ, et seulement s'il est dans les bornes.
class ChampNombre extends StatefulWidget {
  const ChampNombre({
    super.key,
    required this.label,
    required this.suffixe,
    required this.valeur,
    required this.min,
    required this.max,
    required this.onValide,
    this.facultatif = false,
    this.aide,
  });

  final String label;
  final String suffixe;
  final num? valeur;
  final int min;
  final int max;
  // un champ facultatif vidé enregistre null
  final bool facultatif;
  final String? aide;
  final Future<void> Function(int? valeur) onValide;

  @override
  State<ChampNombre> createState() => _ChampNombreState();
}

class _ChampNombreState extends State<ChampNombre> {
  late final controller = TextEditingController(text: _texte(widget.valeur));
  final focus = FocusNode();
  String? erreur;

  static String _texte(num? v) => v == null ? '' : '${v.round()}';

  String? get _horsBornes {
    if (controller.text.isEmpty && widget.facultatif) return null;
    final n = int.tryParse(controller.text);
    return n == null || n < widget.min || n > widget.max ? context.t.orgEntreEt(widget.min, widget.max, widget.suffixe) : null;
  }

  bool get _aEnvoyer => _horsBornes == null && int.tryParse(controller.text) != widget.valeur?.round();

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus) _valider();
    });
  }

  @override
  void didUpdateWidget(ChampNombre old) {
    super.didUpdateWidget(old);
    // une valeur changée ailleurs (actualisation, autre téléphone) remplace l'affichage, sauf pendant la saisie
    if (!focus.hasFocus && widget.valeur != old.valeur) controller.text = _texte(widget.valeur);
  }

  // un champ qui disparaît encore actif (étape suivante du questionnaire) enregistre aussi, juste après dispose où l'arbre est verrouillé
  @override
  void dispose() {
    if (_aEnvoyer) {
      final (onValide, n) = (widget.onValide, int.tryParse(controller.text));
      Future.microtask(() => onValide(n)).ignore();
    }
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    setState(() => erreur = _horsBornes);
    if (!_aEnvoyer) return;
    try {
      await widget.onValide(int.tryParse(controller.text));
    } on ApiError catch (e) {
      if (mounted) setState(() => erreur = e.toString());
    } on Exception {
      if (mounted) setState(() => erreur = context.t.pasDeConnexion);
    }
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focus,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: widget.label,
      // au-dessus du champ même vide : en grand texte, un libellé dans le champ serait coupé
      floatingLabelBehavior: FloatingLabelBehavior.always,
      suffixText: widget.suffixe,
      helperText: widget.aide,
      helperMaxLines: 3,
      errorText: erreur,
      errorMaxLines: 3,
    ),
  );
}
