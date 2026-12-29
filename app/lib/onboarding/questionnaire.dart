import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/vient_d_arriver.dart';
import '../core/weeks.dart';
import '../foyer/grille_repas.dart';
import '../foyer/habitudes.dart';
import '../foyer/membres.dart';
import '../foyer/organisation.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'evite.dart';
import 'fin.dart';
import 'question.dart';
import 'table.dart';

// Tant que le foyer n'est pas prêt, ce questionnaire remplace l'accueil. Chaque réponse s'enregistre aussitôt : on peut partir et reprendre.
class Questionnaire extends StatefulWidget {
  const Questionnaire({super.key});

  @override
  State<Questionnaire> createState() => _QuestionnaireState();
}

class _QuestionnaireState extends State<Questionnaire> {
  static const _etapes = 8;
  int etape = 0;
  // la personne dont on règle les repas ; sans choix, la première
  String? _mangeur;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => etape = prefs.getInt(AppScope.of(context).cle('questionnaire-etape')) ?? 0);
    });
  }

  Future<void> aller(int e) async {
    final cle = AppScope.of(context).cle('questionnaire-etape');
    setState(() => etape = e);
    await (await SharedPreferences.getInstance()).setInt(cle, e);
  }

  // le foyer devient prêt : l'accueil prend la place du questionnaire et demande ses premières idées
  Future<void> terminer() async {
    final s = AppScope.of(context);
    await run(context, () async {
      s.premiersGouts = true;
      await s.regler({'pret': true});
      await (await SharedPreferences.getInstance()).remove(s.cle('questionnaire-etape'));
      await s.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final mangeur = s.membre(_mangeur ?? '') ?? s.membres.first;
    final (Teinte? fond, String titre, String? intro, List<Widget> contenu) = switch (etape) {
      0 => (Teinte.radis, t.qPersonnesTitre, t.qPersonnesIntro, const [SizedBox(height: 14), TableDuFoyer()]),
      1 => (null, t.qRegimesTitre, t.qRegimesIntro, [const QuiEviteQuoi(), _note(t.qRegimesPrudence)]),
      2 => (Teinte.pois, t.qJourTitre, null, [const Expanded(child: _Jour()), const JoursOff()]),
      3 => (null, mangeur['id'] == s.me?['membre']?['id'] ? t.qTuManges(mangeur['nom']) : t.qMange(mangeur['nom']), t.qRepasIntro, [_mangeurs(s, mangeur), GrilleRepas(key: ValueKey(mangeur['id']), mangeur)]),
      4 => (Teinte.radis, t.qCoursesTitre, null, const [Expanded(child: CoursesChoix(remplir: true))]),
      5 => (null, t.qEquipementTitre, null, [const EquipementChoix(), _note(t.regEquipementAide)]),
      6 => (Teinte.ciel, t.qOrganisationTitre(jours[s.jourSession - 1]), null, const [Expanded(child: Organisation(remplir: true))]),
      _ => (Teinte.pois, t.qFinTitre, null, const [Expanded(child: FinQuestions())]),
    };
    final derniere = etape == _etapes - 1;
    return PopScope(
      canPop: etape == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) aller(etape - 1);
      },
      child: PageEtape(
        // chaque étape repart du haut
        key: ValueKey(etape),
        rang: etape + 1,
        total: _etapes,
        titre: titre,
        intro: intro,
        fond: fond,
        onRetour: etape == 0 ? null : () => aller(etape - 1),
        contenu: contenu,
        pied: etape == 3 ? _total(s) : null,
        action: VientDArriver(
          child: Semantics(
            key: ValueKey(derniere),
            identifier: derniere ? 'questionnaire-terminer' : 'questionnaire-suivant',
            child: FilledButton(onPressed: derniere ? terminer : () => aller(etape + 1), child: Text(derniere ? t.qCestParti : t.suivant)),
          ),
        ),
      ),
    );
  }

  Widget _note(String texte) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
    child: Text(texte, style: Theme.of(context).textTheme.bodyMedium),
  );

  // seul, on répond pour soi ; à plusieurs, un mot par personne
  Widget _mangeurs(AppState s, Json mangeur) => s.membres.length < 2
      ? const SizedBox()
      : Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: ChoixMots<String>(
            [for (final m in s.membres) (valeur: m['id'] as String, texte: m['nom'] as String, id: 'repas-de-${repere(m['nom'])}', lu: null)],
            choisis: {mangeur['id']},
            onChoisir: (id) => setState(() => _mangeur = id),
          ),
        );

  Widget _total(AppState s) {
    final n = portionsParSemaine(s.membres, joursOffDe(s.reglages));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Semantics(
        liveRegion: true,
        child: Text(
          s.membres.length < 2 ? context.t.qPortionsParSemaine(n) : context.t.qPortionsAPlusieurs(n, s.membres.length),
          textAlign: TextAlign.center,
          textScaler: echelleTitre(context),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 19),
        ),
      ),
    );
  }
}

// Le jour de la session, et une grande cocotte qui déborde vers les jours sans elle
class _Jour extends StatelessWidget {
  const _Jour();

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      children: [
        if (!texteAgrandi(context))
          const Positioned(
            right: -48,
            top: 118,
            child: Cocotte(email: Email.sapin, largeur: 290, angle: -24, contenu: IngredientsDessines(['white-rice-bowl', 'red-bell-pepper', 'chicken-breast-raw', 'parsley'])),
          ),
        const Padding(padding: EdgeInsets.only(bottom: 130), child: JourSession(placeADroite: 192)),
      ],
    ),
  );
}
