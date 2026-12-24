import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bande.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'sous_page.dart';

// Ce que ce téléphone rappellera (décongélation, veille de session, choix du menu), coupable ici ; la permission se redemande si elle a été refusée.
class PageRappels extends StatefulWidget {
  const PageRappels({super.key});

  @override
  State<PageRappels> createState() => _PageRappelsState();
}

class _PageRappelsState extends State<PageRappels> {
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
    final t = context.t;
    final rappels = s.rappelsDesFoyers;
    return PageFoyer(
      titre: t.foyerRappels,
      texte: t.foyRappelsTexte,
      fond: Teinte.pois,
      dessin: const PictoImage(Picto.rappel, taille: 128),
      enfants: [
        if (permis == false)
          BandeAction(
            titre: t.foyRappelsBloques,
            detail: t.foyRappelsBloquesTexte,
            bouton: t.foyAutoriser,
            identifiant: 'rappels-autoriser',
            onPressed: () async {
              final ok = await s.rappels!.demanderPermission();
              if (mounted) setState(() => permis = ok);
            },
          ),
        BandeReglage(
          t.regRappelsSurTelephone,
          enfants: [
            ChoixMots<bool>(
              [(valeur: true, texte: t.foyRappelsActives, id: 'rappels-actives', lu: null), (valeur: false, texte: t.foyRappelsCoupes, id: 'rappels-coupes', lu: null)],
              choisis: {!s.rappelsCoupes},
              onChoisir: (actifs) => s.couperRappels(!actifs),
            ),
          ],
        ),
        if (!s.rappelsCoupes)
          if (rappels.isEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Text(t.regAucunRappel, style: Theme.of(context).textTheme.bodyLarge))
          else
            for (final (i, (quand, titre, texte)) in rappels.indexed)
              LigneFoyer(
                titre,
                trait: i < rappels.length - 1,
                detail: '${majuscule(t.regRappelQuand(jours[quand.weekday - 1], langue == 'fr' ? '${quand.day}/${quand.month}' : DateFormat.Md(langue).format(quand), heureRonde(quand)))}\n$texte',
              ),
      ],
    );
  }
}
