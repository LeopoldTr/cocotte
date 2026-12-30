import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'cocotte.dart';
import 'theme.dart';
import 'vient_d_arriver.dart';

// Une seule réponse à écrire : de grandes lettres sur un trait épais, l'erreur à l'encre juste dessous.
class GrandChamp extends StatelessWidget {
  const GrandChamp({
    super.key,
    required this.controller,
    required this.label,
    this.id,
    this.erreur,
    this.indice,
    this.suffixe,
    this.autofocus = true,
    this.lignes = 1,
    this.longueurMax,
    this.clavier,
    this.majuscules = TextCapitalization.sentences,
    this.formats,
    this.remplissage,
    this.correction = true,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  // lu par TalkBack : à l'écran, la question en tête de page suffit
  final String label;
  final String? id, erreur, indice, suffixe;
  final bool autofocus;
  // au-delà d'une ligne, un texte libre : des lettres de lecture
  final int lignes;
  final int? longueurMax;
  final TextInputType? clavier;
  final TextCapitalization majuscules;
  final List<TextInputFormatter>? formats;
  // ce que le téléphone peut remplir seul (le prénom)
  final Iterable<String>? remplissage;
  // un code ne se corrige pas
  final bool correction;
  final ValueChanged<String>? onChanged, onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    final style = (lignes > 1 ? theme.textTheme.titleMedium?.copyWith(fontSize: 20) : theme.textTheme.displayMedium)?.copyWith(color: encre);
    UnderlineInputBorder trait(double e) => UnderlineInputBorder(borderSide: BorderSide(color: encre, width: e));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          identifier: id,
          label: label,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: lignes > 1 ? 2 : 1.3,
            child: TextField(
              controller: controller,
              autofocus: autofocus,
              style: style,
              cursorColor: encre,
              cursorWidth: 3,
              minLines: lignes > 1 ? 3 : null,
              maxLines: lignes,
              maxLength: longueurMax,
              keyboardType: clavier,
              textCapitalization: majuscules,
              inputFormatters: formats,
              autofillHints: remplissage,
              autocorrect: correction,
              enableSuggestions: correction,
              textInputAction: lignes > 1 ? null : TextInputAction.done,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              decoration: InputDecoration(
                filled: false,
                contentPadding: const EdgeInsets.fromLTRB(0, 4, 0, 6),
                hintText: indice,
                hintStyle: style?.copyWith(color: encre.withValues(alpha: .6)),
                hintMaxLines: 3,
                suffixText: suffixe,
                suffixStyle: style,
                counterText: '',
                enabledBorder: trait(5),
                focusedBorder: trait(5),
              ),
            ),
          ),
        ),
        if (erreur != null)
          // son propre nœud : TalkBack annonce l'erreur seule, pas la page entière
          Semantics(
            container: true,
            liveRegion: true,
            child: ColoredBox(
              color: encre,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(erreur!, style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.surface)),
              ),
            ),
          ),
      ],
    );
  }
}

// Une question en plein écran : la couleur d'une bande, une cocotte qui dépasse du coin, la question, la réponse, une action au-dessus du clavier.
class PageQuestion extends StatelessWidget {
  const PageQuestion({super.key, required this.titre, required this.enfants, required this.action, this.fond = Teinte.ciel, this.cocotte = const Cocotte.fermee(email: Email.framboise, largeur: 210, angle: -30), this.retour = true, this.enTete});

  final String titre;
  final List<Widget> enfants;
  final Widget action;
  final Teinte fond;
  final Widget cocotte;
  final bool retour;
  // à côté de la flèche
  final Widget? enTete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final couleur = fond.de(context);
    return Scaffold(
      backgroundColor: couleur,
      body: Stack(
        children: [
          Positioned(top: -56, right: -62, child: cocotte),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, top: 4),
                        child: Row(
                          spacing: 12,
                          children: [
                            retour ? IconButton(tooltip: MaterialLocalizations.of(context).backButtonTooltip, icon: const BackButtonIcon(), onPressed: () => Navigator.maybePop(context)) : const SizedBox(height: 48),
                            ?enTete,
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 44, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(container: true, header: true, child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium)),
                            const SizedBox(height: 16),
                            ...enfants,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: action),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Demande un texte court sur sa propre page ; null si on revient sans répondre. verifier rend l'erreur à montrer.
Future<String?> demander(
  BuildContext context, {
  required String titre,
  required String label,
  required String action,
  String valeur = '',
  String? aide,
  String? indice,
  String? idChamp,
  String? idAction,
  String? suffixe,
  TextInputType? clavier,
  Teinte fond = Teinte.ciel,
  Email email = Email.framboise,
  int? longueurMax,
  TextCapitalization majuscules = TextCapitalization.sentences,
  String? Function(String)? verifier,
}) {
  // un message de la page quittée se poserait sur le bouton de celle-ci
  ScaffoldMessenger.of(context).clearSnackBars();
  return Navigator.of(context).push<String>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _Demande(titre: titre, label: label, action: action, valeur: valeur, aide: aide, indice: indice, idChamp: idChamp, idAction: idAction, suffixe: suffixe, clavier: clavier, fond: fond, email: email, longueurMax: longueurMax, majuscules: majuscules, verifier: verifier),
  ));
}

class _Demande extends StatefulWidget {
  const _Demande({required this.titre, required this.label, required this.action, required this.valeur, this.aide, this.indice, this.idChamp, this.idAction, this.suffixe, this.clavier, required this.fond, required this.email, this.longueurMax, required this.majuscules, this.verifier});

  final String titre, label, action, valeur;
  final String? aide, indice, idChamp, idAction, suffixe;
  final TextInputType? clavier;
  final Teinte fond;
  final Email email;
  final int? longueurMax;
  final TextCapitalization majuscules;
  final String? Function(String)? verifier;

  @override
  State<_Demande> createState() => _DemandeState();
}

class _DemandeState extends State<_Demande> {
  late final controller = TextEditingController(text: widget.valeur)..selection = TextSelection(baseOffset: 0, extentOffset: widget.valeur.length);
  String? erreur;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _valider() {
    final v = controller.text.trim();
    final e = widget.verifier?.call(v) ?? (v.isEmpty ? context.t.champVide : null);
    if (e != null) {
      setState(() => erreur = e);
    } else {
      ignorerLeSecondCoup(context);
      Navigator.pop(context, v);
    }
  }

  @override
  Widget build(BuildContext context) => PageQuestion(
    titre: widget.titre,
    fond: widget.fond,
    cocotte: Cocotte.fermee(email: widget.email, largeur: 210, angle: -30),
    enfants: [
      GrandChamp(
        controller: controller,
        label: widget.label,
        id: widget.idChamp,
        erreur: erreur,
        indice: widget.indice,
        suffixe: widget.suffixe,
        clavier: widget.clavier,
        formats: widget.clavier == TextInputType.number ? [FilteringTextInputFormatter.digitsOnly] : null,
        longueurMax: widget.longueurMax,
        majuscules: widget.majuscules,
        onChanged: (_) => erreur == null ? null : setState(() => erreur = null),
        onSubmitted: (_) => _valider(),
      ),
      if (widget.aide != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(widget.aide!, style: Theme.of(context).textTheme.bodyLarge)),
    ],
    action: Semantics(identifier: widget.idAction, child: FilledButton(onPressed: _valider, child: Text(widget.action))),
  );
}
