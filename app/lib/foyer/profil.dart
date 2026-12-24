import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'grille_repas.dart';
import 'membres.dart';
import 'profil_champs.dart';

// Le profil complet d'une personne. Tout s'enregistre au fil de l'eau : pas de bouton, rien de perdu au retour Android.
class ProfilPage extends StatefulWidget {
  const ProfilPage(this.id, {super.key});

  final String id;

  @override
  State<ProfilPage> createState() => _ProfilPageState();
}

class _ProfilPageState extends State<ProfilPage> {
  late final AppState s = context.findAncestorWidgetOfExactType<AppScope>()!.notifier!;
  late final Json _initial = s.membre(widget.id) ?? const {};
  late final nom = TextEditingController(text: _initial['nom'] ?? '');
  late final notes = TextEditingController(text: preferencesDe(_initial)['notes']);
  // le texte part après une courte pause ; ce qui attend encore part en quittant la page
  Timer? _pause;
  Json _texte = {};
  String? erreurNom;

  void _taper(Json changement) {
    _texte = {..._texte, ...changement};
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 800), () {
      final changements = _texte;
      _texte = {};
      run(context, () => s.modifierMembre(widget.id, changements));
    });
  }

  @override
  void dispose() {
    _pause?.cancel();
    // l'arbre est verrouillé pendant dispose : l'envoi part juste après
    final (id, texte) = (widget.id, _texte);
    if (texte.isNotEmpty) Future.microtask(() => s.modifierMembre(id, texte)).ignore();
    nom.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context).membre(widget.id);
    if (m == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Padding(padding: const EdgeInsets.all(16), child: EmptyCard(context.t.personneAbsente)),
      );
    }
    final theme = Theme.of(context);
    final modifiable = m['modifiable'] == true;
    final moi = m['id'] == s.me?['membre']?['id'];
    final p = profilDe(m);
    final prefs = preferencesDe(m);
    void changer(Json c) => run(context, () => s.modifierMembre(widget.id, c));
    Widget liste(String cle, String titre, {bool correspondances = false}) => Liste(
      List<String>.from(prefs[cle]),
      titre: titre,
      correspondances: correspondances,
      onChanged: modifiable
          ? (l) => changer({
              'preferences': {cle: l},
            })
          : null,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(m['nom']),
        actions: [if (!moi && m['retirable'] == true) BoutonRetirer(m, apres: () => Navigator.of(context).pop())],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!modifiable)
            Card(
              color: theme.colorScheme.secondaryContainer,
              child: ListTile(
                textColor: theme.colorScheme.onSecondaryContainer,
                iconColor: theme.colorScheme.onSecondaryContainer,
                leading: const PictoImage(Picto.cadenas),
                title: Text(context.t.personneModifieDepuisTel(m['nom'])),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: nom,
            enabled: modifiable,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: context.t.prenom, errorText: erreurNom),
            onChanged: (v) {
              setState(() => erreurNom = v.trim().isEmpty ? (moi ? context.t.onbIndiqueTonPrenom : context.t.personneIndiquePrenom) : null);
              if (v.trim().isNotEmpty) _taper({'nom': v.trim()});
            },
          ),
          const SizedBox(height: 8),
          // comme dans « Ajouter une personne » : deux segments coupaient « Adulte ou ado » en grand texte
          RadioGroup<num>(
            groupValue: p['part'],
            onChanged: (v) => changer({
              'profil': {'part': v},
            }),
            child: Column(
              children: [
                for (final (part, titre) in [(1, context.t.adulteOuAdo), (0.5, context.t.enfant)])
                  RadioListTile<num>(value: part, title: Text(titre), enabled: modifiable, contentPadding: EdgeInsets.zero),
              ],
            ),
          ),
          RegimeAllergies(m),
          SousTitre(context.t.personnePrefereEviter),
          liste('a_eviter', context.t.personneNomPrefereEviter(m['nom']), correspondances: true),
          SousTitre(context.t.personneAime),
          liste('aime', context.t.personneNomAime(m['nom'])),
          const SizedBox(height: 24),
          TextField(
            controller: notes,
            enabled: modifiable,
            minLines: 3,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: context.t.personneNotes,
              hintText: context.t.personneNotesHint,
              alignLabelWithHint: true,
            ),
            onChanged: (v) => _taper({
              'preferences': {'notes': v},
            }),
          ),
          SousTitre(context.t.personneRepas),
          GrilleRepas(m),
        ],
      ),
    );
  }
}
