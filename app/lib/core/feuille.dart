import 'package:material_ui/material_ui.dart';

import 'state.dart';

// Une feuille aux couleurs d'un plat ou d'un jour. La feuille est une autre route : elle relit l'état par AppScope, donc suit chaque changement.
Future<T?> feuille<T>(BuildContext context, {required Color couleur, required WidgetBuilder builder}) {
  final s = AppScope.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: couleur,
    builder: (_) => AppScope(
      state: s,
      child: SafeArea(top: false, child: SingleChildScrollView(padding: const EdgeInsets.symmetric(vertical: 20), child: Builder(builder: builder))),
    ),
  );
}

// Une action d'une feuille : son dessin et son nom en lettres rondes, sur toute la largeur. Sans action, detail dit pourquoi.
class ActionFeuille extends StatelessWidget {
  const ActionFeuille(this.icone, this.texte, {super.key, required this.id, required this.onTap, this.detail});

  final IconData icone;
  final String texte, id;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    return Semantics(
      identifier: id,
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              spacing: 16,
              children: [
                Icon(icone, size: 24, color: encre),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(texte, style: theme.textTheme.titleLarge),
                      if (detail != null) Text(detail!, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
