import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Avant d'avoir un jeton : créer le foyer avec son prénom, ou en rejoindre un avec le code d'invitation.
// Ouvert depuis le sélecteur de foyer (debut : 'creer' ou 'code'), il ajoute un autre foyer à ce téléphone et se referme au retour.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.api, required this.onReady, this.code, this.debut, this.creerAvec});

  final Api api;
  // l'API du foyer affiché : le foyer créé (POST /moi/espaces) appartient à la même personne
  final Api? creerAvec;
  // le code d'un lien d'invitation : l'écran « Rejoindre un foyer » s'ouvre déjà rempli
  final String? code;
  final String? debut;
  // la réponse de POST /foyers ou /foyers/rejoindre : le jeton et le foyer
  final Future<void> Function(Json reponse, {bool bienvenue}) onReady;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  // accueil → creer, ou accueil → code → qui → prenom
  late String etape = widget.debut ?? (widget.code == null ? 'accueil' : 'code');
  late final String premiere = widget.debut ?? 'accueil';
  // un champ par écran : le prénom tapé pour créer ne devient pas un code
  final prenom = TextEditingController();
  late final code = TextEditingController(text: widget.code);
  final nouveau = TextEditingController();
  final nomFoyer = TextEditingController();
  // le foyer du code saisi et ses personnes
  Json? foyer;
  String? erreurChamp;
  String? erreur;
  bool busy = false;

  @override
  void dispose() {
    prenom.dispose();
    code.dispose();
    nouveau.dispose();
    nomFoyer.dispose();
    super.dispose();
  }

  void aller(String e) => setState(() {
    etape = e;
    erreur = null;
    erreurChamp = null;
  });

  void retour() {
    if (etape == premiere) return Navigator.pop(context);
    aller(switch (etape) {
      'qui' => 'code',
      'prenom' => 'qui',
      _ => 'accueil',
    });
  }

  // les erreurs de l'API ou du réseau s'affichent sous le formulaire
  Future<void> envoyer(Future<void> Function() action) async {
    setState(() {
      busy = true;
      erreur = null;
    });
    try {
      await action();
    } on ApiError catch (e) {
      if (mounted) setState(() => erreur = e.toString());
    } on Exception {
      if (mounted) setState(() => erreur = context.t.pasDeConnexion);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool vide(TextEditingController champ, String message) {
    setState(() => erreurChamp = champ.text.trim().isEmpty ? message : null);
    return erreurChamp != null;
  }

  // « Indique ton prénom » s'en va dès qu'on tape
  void saisie(String _) => setState(() => erreurChamp = null);

  Future<void> creer() async {
    if (vide(prenom, context.t.onbIndiqueTonPrenom)) return;
    final nom = nomFoyer.text.trim();
    final corps = {'membre': prenom.text.trim(), if (nom.isNotEmpty) 'nom': nom};
    final avec = widget.creerAvec;
    await envoyer(() async => widget.onReady(await (avec == null ? widget.api.post('/foyers', corps) : avec.post('/moi/espaces', corps)) as Json));
  }

  Future<void> chercher() async {
    if (vide(code, context.t.onbIndiqueLeCode)) return;
    await envoyer(() async {
      foyer = await widget.api.post('/foyers/personnes', {'code': code.text.trim()}) as Json;
      aller('qui');
    });
  }

  Future<void> rejoindre(Json qui) => envoyer(() async {
    final r = await widget.api.post('/foyers/rejoindre', {'code': code.text.trim(), ...qui}) as Json;
    await widget.onReady(r, bienvenue: true);
  });

  // reprendre un profil déjà utilisé déconnecte l'autre téléphone : on le dit avant
  Future<void> reclamer(Json m) async {
    if (m['telephone'] == true &&
        !await confirmer(context, titre: context.t.onbCestBienToi(m['nom']), texte: context.t.onbProfilAutreTel, action: context.t.onbCestMoi)) {
      return;
    }
    await rejoindre({'membre': m['id']});
  }

  @override
  Widget build(BuildContext context) {
    // le retour Android remonte d'un écran ; depuis l'accueil, il quitte l'app
    return PopScope(
      canPop: etape == premiere,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) retour();
      },
      child: switch (etape) {
        'accueil' => _accueil(context),
        'creer' => _ecran(context, widget.debut == null ? context.t.onbCreerFoyer : context.t.foyersCreer, [
          _intro(context, context.t.onbIntroCreer),
          // un deuxième foyer se distingue du premier par son nom (« Les Arcs ») ; sans nom, « Foyer de <prénom> »
          if (widget.debut != null) ...[
            Semantics(
              identifier: 'champ-nom-nouveau-foyer',
              child: TextField(
                controller: nomFoyer,
                autofocus: true,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: context.t.onbNomFoyer, hintText: context.t.onbNomFoyerExemple),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Semantics(
            identifier: 'champ-prenom',
            child: TextField(
            controller: prenom,
            autofocus: widget.debut == null,
            autofillHints: const [AutofillHints.givenName],
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onChanged: saisie,
            onSubmitted: busy ? null : (_) => creer(),
            decoration: InputDecoration(labelText: context.t.onbTonPrenom, errorText: erreurChamp),
          ),
          ),
          _bouton(context.t.onbCreerLeFoyer, creer, identifier: 'creer-foyer'),
        ]),
        'code' => _ecran(context, widget.debut == null ? context.t.onbRejoindreFoyer : context.t.foyersRejoindre, [
          _intro(context, context.t.onbIntroCode),
          Semantics(
            identifier: 'champ-code',
            child: TextField(
            controller: code,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onChanged: saisie,
            onSubmitted: busy ? null : (_) => chercher(),
            decoration: InputDecoration(labelText: context.t.onbCodeInvitation, errorText: erreurChamp),
          ),
          ),
          _bouton(context.t.continuer, chercher, identifier: 'continuer'),
        ]),
        'qui' => _ecran(context, foyer!['foyer']['nom'], [
          Semantics(header: true, child: Text(context.t.onbQuiEsTu, style: Theme.of(context).textTheme.headlineSmall)),
          const SizedBox(height: 8),
          _intro(context, context.t.onbIntroQui),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final m in List<Json>.from(foyer!['membres']))
                  Semantics(
                    key: ValueKey('membre-${repere(m['nom'])}'),
                    identifier: 'membre-${repere(m['nom'])}',
                    child: ListTile(
                      enabled: !busy,
                      leading: Icon((m['part'] as num? ?? 1) < 1 ? LucideIcons.baby : LucideIcons.user),
                      title: Text(m['nom']),
                      subtitle: m['telephone'] == true ? Text(context.t.onbAutreTelephone) : null,
                      trailing: const Icon(LucideIcons.chevronRight),
                      onTap: () => reclamer(m),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: busy ? null : () => aller('prenom'), child: Text(context.t.onbPasDansLaListe)),
        ]),
        _ => _ecran(context, foyer!['foyer']['nom'], [
          _intro(context, context.t.onbIntroNouveau),
          TextField(
            controller: nouveau,
            autofocus: true,
            autofillHints: const [AutofillHints.givenName],
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onChanged: saisie,
            onSubmitted: busy ? null : (_) => _nouveau(),
            decoration: InputDecoration(labelText: context.t.onbTonPrenom, errorText: erreurChamp),
          ),
          _bouton(context.t.onbRejoindreLeFoyer, _nouveau, identifier: 'rejoindre-foyer'),
        ]),
      },
    );
  }

  Future<void> _nouveau() async {
    if (vide(nouveau, context.t.onbIndiqueTonPrenom)) return;
    await rejoindre({'nom': nouveau.text.trim()});
  }

  Widget _accueil(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final etapes = [
      (Picto.recettes, context.t.onbEtape1),
      (Picto.courses, context.t.onbEtape2),
      (Picto.cuisine, context.t.onbEtape3),
    ];
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // décorative : le titre dit déjà de quoi il s'agit
          // le bas s'efface en transparence : il se fond dans le fond, clair comme sombre
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: fonduBas.createShader,
            child: Image.asset('assets/illustrations/accueil.webp', fit: BoxFit.cover, excludeFromSemantics: true),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: Text(context.t.onbTitre, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center)),
                const SizedBox(height: 8),
                Text(
                  context.t.onbSousTitre,
                  style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Semantics(header: true, child: Text(context.t.onbCommentCaMarche, style: theme.textTheme.titleMedium)),
                const SizedBox(height: 8),
                for (final (i, (icone, texte)) in etapes.indexed)
                  Card.filled(
                    color: scheme.surfaceContainerHigh,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.tertiaryContainer,
                        foregroundColor: scheme.onTertiaryContainer,
                        child: Semantics(label: context.t.onbEtapeN(i + 1), child: PictoImage(icone)),
                      ),
                      title: Text(texte, style: theme.textTheme.titleSmall),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      // épinglés sous le pouce : l'illustration ne repousse jamais les actions hors de l'écran
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(identifier: 'accueil-creer', child: FilledButton(onPressed: () => aller('creer'), child: Text(context.t.onbCreerFoyer))),
              const SizedBox(height: 12),
              Semantics(identifier: 'accueil-rejoindre', child: FilledButton.tonal(onPressed: () => aller('code'), child: Text(context.t.onbRejoindreFoyer))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ecran(BuildContext context, String titre, List<Widget> contenu) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: busy ? null : retour),
        title: Text(titre),
        bottom: busy ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...contenu,
          if (erreur != null) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.circleAlert, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(erreur!, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _intro(BuildContext context, String texte) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(texte, style: Theme.of(context).textTheme.bodyLarge),
  );

  Widget _bouton(String label, VoidCallback onPressed, {required String identifier}) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Semantics(
      identifier: identifier,
      child: FilledButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
        label: Text(label),
      ),
    ),
  );
}
