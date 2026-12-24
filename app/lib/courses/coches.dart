import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/state.dart';
import 'achats.dart';

// Les coches sont partagées (serveur) ; une coche faite hors ligne est gardée dans une file persistée, rejouée dès que le réseau revient.
mixin Coches<T extends StatefulWidget> on State<T> {
  List<Json> _enAttente = [];
  // une coche reste « en attente » le temps de la requête ; « hors ligne » seulement après un échec
  bool horsLigne = false;
  // cochés sans réseau : barrés à leur place, même une fois envoyés, jusqu'à ce qu'on quitte la liste ; elle ne bouge pas sous le doigt
  final enPlace = <String>{};

  // une coche n'est pas partie : la page garde sa ligne là où elle est
  void echouee(String nom) => enPlace.add(nom);

  Map<String, Json> enAttente(String semaine) => {
    for (final o in _enAttente)
      if (o['semaine'] == semaine) o['nom'] as String: o['body'] as Json,
  };

  Future<void> chargerAttente(SharedPreferences prefs) async {
    final brute = prefs.getString(AppScope.of(context).cle('courses-attente'));
    setState(() => _enAttente = brute == null ? [] : List<Json>.from(jsonDecode(brute) as List));
    await synchroniser();
  }

  Future<void> _sauverAttente() async {
    final cle = AppScope.of(context).cle('courses-attente');
    await (await SharedPreferences.getInstance()).setString(cle, jsonEncode(_enAttente));
  }

  // Rejoue les coches en attente dès qu'une requête aboutit, dans l'ordre, une à la fois.
  Future<void> synchroniser() async {
    while (_enAttente.isNotEmpty) {
      if (!mounted) return;
      final s = AppScope.of(context);
      final op = _enAttente.first;
      try {
        final reponse = await s.api.put('/semaines/${op['semaine']}/courses/${op['nom']}', op['body'] as Json) as Json;
        if (!mounted) return;
        s.setWeek(mergerCoche(s.semaineDe(op['semaine'] as String)!, reponse));
        setState(() {
          _enAttente.removeAt(0);
          horsLigne = false;
        });
        s.enLigne();
        await _sauverAttente();
      } on Exception catch (e) {
        if (e is! ApiError) s.signalerHorsLigne();
        if (mounted) {
          setState(() {
            horsLigne = true;
            for (final o in _enAttente) {
              echouee(o['nom'] as String);
            }
          });
        }
        return; // toujours hors ligne : on réessaiera au prochain chargement ou tirage
      }
    }
  }

  // Coche optimiste : affichée tout de suite, envoyée dans la foulée, gardée en file si le réseau manque.
  Future<void> cocher(AppState s, String nom, Json body) async {
    setState(() => _enAttente = [
      ..._enAttente.where((o) => o['nom'] != nom),
      {'semaine': s.semaineCourses, 'nom': nom, 'body': body},
    ]);
    await _sauverAttente();
    await synchroniser();
  }
}
