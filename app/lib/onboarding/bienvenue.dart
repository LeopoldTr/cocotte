import 'package:material_ui/material_ui.dart';

import '../core/langue.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../foyer/grille_repas.dart';
import '../foyer/habitudes.dart';
import '../foyer/profil_champs.dart';
import '../l10n/l10n.dart';
import 'evite.dart';

// Le premier écran de qui vient de rejoindre : son assiette, ce qu'il mange et où, avant les menus.
class Bienvenue extends StatefulWidget {
  const Bienvenue({super.key});

  @override
  State<Bienvenue> createState() => _BienvenueState();
}

class _BienvenueState extends State<Bienvenue> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final moi = s.membre(s.me!['membre']['id'])!;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          EnteteAssiette(membre: moi, fond: Teinte.lavande, titre: t.qBienvenue(moi['nom']), texte: t.qBienvenueTexte, enTete: const LienLangue()),
          Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), child: RegimeAllergies(moi)),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: TitreBande(t.qTesRepas)),
          GrilleRepas(moi),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Semantics(
            identifier: 'c-est-parti',
            child: FilledButton.icon(
              onPressed: busy
                  ? null
                  : () {
                      setState(() => busy = true);
                      s.premiersGouts = true;
                      s.commencer();
                    },
              icon: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
              label: Text(t.qCestParti),
            ),
          ),
        ),
      ),
    );
  }
}
