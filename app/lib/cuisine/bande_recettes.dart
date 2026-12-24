import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../l10n/l10n.dart';
import 'gestes.dart';
import 'minuteurs.dart';
import 'seconde.dart';
import 'session.dart';

// Une cocotte par recette de la session, toujours sous les yeux : où chacune en est, ce qui cuit et pour combien de temps, où est
// l'autre cuisinier. Un toucher change de recette, un appui long annule son minuteur.
class BandeRecettes extends StatefulWidget {
  const BandeRecettes({super.key, required this.a, required this.actif, required this.onChoisir, this.onAnnuler, this.quand});

  final Avancee a;
  final String actif;
  final void Function(String id) onChoisir;
  final void Function(Json minuteur)? onAnnuler;
  // « mardi soir » pour une recette cuisinée le soir de son jour, null pour la session
  final String? Function(Json plat)? quand;

  @override
  State<BandeRecettes> createState() => _BandeRecettesState();
}

class _BandeRecettesState extends State<BandeRecettes> {
  final _actif = GlobalKey();

  // la recette en cours reste visible quand elle change (lancer une cuisson, arrêter un minuteur)
  void _montrer() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = _actif.currentContext;
    if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: .5, duration: const Duration(milliseconds: 200));
  });

  @override
  void initState() {
    super.initState();
    _montrer();
  }

  @override
  void didUpdateWidget(BandeRecettes old) {
    super.didUpdateWidget(old);
    if (old.actif != widget.actif) _montrer();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final ensuite = a.proposee(sauf: widget.actif);
    return Semantics(
      identifier: 'cuisine-recettes',
      container: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: ChaqueSeconde(
          actif: a.minuteurs.isNotEmpty,
          builder: (_) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, p) in a.plats.indexed)
                KeyedSubtree(
                  key: p['id'] == widget.actif ? _actif : null,
                  child: _Recette(
                    a,
                    p,
                    i,
                    quand: widget.quand?.call(p),
                    ici: p['id'] == widget.actif,
                    ensuite: p['id'] == ensuite,
                    onTap: () => widget.onChoisir(p['id'] as String),
                    onAnnuler: widget.onAnnuler,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Recette extends StatelessWidget {
  const _Recette(this.a, this.p, this.idx, {this.quand, required this.ici, required this.ensuite, required this.onTap, this.onAnnuler});

  final Avancee a;
  final Json p;
  final int idx;
  final String? quand;
  final bool ici, ensuite;
  final VoidCallback onTap;
  final void Function(Json minuteur)? onAnnuler;

  static const _largeur = 70.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final id = p['id'] as String;
    final etapes = a.etapesDe(id);
    final faites = etapes.where(a.fait).length;
    final finie = etapes.isNotEmpty && faites == etapes.length;
    final minuteur = a.minuteurDe(id);
    final sonne = a.minuteurs.any((m) => m['plat'] == id && !finDe(m).isAfter(a.maintenant));
    final avec = !finie && a.recetteDeLautre == id ? a.nomDeLautre : null;
    // une seule chose sous la cocotte, la plus utile de loin ; TalkBack lit tout
    final dessous = switch (null) {
      _ when finie => t.cuiFinie,
      _ when sonne => t.cuiSonne,
      _ when minuteur != null => mmss(finDe(minuteur).difference(a.maintenant)),
      _ when ici => t.cuiIci,
      _ when avec != null => avec,
      _ when quand != null => quand!,
      _ when ensuite => t.cuiEnsuite,
      _ => t.cuiSurN(faites, etapes.length),
    };
    final label = [
      p['nom'] as String,
      ?quand,
      finie ? t.cuiBandeTerminee : t.cuiBandeEtapes(faites, etapes.length),
      if (minuteur != null) t.cuiBandeMinuteur,
      if (avec != null) t.cuiBandeAvec(avec),
    ].join(', ');
    final echelle = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final annuler = minuteur == null || onAnnuler == null ? null : () => onAnnuler!(minuteur);
    return Semantics(
      key: ValueKey('cuisine-recette-${idx + 1}'),
      identifier: 'cuisine-recette-${idx + 1}',
      button: true,
      selected: ici,
      label: label,
      onLongPressHint: annuler == null ? null : t.cuiAnnulerMinuteurHint,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: annuler,
        child: SizedBox(
          width: echelle.scale(_largeur),
          child: Column(
            children: [
              CocotteRecette(id, largeur: 62, fermee: finie),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(dessous, textScaler: echelle, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: chiffres(theme.textTheme.titleSmall)?.copyWith(height: 1.1)),
              ),
              Container(margin: const EdgeInsets.only(top: 4), height: 5, color: ici ? theme.colorScheme.onSurface : null),
            ],
          ),
        ),
      ),
    );
  }
}
