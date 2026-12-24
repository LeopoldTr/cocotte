import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/state.dart';

// La file des étapes cochées ou décochées, gardée sur le téléphone : ce qu'on fait maintenant part après ce qui attendait.
// Une par foyer affiché, et non par page : fermer la cuisine n'arrête pas un envoi, la rouvrir n'en lance pas un second.
class EtapesEnAttente extends ChangeNotifier {
  EtapesEnAttente(this._s);

  final AppState _s;
  // ce que l'API refuse se dit dans la cuisine, quand elle est ouverte
  void Function(String erreur)? onRefus;

  List<Json> _file = [];
  // celles qui n'ont pas pu partir une première fois : elles seules se montrent « hors ligne »
  final _retardees = Set<Json>.identity();
  final _refusees = Set<Json>.identity();
  // une seule lecture par lancement et un seul envoi à la fois : deux boucles renverraient la même étape
  Future<void>? _lecture, _envoi;

  Future<void> _lire() => _lecture ??= () async {
    final brute = (await SharedPreferences.getInstance()).getString(_s.cle('cuisine-attente'));
    if (brute == null) return;
    _file = List<Json>.from(jsonDecode(brute) as List);
    _retardees.addAll(_file);
    notifyListeners();
  }();

  // un foyer oublié entre-temps n'a plus de file à écrire
  Future<void> _sauver() async {
    final prefs = await SharedPreferences.getInstance();
    if (_file.isEmpty && !prefs.containsKey(_s.cle('cuisine-attente'))) return;
    await prefs.setString(_s.cle('cuisine-attente'), jsonEncode(_file));
  }

  // Envoie ce qui attend dans l'ordre, une étape à la fois ; s'arrête à la première qui ne passe pas.
  Future<void> envoyer() async {
    await _lire();
    if (_file.isNotEmpty) await (_envoi ??= _envoyerTout());
  }

  Future<void> _envoyerTout() async {
    try {
      while (_file.isNotEmpty) {
        if (!await _envoyerUne()) return;
      }
    } finally {
      _envoi = null;
    }
  }

  // false : hors ligne, on réessaiera à la prochaine relecture
  Future<bool> _envoyerUne() async {
    final op = _file.first;
    try {
      // un réseau qui ne répond pas vaut une coupure : renvoyer la même étape ne change rien
      await _s.api.patch('/semaines/${op['semaine']}/session/${op['etape']}', op['body'] as Json).timeout(const Duration(seconds: 10));
    } on Exception catch (e) {
      // refusée par l'API : on le dit et la page revient en arrière ; une étape déjà gardée hors ligne ne se perd que refusée pour de bon
      if (e is ApiError && e.parApi && (!_retardees.contains(op) || const [400, 404, 409].contains(e.status))) {
        _refusees.add(op);
        onRefus?.call(e.toString());
      } else {
        if (e is! ApiError || !e.parApi) _s.signalerHorsLigne();
        _retardees.addAll(_file);
        notifyListeners();
        return false;
      }
    }
    _file = [for (final o in _file) if (!identical(o, op)) o];
    _retardees.remove(op);
    notifyListeners();
    await _sauver();
    return true;
  }

  // true si envoyée (tout de suite ou gardée hors ligne) ; false si le serveur l'a refusée, déjà dit.
  Future<bool> ajouter(int etape, Json body) async {
    final op = {'semaine': _s.semaine, 'etape': etape, 'body': body};
    await _lire();
    _file = [..._file, op];
    await (await SharedPreferences.getInstance()).setString(_s.cle('cuisine-attente'), jsonEncode(_file));
    await envoyer();
    return !_refusees.remove(op);
  }

  // Les changements restés sur le téléphone, fusionnés par étape (une étape peut avoir été prise puis faite hors ligne).
  Json pour(int etape) {
    final m = <String, dynamic>{};
    for (final o in _file) {
      if (_retardees.contains(o) && o['semaine'] == _s.semaine && o['etape'] == etape) m.addAll(o['body'] as Json);
    }
    return m;
  }
}
