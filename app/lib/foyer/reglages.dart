import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'foyer.dart';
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

// Ce que ce téléphone rappellera (décongélation, veille de session, choix du menu), coupable ici ; la permission se redemande si elle a été refusée.
class RappelsReglage extends StatefulWidget {
  const RappelsReglage({super.key});

  @override
  State<RappelsReglage> createState() => _RappelsState();
}

class _RappelsState extends State<RappelsReglage> {
  // null tant qu'Android n'a pas répondu, ou sans plugin de notifications
  bool? permis;

  @override
  void initState() {
    super.initState();
    context.getInheritedWidgetOfExactType<AppScope>()!.notifier!.rappels?.permis().then((p) {
      if (mounted) setState(() => permis = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final rappels = s.rappelsAVenir;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: Text(context.t.regRappelsSurTelephone),
            value: !s.rappelsCoupes,
            onChanged: (actifs) => s.couperRappels(!actifs),
          ),
          if (permis == false)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Alerte(context.t.regNotificationsBloquees, icone: LucideIcons.bellOff, precaution: true),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: () async {
                      final ok = await s.rappels!.demanderPermission();
                      if (mounted) setState(() => permis = ok);
                    },
                    child: Text(context.t.regAutoriserNotifications),
                  ),
                ],
              ),
            ),
          if (!s.rappelsCoupes)
            if (rappels.isEmpty)
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text(context.t.regAucunRappel, style: muted))
            else
              for (final (quand, titre, texte) in rappels)
                ListTile(
                  leading: const PictoImage(Picto.rappel),
                  title: Text(titre),
                  subtitle: Text('${context.t.regRappelQuand(jours[quand.weekday - 1], langue == 'fr' ? '${quand.day}/${quand.month}' : DateFormat.Md(langue).format(quand), heureRonde(quand))}\n$texte'),
                ),
        ],
      ),
    );
  }
}

// Les derniers événements du foyer, du plus récent au plus ancien.
class Activite extends StatefulWidget {
  const Activite({super.key});

  @override
  State<Activite> createState() => _ActiviteState();
}

class _ActiviteState extends State<Activite> {
  bool tout = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final evenements = List<Json>.from(s.me?['evenements'] ?? const []);
    if (evenements.isEmpty) return EmptyCard(context.t.regActiviteVide);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in tout ? evenements : evenements.take(5))
            ListTile(
              visualDensity: VisualDensity.compact,
              titleTextStyle: theme.textTheme.bodyMedium,
              title: Text(phrase(e)),
              // à droite, l'heure ne se coupe jamais en fin de phrase
              trailing: Text(
                horodatage(DateTime.parse(e['cree_le']).toLocal(), s.maintenant),
                style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          if (!tout && evenements.length > 5)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TextButton(onPressed: () => setState(() => tout = true), child: Text(context.t.regToutAfficher(evenements.length))),
              ),
            ),
        ],
      ),
    );
  }
}

// Ingrédients appris dont l'aliment CIQUAL n'a pas été choisi avec assez de confiance : un membre tranche.
class AValider extends StatelessWidget {
  const AValider({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final items = s.catalogue.where((c) => c['statut'] == 'a_valider').toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Semantics(header: true, child: Text(context.t.regAValider, style: Theme.of(context).textTheme.titleMedium)),
              subtitle: Text(context.t.regAValiderAide),
            ),
            for (final c in items)
              ListTile(
                leading: FoodIcon(c['nom']),
                title: Text(c['nom']),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: () async {
                  final candidats = List<Json>.from(c['candidats']);
                  final choix = await showDialog<Json>(
                    context: context,
                    builder: (context) => SimpleDialog(
                      title: Text(c['nom']),
                      children: [
                        for (final k in candidats) SimpleDialogOption(onPressed: () => Navigator.pop(context, {'ciqual': k['code']}), child: Text(k['nom'])),
                        SimpleDialogOption(onPressed: () => Navigator.pop(context, {'ciqual': null}), child: Text(context.t.regAucunNeCorrespond)),
                      ],
                    ),
                  );
                  if (choix != null && context.mounted) {
                    await run(context, () async {
                      await s.api.put('/ingredients/${Uri.encodeComponent(c['nom'])}', choix);
                      await s.loadCatalogue();
                    });
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}
