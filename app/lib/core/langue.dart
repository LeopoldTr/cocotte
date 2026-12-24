import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'mots.dart';

// La langue choisie remonte jusqu'à l'app (main.dart), qui l'applique partout et la retient sur ce téléphone.
class LangueChoisie extends Notification {
  const LangueChoisie(this.code);

  final String code;
}

// L'autre langue, écrite dans la sienne : une porte de sortie pour qui ne lit pas celle-ci, avant d'avoir un foyer.
class LienLangue extends StatelessWidget {
  const LienLangue({super.key});

  @override
  Widget build(BuildContext context) {
    final autre = context.t.localeName == 'fr' ? 'en' : 'fr';
    return LienSouligne(nomsLangues[autre]!, id: 'changer-langue', onTap: () => LangueChoisie(autre).dispatch(context));
  }
}
