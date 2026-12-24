import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'avis_foyer.dart';
import 'deck.dart';
import 'page_deck.dart';

// Le catalogue en cartes, chaque membre de son côté (GET /decouvrir) : à droite j'aime, à gauche je passe ; les boutons font pareil (WCAG 2.5.7)
// et la dernière réponse s'annule (Annuler, sous le pouce).
// « Cette semaine » aime et choisit la recette dans la semaine affichée ; en partant, les J'aime comblent ce qui manque à la semaine à préparer. En accueil, un deck de 15 cartes qu'on peut passer.
class Decouvrir extends StatefulWidget {
  const Decouvrir({super.key, this.taille = 10, this.onFini});

  final int taille;
  // l'accueil d'un membre : « Plus tard » et la fin du deck appellent onFini au lieu de fermer la page
  final VoidCallback? onFini;

  bool get accueil => onFini != null;

  @override
  State<Decouvrir> createState() => _DecouvrirState();
}

class _DecouvrirState extends State<Decouvrir> {
  List<Json>? cartes;
  int i = 0;
  String? erreur;
  final _deck = GlobalKey<DeckState>();
  // la dernière réponse, tant qu'elle peut s'annuler (pas après la fête d'un match)
  (Json, String)? _dernier;
  // l'envoi de la dernière réponse : l'annulation l'attend, sinon son DELETE pourrait doubler le PUT
  Future<void>? _envoi;
  // les J'aime de cette visite : en partant, ils complètent la semaine à préparer
  final _aimees = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    final s = AppScope.of(context);
    final t = context.t;
    setState(() {
      cartes = null;
      erreur = null;
      i = 0;
      _dernier = null;
    });
    try {
      final r = List<Json>.from(await s.guard(() => s.api.get('/decouvrir?n=${widget.taille}')) as List);
      if (!mounted) return;
      // rien à montrer à l'arrivée : l'accueil ne s'attarde pas sur un deck vide
      if (r.isEmpty && widget.accueil) {
        widget.onFini!();
        return;
      }
      setState(() => cartes = r);
    } on ApiError catch (e) {
      if (mounted) setState(() => erreur = e.toString());
    } on Exception {
      if (mounted) setState(() => erreur = t.pasDeConnexion);
    }
  }

  void _fermer() => widget.accueil ? widget.onFini!() : Navigator.pop(context);

  void _lancer(String reponse) => _deck.currentState?.lancer(reponse);

  // passe, aime, ou aime et choisit pour la semaine affichée, une fois la carte sortie ; la suivante arrive sans attendre le serveur
  Future<void> _repondre(String reponse) async {
    final s = AppScope.of(context);
    final t = context.t;
    final r = cartes![i];
    final reponse0 = (r, reponse);
    setState(() {
      i++;
      _dernier = reponse0;
    });
    final suite = i < cartes!.length ? t.recSuivante(cartes![i]['nom'] as String) : '';
    final dit = switch (reponse) {
      'semaine' => t.recAjouteeSemaine(r['nom'] as String),
      'aime' => t.recAimee,
      _ => t.recPassee,
    };
    // la carte qui avait le focus TalkBack a disparu : on dit ce qui s'est passé et ce qui vient
    annoncer('$dit.$suite');
    final envoi = run(context, () async {
      final premier = await s.donnerAvis(r, reponse == 'passe' ? 'passe' : 'aime');
      if (reponse == 'aime') _aimees.add(r['id'] as String);
      if (reponse == 'semaine') {
        final pas = (s.semaineDe(s.cible)?['pas'] as num?)?.round() ?? 2;
        await s.choisir(s.cible, r['id'] as String, 2 * pas);
      }
      // pas de fête pour une carte annulée entre-temps
      if (premier && mounted && identical(_dernier, reponse0)) {
        setState(() => _dernier = null);
        await feterMatch(context, r);
      }
    });
    _envoi = envoi;
    await envoi;
  }

  // la carte revient sur la pile et l'avis est retiré (la recette aussi de la semaine si elle y avait été mise)
  Future<void> _annuler() async {
    final dernier = _dernier;
    // une carte encore en train de sortir : sa réponse n'est pas encore donnée
    if (dernier == null || (_deck.currentState?.occupe ?? false)) return;
    final (r, reponse) = dernier;
    final s = AppScope.of(context);
    final t = context.t;
    HapticFeedback.selectionClick();
    setState(() {
      i--;
      _dernier = null;
    });
    _deck.currentState?.revenirDe(reponse);
    annoncer(t.recRevient(r['nom'] as String));
    await _envoi;
    var ok = false;
    if (!mounted) return;
    await run(context, () async {
      await s.donnerAvis(r, null);
      _aimees.remove(r['id']);
      if (reponse == 'semaine') await s.choisir(s.cible, r['id'] as String, 0);
      ok = true;
    });
    // le serveur garde la réponse : la carte repart, l'annulation reste possible
    if (!ok && mounted) {
      setState(() {
        i++;
        _dernier = dernier;
      });
    }
  }

  // la semaine à préparer, pas encore planifiée ; en accueil, elle sera proposée juste après à partir de ces goûts
  bool _aPreparer(AppState s, String id) => !widget.accueil && s.semaineDe(id) != null && s.semaineDe(id)!['menu'] == null;

  // la cible, ou la suivante quand la cible est déjà planifiée
  String? _semaine(AppState s) => [s.cible, s.prochaine].where((id) => _aPreparer(s, id)).firstOrNull;

  // les plats déjà choisis restent, les J'aime comblent ce qui manque à l'objectif
  void _completer() {
    final s = AppScope.of(context);
    final semaine = _semaine(s);
    if (_aimees.isEmpty || semaine == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    run(context, () async {
      final ajoutees = await s.completer(semaine);
      messenger.showSnackBar(
        snack(
          ajoutees.isEmpty
              ? t.recSemaineComplete
              : t.recAjouteesSemaine(ajoutees.length, ajoutees.join(', ')),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final pourLaSemaine = _aPreparer(s, s.cible);
    final cartes = this.cartes;
    final carte = cartes != null && i < cartes.length && erreur == null;
    final Widget corps;
    if (erreur != null) {
      corps = _Arret(
        erreur!,
        actions: [widget.accueil ? FilledButton(onPressed: widget.onFini, child: Text(t.continuer)) : FilledButton(onPressed: _charger, child: Text(t.recReessayer))],
      );
    } else if (cartes == null) {
      corps = const Center(child: CircularProgressIndicator());
    } else if (i >= cartes.length) {
      // moins de cartes que demandé : le catalogue est vu en entier pour l'instant
      final epuise = cartes.length < widget.taille;
      corps = _Arret(
        widget.accueil
            ? t.recNoteAccueil
            : epuise
            ? (cartes.isEmpty ? t.recPlusDeNouvelles : t.recToutesVues)
            : t.recSessionTerminee,
        fini: true,
        actions: [
          Semantics(identifier: 'decouvrir-fin', child: FilledButton(onPressed: _fermer, child: Text(widget.accueil ? t.recCestParti : t.recRetourRecettes))),
          if (!widget.accueil && !epuise) Semantics(identifier: 'decouvrir-encore', child: OutlinedButton(onPressed: _charger, child: Text(t.recEncoreN(widget.taille)))),
          if (_dernier != null) Semantics(identifier: 'decouvrir-revenir', child: TextButton(style: TextButton.styleFrom(minimumSize: const Size(64, 48)), onPressed: _annuler, child: Text(t.recRevenirCarte))),
        ],
      );
    } else {
      corps = Deck(
        key: _deck,
        cartes: cartes,
        i: i,
        semaine: pourLaSemaine,
        carte: (r) => PageDeck(r, precedente: _avant(r), accueil: widget.accueil),
        onReponse: _repondre,
      );
    }
    return PopScope(
      onPopInvokedWithResult: (sortie, _) {
        if (sortie) _completer();
      },
      child: Scaffold(
        backgroundColor: Teinte.menthe.de(context),
        extendBody: true,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          automaticallyImplyLeading: !widget.accueil,
          titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface),
          titleSpacing: widget.accueil ? 20 : 0,
          title: Text(carte ? (widget.accueil ? t.recTesGoutsSur : t.recDecouvrirSur)(i + 1, cartes.length) : (widget.accueil ? t.recTesGouts : t.recDecouvrir)),
          actions: [
            if (widget.accueil && carte) Semantics(identifier: 'decouvrir-plus-tard', child: TextButton(onPressed: widget.onFini, child: Text(t.plusTard))),
          ],
        ),
        body: corps,
        bottomNavigationBar: !carte
            ? null
            : ReponsesDeck(
                onAnnuler: _dernier == null ? null : _annuler,
                onReponse: _lancer,
                semaine: pourLaSemaine,
              ),
      ),
    );
  }

  // la carte déjà répondue juste avant celle-ci : sa cocotte refermée dépasse encore à gauche
  String? _avant(Json r) {
    final k = cartes!.indexOf(r);
    return k > 0 ? cartes![k - 1]['id'] as String : null;
  }
}

// Fin du deck, catalogue épuisé ou échec : une grande cocotte, ce qui s'est passé, la suite.
class _Arret extends StatelessWidget {
  const _Arret(this.texte, {required this.actions, this.fini = false});

  final String texte;
  final List<Widget> actions;
  final bool fini;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (_, c) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight - 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Center(child: fini ? const Cocotte.fermee(email: Email.framboise, largeur: 290, angle: -24) : const Cocotte(email: Email.framboise, largeur: 290, angle: -24)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(texte, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineLarge),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: actions),
            ],
          ),
        ),
      ),
    ),
  );
}
