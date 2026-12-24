import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'changements_sejour.dart';
import 'dates_sejour.dart';
import 'qui_vient.dart';

enum _Mode { prevoir, modifier, dater }

// Où, de quand à quand, qui vient. La même page change les dates d'un séjour, ou en donne à un foyer déjà relié.
class PageSejour extends StatefulWidget {
  const PageSejour.prevoir({super.key}) : _mode = _Mode.prevoir;
  const PageSejour.modifier({super.key}) : _mode = _Mode.modifier;
  const PageSejour.dater({super.key}) : _mode = _Mode.dater;

  final _Mode _mode;

  @override
  State<PageSejour> createState() => _PageSejourState();
}

class _PageSejourState extends State<PageSejour> {
  final nom = TextEditingController();
  late RepasDate debut, fin;
  // ceux de la maison qui restent ; tout le monde part par défaut
  final Set<String> restent = {};
  final List<Json> invites = [];
  // pour un foyer déjà relié : à qui correspond chaque fiche dans la maison
  List<Json>? maison;
  final Map<String, String?> sources = {};
  String? erreur;
  bool envoi = false;
  bool _pret = false;

  bool get prevoir => widget._mode == _Mode.prevoir;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pret) return;
    _pret = true;
    final s = AppScope.of(context);
    final m = s.maintenant;
    // le prochain week-end, du vendredi soir au dimanche soir
    final vendredi = DateTime(m.year, m.month, m.day + 1 + (DateTime.friday - m.weekday - 1 + 7) % 7);
    debut = s.sejour?.debut ?? (jour: vendredi, moment: 'soir');
    fin = s.sejour?.fin ?? (jour: DateTime(vendredi.year, vendredi.month, vendredi.day + 2), moment: 'soir');
    if (!prevoir) nom.text = '${s.me!['foyer']['nom']}';
    if (widget._mode == _Mode.dater) _lireLaMaison(s);
  }

  Future<void> _lireLaMaison(AppState s) => run(context, () async {
    final gens = List<Json>.from((await s.api.get('/foyer/sejour') as Json)['maison'] as List);
    if (!mounted) return;
    setState(() {
      maison = gens;
      for (final m in s.membres) {
        sources[m['id'] as String] = gens.where((g) => '${g['nom']}'.toLowerCase().trim() == '${m['nom']}'.toLowerCase().trim()).firstOrNull?['id'] as String?;
      }
    });
  });

  @override
  void dispose() {
    nom.dispose();
    super.dispose();
  }

  void _dates(RepasDate d, RepasDate f, {required bool debutChange}) => setState(() {
    debut = d;
    // le dernier repas suit le premier plutôt que de le précéder
    fin = debutChange && creneau(f.jour, f.moment) < creneau(d.jour, d.moment) ? (jour: DateTime(d.jour.year, d.jour.month, d.jour.day + 2), moment: f.moment) : f;
    erreur = null;
  });

  Future<void> _envoyer() async {
    final t = context.t;
    if (nom.text.trim().isEmpty) return setState(() => erreur = t.sejLieuVide);
    if (creneau(fin.jour, fin.moment) < creneau(debut.jour, debut.moment)) return setState(() => erreur = t.sejOrdre);
    final s = AppScope.of(context);
    final navigateur = Navigator.of(context);
    final dates = {'nom': nom.text.trim(), 'debut': repasJson(debut), 'fin': repasJson(fin)};
    setState(() => envoi = true);
    await run(context, () async {
      if (prevoir) {
        final moi = s.me!['membre']['id'];
        final r = await s.guard(() => s.api.post('/moi/sejours', {...dates, 'membres': [for (final m in s.membres) if (m['id'] != moi && !restent.contains(m['id'])) m['id']], 'invites': invites})) as Json;
        await s.selecteur!.prevoir(r);
        navigateur.pop<BilanSejour>((titre: t.sejPrevu(nom.text.trim()), chevauche: List<Json>.from(r['chevauche'] as List), changements: changementsDici(s)));
        return;
      }
      final r = await s.guard(() => s.api.put('/foyer/sejour', {...dates, 'personnes': [for (final MapEntry(:key, :value) in sources.entries) if (value != null) {'membre': key, 'source': value}]})) as Json;
      await _fini(s, navigateur, t.sejChange, r);
    });
    if (mounted) setState(() => envoi = false);
  }

  Future<void> _annuler() async {
    final t = context.t;
    final s = AppScope.of(context);
    final navigateur = Navigator.of(context);
    if (!await confirmer(context, titre: t.sejAnnulerTitre, texte: t.sejAnnulerTexte, action: t.sejAnnuler, garder: t.sejGarder) || !mounted) return;
    await run(context, () async => _fini(s, navigateur, t.sejAnnuleTitre, await s.guard(() => s.api.post('/foyer/sejour/annuler')) as Json));
  }

  Future<void> _fini(AppState s, NavigatorState navigateur, String titre, Json r) async {
    await s.refresh();
    navigateur.pop<BilanSejour>((titre: titre, chevauche: List<Json>.from(r['chevauche'] as List), changements: List<Json>.from(r['changements'] as List)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final pois = Teinte.pois.de(context);
    return Scaffold(
      // le vert de « Qui vient ? » descend jusqu'au bouton
      backgroundColor: pois,
      body: SafeArea(
        bottom: false,
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  ColoredBox(
                    color: theme.colorScheme.surface,
                    child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      if (MediaQuery.textScalerOf(context).scale(10) <= 13) const Positioned(top: -58, right: -48, child: Cocotte(email: Email.cobalt, largeur: 176, angle: -24)),
                      Padding(
                        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-12, 0), child: const BackButton())),
                            const SizedBox(height: 20),
                            Semantics(
                              header: true,
                              child: Text(
                                switch (widget._mode) {
                                  _Mode.prevoir => t.sejOu,
                                  _Mode.modifier => t.sejModifier,
                                  _Mode.dater => t.sejDater,
                                },
                                textScaler: echelleTitre(context),
                                style: theme.textTheme.displayMedium,
                              ),
                            ),
                            GrandChamp(controller: nom, label: t.sejLieu, id: 'champ-lieu', erreur: erreur, indice: t.sejLieuExemple, autofocus: false, longueurMax: 200, onChanged: (_) => erreur == null ? null : setState(() => erreur = null)),
                            ChampRepas(id: 'debut', question: t.sejPremierRepas, valeur: debut, onChange: (d) => _dates(d, fin, debutChange: true)),
                            ChampRepas(id: 'fin', question: t.sejDernierRepas, valeur: fin, auPlusTot: debut.jour, onChange: (f) => _dates(debut, f, debutChange: false)),
                          ],
                        ),
                      ),
                    ],
                    ),
                  ),
                  ColoredBox(
                    color: pois,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: switch (widget._mode) {
                        _Mode.prevoir => QuiVient(restent: restent, invites: invites, onChange: () => setState(() {})),
                        _Mode.dater => QuiEstQui(maison: maison, sources: sources, onChange: () => setState(() {})),
                        _Mode.modifier => s.sejour?.annule == true ? Text(t.sejAnnuleAide, style: theme.textTheme.bodyLarge) : LienSouligne(t.sejAnnuler, id: 'annuler-sejour', onTap: _annuler),
                      },
                    ),
                  ),
                ],
              ),
            ),
            ColoredBox(
              color: pois,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: Semantics(
                    identifier: 'enregistrer-sejour',
                    child: FilledButton(onPressed: envoi || (widget._mode == _Mode.dater && maison == null) ? null : _envoyer, child: Text(prevoir ? t.sejPrevoirAction : t.enregistrer)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
