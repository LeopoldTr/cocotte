import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/semaine_page.dart';
import 'avis_foyer.dart';
import 'deck.dart';
import 'filtres.dart';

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
    final theme = Theme.of(context);
    final t = context.t;
    final pourLaSemaine = _aPreparer(s, s.cible);
    final cartes = this.cartes;
    final Widget corps;
    if (erreur != null) {
      corps = Center(
        child: EmptyCard(
          erreur!,
          pose: Pose.oups,
          action: widget.accueil
              ? FilledButton(onPressed: widget.onFini, child: Text(t.continuer))
              : FilledButton(onPressed: _charger, child: Text(t.recReessayer)),
        ),
      );
    } else if (cartes == null) {
      corps = const Center(child: CircularProgressIndicator());
    } else if (i >= cartes.length) {
      // moins de cartes que demandé : le catalogue est vu en entier pour l'instant
      final epuise = cartes.length < widget.taille;
      corps = Center(
        child: EmptyCard(
          widget.accueil
              ? t.recNoteAccueil
              : epuise
              ? (cartes.isEmpty ? t.recPlusDeNouvelles : t.recToutesVues)
              : t.recSessionTerminee,
          pose: Pose.bravo,
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!widget.accueil && !epuise)
                Semantics(identifier: 'decouvrir-encore', child: OutlinedButton(onPressed: _charger, child: Text(t.recEncoreN(widget.taille)))),
              if (_dernier != null)
                Semantics(identifier: 'decouvrir-revenir', child: TextButton(onPressed: _annuler, child: Text(t.recRevenirCarte))),
              Semantics(
                identifier: 'decouvrir-fin',
                child: FilledButton(onPressed: _fermer, child: Text(widget.accueil ? t.recCestParti : t.recRetourRecettes)),
              ),
            ],
          ),
        ),
      );
    } else {
      corps = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.accueil)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(t.recDisCeQuiTente, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
            ),
          Text(t.recCarteSur(i + 1, cartes.length), style: theme.textTheme.labelLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Expanded(
            child: Deck(key: _deck, cartes: cartes, i: i, semaine: pourLaSemaine, carte: _Carte.new, onReponse: _repondre),
          ),
          const SizedBox(height: 16),
          // une colonne par réponse : les légendes françaises, longues en grand texte, passent à la ligne au lieu de déborder
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // toujours là, sous le pouce, grisé tant qu'il n'y a rien à reprendre
              Expanded(child: _Reponse(t.annuler, LucideIcons.undo2, 'decouvrir-annuler', _dernier == null ? null : _annuler, discret: true)),
              Expanded(child: _Reponse(t.recPasser, LucideIcons.x, 'decouvrir-passer', () => _lancer('passe'))),
              Expanded(child: _Reponse(t.recJaime, LucideIcons.heart, 'decouvrir-aime', () => _lancer('aime'), principale: true)),
              if (pourLaSemaine) Expanded(child: _Reponse(t.recCetteSemaine, LucideIcons.calendarCheck, 'decouvrir-semaine', () => _lancer('semaine'))),
            ],
          ),
        ],
      );
    }
    return PopScope(
      onPopInvokedWithResult: (sortie, _) {
        if (sortie) _completer();
      },
      child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.accueil,
        title: Text(widget.accueil ? t.recTesGouts : t.recDecouvrir),
        actions: [
          if (widget.accueil && cartes != null && i < cartes.length)
            Semantics(identifier: 'decouvrir-plus-tard', child: TextButton(onPressed: widget.onFini, child: Text(t.plusTard))),
        ],
      ),
      body: SafeArea(
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: corps),
      ),
      ),
    );
  }
}

// Un bouton rond légendé : la légende se voit, le tooltip la lit (pas deux fois sous TalkBack)
class _Reponse extends StatelessWidget {
  const _Reponse(this.texte, this.icone, this.identifier, this.onPressed, {this.principale = false, this.discret = false});

  final String texte;
  final IconData icone;
  final String identifier;
  final VoidCallback? onPressed;
  final bool principale;
  // Annuler : un simple bouton contour, pour ne pas peser autant qu'une réponse
  final bool discret;

  @override
  Widget build(BuildContext context) {
    final bouton = principale
        ? IconButton.filled(iconSize: 32, tooltip: texte, icon: Icon(icone), onPressed: onPressed)
        : discret
        ? IconButton.outlined(iconSize: 24, tooltip: texte, icon: Icon(icone), onPressed: onPressed)
        : IconButton.filledTonal(iconSize: 32, tooltip: texte, icon: Icon(icone), onPressed: onPressed);
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Semantics(identifier: identifier, child: bouton),
        ExcludeSemantics(child: Text(texte, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelLarge)),
      ],
    );
  }
}

class _Carte extends StatelessWidget {
  const _Carte(this.r);

  final Json r;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => ouvrirRecette(context, r['id'] as String),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: LayoutBuilder(builder: (_, c) => IllustrationRecette(r['id'] as String, largeur: c.maxWidth, ratio: c.maxWidth / c.maxHeight))),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  if (r['avis_foyer'] == 'a_convaincre') BadgeFoyer(r),
                  Text(r['nom'] as String, style: theme.textTheme.headlineSmall),
                  if ((r['description'] as String? ?? '').isNotEmpty)
                    Text(r['description'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  Row(
                    spacing: 8,
                    children: [
                      Drapeau(r['cuisine'], size: 20),
                      Flexible(child: Text(r['cuisine'] as String, style: theme.textTheme.bodyLarge)),
                    ],
                  ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      _Info(Picto.minuteur, duree(dureeRecette(r))),
                      _Info(Picto.budget, context.t.recPrixParPortion(euros(r['cout_portion'] as num))),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icone, this.texte);

  final Picto icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [PictoImage(icone, taille: 20), Text(texte, style: style)],
    );
  }
}
