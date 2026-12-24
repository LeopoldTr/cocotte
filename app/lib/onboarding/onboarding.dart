import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/cocotte.dart';
import '../core/grand_champ.dart';
import '../core/langue.dart';
import '../core/mots.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'accueil.dart';
import 'evite.dart';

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

  String? _langueLue;

  // une erreur déjà écrite est dans l'autre langue
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_langueLue != context.t.localeName) erreur = erreurChamp = null;
    _langueLue = context.t.localeName;
  }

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
  void saisie(String _) {
    if (erreurChamp != null || erreur != null) setState(() => erreurChamp = erreur = null);
  }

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
      try {
        foyer = await widget.api.post('/foyers/personnes', {'code': code.text.trim()}) as Json;
        aller('qui');
      } on ApiError catch (e) {
        if (e.status != 404) rethrow;
        if (mounted) setState(() => erreurChamp = context.t.onbCodeInconnu);
      }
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
      canPop: etape == premiere && !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) retour();
      },
      child: switch (etape) {
        'accueil' => Accueil(onCreer: () => aller('creer'), onRejoindre: () => aller('code')),
        'creer' => _creation(context),
        'code' => PageQuestion(
          titre: context.t.onbCodeTitre,
          fond: Teinte.radis,
          enTete: _langue,
          cocotte: const Cocotte.fermee(email: Email.cobalt, largeur: 210, angle: -30),
          enfants: [
            GrandChamp(
              controller: code,
              label: context.t.onbCodeInvitation,
              id: 'champ-code',
              erreur: erreurChamp ?? erreur,
              correction: false,
              majuscules: TextCapitalization.characters,
              onChanged: saisie,
              onSubmitted: busy ? null : (_) => chercher(),
            ),
            _aide(context, context.t.onbIntroCode),
          ],
          action: _bouton(context.t.onbEntrer, chercher, identifier: 'continuer'),
        ),
        'qui' => _qui(context),
        _ => PageQuestion(
          titre: context.t.onbPrenomTitre,
          cocotte: _pot,
          enTete: _langue,
          enfants: [_prenom(context, nouveau, _nouveau), _aide(context, context.t.onbIntroNouveau)],
          action: _bouton(context.t.onbRejoindreLeFoyer, _nouveau, identifier: 'rejoindre-foyer'),
        ),
      },
    );
  }

  // un lien d'invitation s'ouvre sur le code, sans passer par l'accueil ; avec un foyer, la langue se choisit dans Foyer
  Widget? get _langue => widget.debut == null ? const LienLangue() : null;

  static const _pot = Cocotte(
    email: Email.sapin,
    largeur: 210,
    angle: -30,
    contenu: IngredientsDessines(['chicken-leg-raw', 'chickpeas', 'carrot', 'yellow-onion']),
  );

  Widget _creation(BuildContext context) {
    final t = context.t;
    final autre = widget.debut != null;
    return PageQuestion(
      titre: autre ? t.foyersCreer : t.onbPrenomTitre,
      cocotte: _pot,
      enTete: _langue,
      enfants: [
        // un deuxième foyer se distingue du premier par son nom (« Les Arcs ») ; sans nom, « Foyer de <prénom> »
        if (autre) ...[
          _legende(context, t.onbNomFoyer),
          GrandChamp(controller: nomFoyer, label: t.onbNomFoyer, id: 'champ-nom-nouveau-foyer', indice: t.onbNomFoyerExemple, longueurMax: 200),
          const SizedBox(height: 20),
          _legende(context, t.onbTonPrenom),
        ],
        _prenom(context, prenom, creer, autofocus: !autre),
        _aide(context, t.onbIntroCreer),
      ],
      action: _bouton(t.onbCreerLeFoyer, creer, identifier: 'creer-foyer'),
    );
  }

  Widget _prenom(BuildContext context, TextEditingController champ, VoidCallback valider, {bool autofocus = true}) => GrandChamp(
    controller: champ,
    label: context.t.onbTonPrenom,
    id: 'champ-prenom',
    erreur: erreurChamp ?? erreur,
    autofocus: autofocus,
    remplissage: const [AutofillHints.givenName],
    majuscules: TextCapitalization.words,
    onChanged: saisie,
    onSubmitted: busy ? null : (_) => valider(),
  );

  // une bande et une assiette par personne : on reconnaît la sienne
  Widget _qui(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final membres = List<Json>.from(foyer!['membres']);
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
            Padding(padding: const EdgeInsets.only(left: 4, top: 4), child: Row(spacing: 12, children: [BackButton(onPressed: busy ? null : retour), ?_langue])),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(foyer!['foyer']['nom'], style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Semantics(container: true, header: true, child: Text(t.onbQuiEsTu, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium)),
                  if (erreur != null) Padding(padding: const EdgeInsets.only(top: 12), child: Semantics(liveRegion: true, child: Mention(erreur!))),
                ],
              ),
            ),
            for (final (i, m) in membres.indexed)
              Expanded(child: BandePersonne(
                key: ValueKey('membre-${repere(m['nom'])}'),
                identifier: 'membre-${repere(m['nom'])}',
                fond: fondsPersonnes[i % fondsPersonnes.length],
                assiette: Assiette(
                  liseret: Email.values[(i + 1) % Email.values.length],
                  largeur: 148,
                  enfant: (m['part'] as num? ?? 1) < 1,
                  // rien ne dit encore ce que chacun évite : des légumes, jamais un plat
                  contenu: IngredientsDessines(_legumes[i % _legumes.length]),
                ),
                nom: m['nom'],
                details: [if (m['telephone'] == true) t.onbAutreTelephone],
                onTap: busy ? null : () => reclamer(m),
              )),
            Expanded(child: BandePersonne(
              identifier: 'membre-nouveau',
              fond: null,
              assiette: const Assiette.libre(largeur: 124),
              nom: t.onbPasDansLaListe,
              onTap: busy ? null : () => aller('prenom'),
            )),
          ],
        ),
        ),
        ],
        ),
      ),
    );
  }

  static const _legumes = [
    ['carrot', 'spinach', 'yellow-onion'],
    ['tomato', 'red-bell-pepper', 'red-onion'],
    ['sweet-potato', 'spinach', 'carrot'],
  ];

  Future<void> _nouveau() async {
    if (vide(nouveau, context.t.onbIndiqueTonPrenom)) return;
    await rejoindre({'nom': nouveau.text.trim()});
  }

  Widget _aide(BuildContext context, String texte) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(texte, style: Theme.of(context).textTheme.bodyLarge),
  );

  // deux champs sur la même page : chacun dit ce qu'il attend ; TalkBack le lit déjà dans le champ
  Widget _legende(BuildContext context, String texte) => ExcludeSemantics(child: Text(texte, style: Theme.of(context).textTheme.titleMedium));

  Widget _bouton(String label, VoidCallback onPressed, {required String identifier}) => Semantics(
    identifier: identifier,
    child: FilledButton.icon(
      onPressed: busy ? null : onPressed,
      icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
      label: Text(label),
    ),
  );
}
