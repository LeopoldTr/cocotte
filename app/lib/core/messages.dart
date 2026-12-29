import 'package:material_ui/material_ui.dart';

// Les messages d'une page qui a sa propre bande en bas se posent au-dessus d'elle, jamais dessus.
// MessagesDePage entoure la page (les messages demandés dessous lui reviennent), ZoneMessages la partie où ils flottent.
class MessagesDePage extends StatelessWidget {
  const MessagesDePage({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(child: Builder(builder: builder));
}

class ZoneMessages extends StatelessWidget {
  const ZoneMessages({super.key, required this.child, this.jusquAuBas = false});

  final Widget child;
  // rien sous la zone que la barre du bas : le message reste au-dessus d'elle
  final bool jusquAuBas;

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      backgroundColor: Colors.transparent,
      primary: false,
      resizeToAvoidBottomInset: false,
      extendBody: true,
      bottomNavigationBar: jusquAuBas ? SizedBox(height: MediaQuery.paddingOf(context).bottom) : null,
      body: child,
    );
    if (jusquAuBas) return page;
    // la bande dessous porte déjà la marge du bas de l'écran
    return MediaQuery(data: MediaQuery.of(context).removePadding(removeBottom: true).removeViewPadding(removeBottom: true), child: page);
  }
}
