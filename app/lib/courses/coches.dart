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

  Future<void> _sauverAttente(AppState s) async {
    await (await SharedPreferences.getInstance()).setString(s.cle('courses-attente'), jsonEncode(s.coches));
  }

  // un seul envoi à la fois : deux boucles renverraient la même coche, et la seconde retirerait la suivante de la file
  Future<void>? _envoi;

  Future<void> synchroniser() async {
    if (!mounted || AppScope.of(context).coches.isEmpty) return;
    await (_envoi ??= _envoyer());
    if (mounted && !horsLigne) await _lireCatalogue(AppScope.of(context));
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

  // lancée sans réseau, l'app n'a pas pu le lire : il revient avec lui, hors de l'envoi pour ne pas retenir la coche suivante
  Future<void> _lireCatalogue(AppState s) async {
    if (s.loading || s.catalogue.isNotEmpty) return;
    try {
      await s.loadCatalogue();
    } on Exception {
      // la coche est partie ; le prochain rafraîchissement le relira
    }
  }

  // false : toujours hors ligne, on réessaiera au prochain chargement ou tirage
  Future<bool> _envoyerUne(AppState s) async {
    final op = s.coches.first;
    final semaine = op['semaine'] as String;
    final Json reponse;
    try {
      reponse = await s.api.put('/semaines/$semaine/courses/${op['nom']}', op['body'] as Json) as Json;
    } on Exception catch (e) {
      // refusée pour de bon par l'API : la garder bloquerait toutes les suivantes
      if (e is ApiError && e.parApi && const [400, 404, 409].contains(e.status)) {
        await _retirer(s, op);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(snack(e.toString(), dessus: 16));
        return mounted;
      }
      if (e is! ApiError || !e.parApi) s.signalerHorsLigne();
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
    final w = s.semaineDe(semaine);
    if (w != null) s.setWeek(mergerCoche(w, reponse));
    await _retirer(s, op);
    // au lancement, la semaine n'est pas encore lue ; une semaine trop ancienne ne l'est plus
    if (w == null && mounted && semaine == s.semaine) {
      try {
        await s.loadWeek();
      } on Exception {
        // la coche est partie : la semaine se relira au prochain rafraîchissement
      }
    }
    return mounted;
  }

  // Partie ou refusée, elle quitte la file, même si l'on a changé de foyer entre-temps : elle repartirait au retour.
  Future<void> _retirer(AppState s, Json op) async {
    s.attendre([for (final o in s.coches) if (!identical(o, op)) o]);
    if (mounted) setState(() => horsLigne = false);
    s.enLigne();
    if (!s.abandonne) return _sauverAttente(s);
    // foyer quitté : sa file enregistrée a pu grandir depuis, on n'y retire que cette coche ; oublié, il n'en a plus
    final prefs = await SharedPreferences.getInstance();
    final brute = prefs.getString(s.cle('courses-attente'));
    if (brute == null) return;
    await prefs.setString(s.cle('courses-attente'), jsonEncode([for (final o in jsonDecode(brute) as List) if (jsonEncode(o) != jsonEncode(op)) o]));
  }

  // Coche optimiste : affichée tout de suite, envoyée dans la foulée, gardée en file si le réseau manque.
  Future<void> cocher(AppState s, String nom, Json body) async {
    final semaine = s.semaineCourses;
    s.attendre([
      ...s.coches.where((o) => o['nom'] != nom || o['semaine'] != semaine),
      {'semaine': semaine, 'nom': nom, 'body': body},
    ]);
    await _sauverAttente(s);
    await synchroniser();
  }
}
