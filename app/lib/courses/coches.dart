import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import 'achats.dart';

// Les coches sont partagées (serveur) ; une coche faite hors ligne est gardée dans une file persistée, rejouée dès que le réseau revient.
mixin Coches<T extends StatefulWidget> on State<T> {
  // elles vivent dans l'état : le nombre de l'onglet les compte aussi
  // une coche reste « en attente » le temps de la requête ; « hors ligne » seulement après un échec
  bool horsLigne = false;
  // cochés sans réseau : barrés à leur place, même une fois envoyés, jusqu'à ce qu'on quitte la liste ; elle ne bouge pas sous le doigt
  final enPlace = <String>{};

  // une coche n'est pas partie : la page garde sa ligne là où elle est
  void echouee(String nom) => enPlace.add(nom);

  Future<void> chargerAttente(SharedPreferences prefs) async {
    final brute = prefs.getString(AppScope.of(context).cle('courses-attente'));
    AppScope.of(context).attendre(brute == null ? [] : List<Json>.from(jsonDecode(brute) as List));
    await synchroniser();
  }

  Future<void> _sauverAttente() async {
    final s = AppScope.of(context);
    await (await SharedPreferences.getInstance()).setString(s.cle('courses-attente'), jsonEncode(s.coches));
  }

  // un seul envoi à la fois : deux boucles renverraient la même coche, et la seconde retirerait la suivante de la file
  Future<void>? _envoi;

  Future<void> synchroniser() async {
    if (!mounted || AppScope.of(context).coches.isEmpty) return;
    await (_envoi ??= _envoyer());
  }

  // Rejoue les coches en attente dès qu'une requête aboutit, dans l'ordre, une à la fois.
  Future<void> _envoyer() async {
    try {
      while (mounted && AppScope.of(context).coches.isNotEmpty) {
        if (!await _envoyerUne(AppScope.of(context))) return;
      }
    } finally {
      _envoi = null;
    }
  }

  // false : toujours hors ligne, on réessaiera au prochain chargement ou tirage
  Future<bool> _envoyerUne(AppState s) async {
    final op = s.coches.first;
    final semaine = op['semaine'] as String;
    String? refus;
    try {
      final reponse = await s.api.put('/semaines/$semaine/courses/${op['nom']}', op['body'] as Json) as Json;
      // au lancement, la semaine n'est pas encore lue ; une semaine trop ancienne ne l'est plus
      if (s.semaineDe(semaine) case final w?) {
        s.setWeek(mergerCoche(w, reponse));
      } else if (semaine == s.semaine) {
        await s.loadWeek();
      }
    } on Exception catch (e) {
      // refusée pour de bon : la garder bloquerait toutes les suivantes
      if (e is! ApiError || !const [400, 404, 409].contains(e.status)) {
        if (e is! ApiError) s.signalerHorsLigne();
        if (mounted) {
          setState(() {
            horsLigne = true;
            for (final o in s.coches) {
              echouee(o['nom'] as String);
            }
          });
        }
        return false;
      }
      refus = e.toString();
    }
    if (!mounted) return false;
    setState(() => horsLigne = false);
    s.attendre([for (final o in s.coches) if (!identical(o, op)) o]);
    s.enLigne();
    await _sauverAttente();
    if (refus != null && mounted) ScaffoldMessenger.of(context).showSnackBar(snack(refus, dessus: 16));
    return true;
  }

  // Coche optimiste : affichée tout de suite, envoyée dans la foulée, gardée en file si le réseau manque.
  Future<void> cocher(AppState s, String nom, Json body) async {
    s.attendre([
      ...s.coches.where((o) => o['nom'] != nom),
      {'semaine': s.semaineCourses, 'nom': nom, 'body': body},
    ]);
    await _sauverAttente();
    await synchroniser();
  }
}
