import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/api.dart';
import '../core/ecran_vide.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/repas_du_jour.dart' show nomCourt;
import 'attente.dart';
import 'bande_recettes.dart';
import 'doses_etape.dart';
import 'etape.dart';
import 'feuilles.dart';
import 'fin_session.dart';
import 'gestes.dart';
import 'minuteurs.dart';
import 'recette_cuisine.dart';
import 'session.dart';

// La session, plein écran depuis Semaine : écran allumé, pas de barre d'onglets sous les doigts mouillés.
Future<void> ouvrirCuisine(BuildContext context) {
  final s = AppScope.of(context);
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: const CuisinePage())));
}

// Une recette à la fois, choisie dans la bande sous l'en-tête ; n'importe qui coche n'importe quelle étape, dans n'importe quel ordre.
class CuisinePage extends StatefulWidget {
  const CuisinePage({super.key});

  @override
  State<CuisinePage> createState() => _CuisinePageState();
}

class _CuisinePageState extends State<CuisinePage> {
  Timer? poll;
  EtapesEnAttente? _attente;
  final Set<int> _enEnvoi = {};
  // la recette finie dont on revoit les étapes, pour en rouvrir une cochée par erreur
  String? _revue;
  // le bouton du bas change de sens sous le doigt : un second toucher dans la foulée cocherait une étape jamais lue
  Timer? _repos;
  bool _fige = false;

  void _reposer() {
    _repos?.cancel();
    _fige = true;
    _repos = Timer(const Duration(milliseconds: 600), () => _fige = false);
  }

  VoidCallback _unToucher(VoidCallback action) => () {
    if (_fige) return;
    _reposer();
    action();
  };

  @override
  void initState() {
    super.initState();
    // l'avancée de l'autre relue toutes les 8 s, après l'envoi de ce qui attend
    poll = Timer.periodic(const Duration(seconds: 8), (_) => _synchroniser());
    WakelockPlus.enable().catchError((_) {}); // pas de plugin sous flutter test
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_attente != null) return;
    _attente = AppScope.of(context).etapes
      ..addListener(_relireAttente)
      ..onRefus = _direRefus;
    unawaited(_synchroniser());
  }

  void _direRefus(String erreur) => ScaffoldMessenger.of(context).showSnackBar(snack(erreur, dessus: 52));

  void _relireAttente() => setState(() {});

  Future<void> _synchroniser() async {
    // page fermée entre-temps, Semaine montre quand même ce qui vient de partir
    final s = AppScope.of(context);
    await _attente!.envoyer();
    await s.loadWeek().catchError((_) {});
  }

  @override
  void dispose() {
    poll?.cancel();
    _repos?.cancel();
    _attente?.removeListener(_relireAttente);
    // rouverte pendant qu'elle se fermait, la cuisine a déjà donné le sien
    if (_attente?.onRefus == _direRefus) _attente?.onRefus = null;
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final menu = s.week?['menu'] as Json? ?? const {};
    final a = Avancee(
      steps: List<Json>.from(menu['session'] ?? const []),
      plats: parJourDeCuisson(List<Json>.from(menu['plats'] ?? const [])),
      minuteurs: s.minuteurs,
      moi: s.me?['membre']?['nom'] as String?,
      horloge: () => s.maintenant,
      enAttente: (n) => _attente!.pour(n),
    );
    final platActifId = (a.plat(s.platCuisine) != null ? s.platCuisine : null) ?? a.proposee() ?? a.plats.firstOrNull?['id'] as String?;
    final plat = a.plat(platActifId);
    void choisir(String id) => setState(() {
      s.platCuisine = id;
      // la session finie se revoit d'une recette à l'autre ; sinon une recette finie le dit d'abord
      _revue = a.terminee ? id : null;
    });
    // sur sa dernière étape : c'est souvent elle
    void revoir(String id) => setState(() {
      s.platCuisine = _revue = id;
      s.vueCuisine[id] = a.etapesDe(id).length - 1;
    });
    final revue = _revue != null && _revue == platActifId;

    final Widget corps;
    Widget? barre;
    String? sousTitre;
    var dansLaCocotte = false;
    if (a.steps.isEmpty || plat == null) {
      corps = EcranVide(titre: context.t.cuiRienTitre, texte: context.t.cuiEtapesIci, fond: Teinte.ciel, email: Email.framboise);
    } else if (a.terminee && !revue) {
      corps = SessionTerminee(a.plats, List<Json>.from(s.week?['etiquettes'] ?? const []), onRevoir: () => revoir(platActifId!));
      barre = _bas(Semantics(identifier: 'voir-repas', child: FilledButton(onPressed: _unToucher(() => Navigator.of(context).pop()), child: Text(context.t.cuiVoirRepas, textAlign: TextAlign.center))));
    } else {
      final id = plat['id'] as String;
      final globaux = a.etapesDe(id);
      final facteur = _facteur(s, plat);
      final enregistree = s.vueCuisine[id];
      final vue = globaux.isEmpty
          ? 0
          : (enregistree != null && enregistree < globaux.length ? enregistree : globaux.indexWhere((i) => !a.fait(i)).clamp(0, globaux.length - 1));
      void voir(int local) => setState(() => s.vueCuisine[id] = local);
      if (globaux.every(a.fait) && !revue) {
        corps = RecetteTerminee(plat, onRevoir: globaux.isEmpty ? null : () => revoir(id));
      } else {
        final step = a.steps[globaux[vue]];
        sousTitre = context.t.cuiEtapeSur(vue + 1, globaux.length, step['min'] as num);
        dansLaCocotte = dePres(context, dosesDe(step, facteur, s.icones));
        corps = RecetteCuisine(
          key: ValueKey(id),
          a: a,
          plat: plat,
          facteur: facteur,
          vue: vue,
          onVue: voir,
          // lié à son étape : la barre du bas ne propose plus de le relancer
          onMinuteur: (local, min) => _demarrer(s, traduction.cuiMinuteurNom(plat['nom'] as String, local + 1), min, plat: id, etape: globaux[local] + 1),
          onSynchroniser: () => unawaited(_synchroniser()),
        );
      }
      barre = _barre(s, a, plat, globaux, vue, voir, choisir);
    }

    final enSession = plat != null && a.steps.isNotEmpty && (!a.terminee || revue);
    // toute la page prend le fond de la recette : on sait où on est sans lire
    final fond = enSession ? couleursDe(plat['id'] as String).fond.de(context) : null;
    final textes = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: fond,
      appBar: AppBar(
        backgroundColor: fond,
        titleSpacing: 0,
        toolbarHeight: MediaQuery.textScalerOf(context).scale(10) > 11 ? 92 : 64,
        title: enSession
            ? MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(plat['nom'] as String, maxLines: sousTitre == null ? 2 : 1, overflow: TextOverflow.ellipsis, style: textes.titleMedium),
                    if (sousTitre != null) Text(sousTitre, maxLines: 2, style: textes.bodyMedium),
                  ],
                ),
              )
            : Text(context.t.cuiTitre),
        actions: [if (enSession) _ingredients(s, plat)],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (enSession)
            BandeRecettes(
              a: a,
              actif: plat['id'] as String,
              onChoisir: choisir,
              onAnnuler: (m) => annulerMinuteur(context, m, enCuisine: true),
              quand: (p) => switch ((p['jour_cuisson'], s.week)) {
                (final int j, final Json w) => context.t.jourSoir(jourDe(w, j)),
                _ => null,
              },
            ),
          BandeauMinuteurs(
            // une cocotte ne porte qu'un compte à rebours : les autres se lisent ici
            montrer: (m) => !enSession || a.minuteurDe(m['plat'] as String? ?? '')?['id'] != m['id'] || a.plat(m['plat'] as String?) == null,
            onOuvrir: (m) => setState(() {
              if (m['plat'] case final String id) {
                s.platCuisine = id;
                final local = a.etapesDe(id).indexOf((m['etape'] as int? ?? 0) - 1);
                if (local >= 0) s.vueCuisine[id] = local;
              }
            }),
            // la cuisson finie, sa recette passe devant, à sa prochaine étape
            onArrete: (m) {
              if (m['plat'] case final String id when id != platActifId) {
                _passerA(s, a, id, depuis: platActifId);
              } else if (m['plat'] case final String id) {
                setState(() => s.vueCuisine.remove(id));
              }
            },
          ),
          Expanded(child: corps),
        ],
      ),
      bottomNavigationBar: barre == null ? null : SurCreme(actif: dansLaCocotte, child: barre),
    );
  }

  Widget _bas(Widget bouton) => SafeArea(
    top: false,
    child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: SizedBox(width: double.infinity, child: bouton)),
  );

  num _facteur(AppState s, Json plat) {
    final recette = s.recette(plat['id']) ?? s.recetteNommee(plat['nom']);
    return (plat['portions'] as num) / ((recette?['portions'] as num?) ?? (plat['portions'] as num));
  }

  Widget _ingredients(AppState s, Json plat) {
    final recette = s.recette(plat['id']) ?? s.recetteNommee(plat['nom']);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LienSouligne(context.t.cuiIngredients, id: 'cuisine-ingredients', onTap: () => ouvrirIngredients(context, plat, recette, facteur: _facteur(s, plat), rapport: s.week?['rapport'] as Json?)),
      ),
    );
  }

  // Changement de recette que l'app décide (cuisson lancée, minuteur arrêté) : annoncé, et « Rester » ramène où on était.
  void _passerA(AppState s, Avancee a, String id, {required String? depuis}) {
    final vue = depuis == null ? null : s.vueCuisine[depuis];
    setState(() {
      s.platCuisine = id;
      s.vueCuisine.remove(id);
    });
    if (depuis == null) return;
    // à la suite des autres messages, sans les effacer
    ScaffoldMessenger.of(context).showSnackBar(
      snack(
        context.t.cuiTuPassesA(a.plat(id)?['nom'] as String? ?? ''),
        action: SnackBarAction(
          label: context.t.cuiRester,
          onPressed: () => setState(() {
            s.platCuisine = depuis;
            if (vue != null) s.vueCuisine[depuis] = vue;
          }),
        ),
        dessus: 52,
      ),
    );
  }

  Widget? _barre(AppState s, Avancee a, Json plat, List<int> globaux, int vue, void Function(int) voir, void Function(String) choisir) {
    final id = plat['id'] as String;
    final finie = globaux.every(a.fait) && _revue != id;
    final suivante = a.plat(a.proposee(sauf: id));
    if (finie) {
      if (suivante == null) return null;
      return barreEtape(context, fait: true, envoi: false, onTerminer: () {}, onDefaire: () {}, suivante: suivante['nom'] as String, onSuivante: _unToucher(() => choisir(suivante['id'] as String)));
    }
    final i = globaux[vue];
    final prochaine = [...globaux.skip(vue + 1), ...globaux.take(vue)].where((g) => !a.fait(g)).firstOrNull;
    return barreEtape(
      context,
      fait: a.fait(i),
      envoi: _enEnvoi.contains(i),
      onTerminer: _unToucher(() => _terminer(s, a, globaux, vue, id)),
      onDefaire: _unToucher(() {
        _revue = null;
        _envoyer(s, i, false);
      }),
      // une cuisson déjà lancée ne se relance pas : sonnée, l'étape se termine
      minuteur: a.minuteurLie(i) == null ? minuteurFinal(a.steps[i]) : null,
      onLancer: _unToucher(() => _lancer(s, a, plat, i, vue)),
      enCuisson: a.cuisson(i) != null,
      autre: suivante == null ? null : nomCourt(suivante['nom'] as String),
      onAutre: suivante == null ? null : _unToucher(() => choisir(suivante['id'] as String)),
      onEtapeSuivante: prochaine == null ? null : _unToucher(() => voir(globaux.indexOf(prochaine))),
    );
  }

  Future<bool> _envoyer(AppState s, int i, bool valeur) async {
    if (mounted) setState(() => _enEnvoi.add(i));
    final ok = await _attente!.ajouter(i + 1, {'fait': valeur});
    // la relecture avant de rendre la main : l'étape reste faite à l'écran
    await s.loadWeek().catchError((_) {});
    if (mounted) setState(() => _enEnvoi.remove(i));
    return ok;
  }

  // La vue avance tout de suite ; l'envoi au serveur se fait en arrière-plan (erreur affichée par onRefus si ça échoue).
  void _terminer(AppState s, Avancee a, List<int> globaux, int vue, String platId) {
    final i = globaux[vue];
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    final suivant = [...globaux.skip(vue + 1), ...globaux.take(vue)].firstWhere((g) => g != i && !a.fait(g), orElse: () => i);
    setState(() => s.vueCuisine[platId] = globaux.indexOf(suivant));
    // finie avant la sonnerie : son minuteur n'a plus de raison de sonner
    final minuteur = a.minuteurLie(i);
    final enCuisson = a.cuisson(i) != null;
    final arret = minuteur == null ? null : s.arreterMinuteur(minuteur, s.maintenant).catchError((_) {});
    unawaited(() async {
      final ok = await _envoyer(s, i, true);
      if (!mounted) return;
      if (!ok) {
        setState(() => s.vueCuisine[platId] = vue);
        messenger
          ..clearSnackBars()
          ..showSnackBar(snack(t.cuiEtapeNonEnregistree, action: SnackBarAction(label: t.semReessayer, onPressed: () => _terminer(s, a, globaux, vue, platId)), dessus: 52));
        return;
      }
      messenger.showSnackBar(
        snack(
          t.cuiEtapeFaite(vue + 1),
          action: SnackBarAction(
            label: t.annuler,
            onPressed: () async {
              await _envoyer(s, i, false);
              if (mounted) setState(() => s.vueCuisine[platId] = vue);
              if (!enCuisson) return;
              await arret;
              Future<void> remettre() => s.remettreMinuteur(minuteur!);
              // le message survit à la page : « Annuler » marche encore depuis Semaine
              await (mounted ? run(context, remettre) : remettre().catchError((_) {}));
            },
          ),
          // au-dessus des flèches et du bouton, sous la consigne (DessinPuisTexte lui garde sa place) : la suite se lit et se touche tout de suite
          dessus: 52,
        ),
      );
    }());
  }

  // « Enfourner 40 min » : le minuteur part, l'étape attend sa sonnerie, et une autre recette prend la place pendant ce temps.
  Future<void> _lancer(AppState s, Avancee a, Json plat, int i, int vue) async {
    final min = minuteurFinal(a.steps[i]);
    if (min == null) return;
    final id = plat['id'] as String;
    // figé jusqu'à la réponse, puis le temps de voir la nouvelle recette : un réseau lent ne lance pas deux minuteurs
    _repos?.cancel();
    await _demarrer(s, traduction.cuiMinuteurNom(plat['nom'] as String, vue + 1), min, plat: id, etape: i + 1, avantDeProposer: () {
      s.vueCuisine[id] = vue;
      if (a.proposee(sauf: id) case final autre?) _passerA(s, a, autre, depuis: id);
    });
  }

  bool _alarmeProposee = false;

  // Sans les notifications, le minuteur est muet ; sans l'autorisation des alarmes, Android peut retarder la sonnerie écran éteint : proposé une fois, au premier minuteur.
  // avantDeProposer : ce qui doit s'afficher avant la proposition (le changement de recette d'une cuisson lancée)
  Future<void> _demarrer(AppState s, String nom, int min, {String? plat, int? etape, VoidCallback? avantDeProposer}) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    await run(context, () => s.demarrerMinuteur(nom, min, plat: plat, etape: etape));
    if (!mounted) return;
    _reposer();
    avantDeProposer?.call();
    final rappels = s.rappels;
    if (rappels == null || _alarmeProposee) return;
    // qui a rejoint le foyer n'a jamais vu la demande d'Android : sans elle, rien ne sonne app fermée
    if (!await rappels.permis() && !await rappels.demanderPermission()) {
      _alarmeProposee = true;
      messenger.showSnackBar(snack(t.cuiNotificationsBloquees, duration: const Duration(seconds: 8), dessus: 52));
      return;
    }
    if (await rappels.minuteursALHeure()) return;
    _alarmeProposee = true;
    messenger.showSnackBar(
      snack(
        t.cuiAlarmes,
        action: SnackBarAction(label: t.cuiAutoriser, onPressed: rappels.autoriserMinuteursALHeure),
        duration: const Duration(seconds: 8),
        dessus: 52,
      ),
    );
  }
}
