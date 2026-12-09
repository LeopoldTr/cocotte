import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import 'cuisine_page.dart';

mixin AttenteHorsLigne on State<CuisinePage> {
  // étapes cochées/décochées hors ligne, persistées, rejouées au retour du réseau
  List<Json> _enAttente = [];

  Future<void> chargerAttente() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final brute = prefs.getString(AppScope.of(context).cle('cuisine-attente'));
    setState(() => _enAttente = brute == null ? [] : List<Json>.from(jsonDecode(brute) as List));
    unawaited(synchroniser());
  }

  Future<void> _sauverAttente() async {
    final cle = AppScope.of(context).cle('cuisine-attente');
    await (await SharedPreferences.getInstance()).setString(cle, jsonEncode(_enAttente));
  }

  // Rejoue les étapes en attente dans l'ordre, une à la fois, dès qu'une requête aboutit.
  Future<void> synchroniser() async {
    while (_enAttente.isNotEmpty) {
      if (!mounted) return;
      final s = AppScope.of(context);
      final op = _enAttente.first;
      try {
        await s.api.patch('/semaines/${op['semaine']}/session/${op['etape']}', op['body'] as Json);
        if (!mounted) return;
        setState(() => _enAttente.removeAt(0));
        await _sauverAttente();
      } on Exception {
        return; // toujours hors ligne : on réessaiera au prochain chargement
      }
    }
    if (mounted) await AppScope.of(context).loadWeek().catchError((_) {});
  }

  // true si envoyé (tout de suite ou mis en file hors ligne) ; false si le serveur a répondu une erreur, déjà affichée.
  Future<bool> appel(AppState s, int etape, Json body) async {
    try {
      await s.api.patch('/semaines/${s.semaine}/session/$etape', body);
      return true;
    } on ApiError catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(snack(e.toString()));
      await s.loadWeek().catchError((_) {});
      return false;
    } on Exception catch (e) {
      if (e is! ClientException && e is! SocketException && e is! TimeoutException) rethrow;
      s.signalerHorsLigne();
      setState(() => _enAttente = [..._enAttente, {'semaine': s.semaine, 'etape': etape, 'body': body}]);
      await _sauverAttente();
      return true;
    }
  }

  // Les changements non encore confirmés par le serveur, fusionnés par étape (une étape peut avoir été prise puis faite hors ligne).
  Json enAttentePour(AppState s, int etape) {
    final m = <String, dynamic>{};
    for (final o in _enAttente) {
      if (o['semaine'] == s.semaine && o['etape'] == etape) m.addAll(o['body'] as Json);
    }
    return m;
  }
}
