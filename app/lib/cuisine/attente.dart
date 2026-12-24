import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import 'cuisine_page.dart';

mixin AttenteHorsLigne on State<CuisinePage> {
  // toute étape cochée ou décochée passe par cette file persistée : ce qu'on fait maintenant part après ce qui attendait
  List<Json> _enAttente = [];
  // celles qui n'ont pas pu partir une première fois : elles seules se montrent « hors ligne »
  final _retardees = Set<Json>.identity();
  final _refusees = Set<Json>.identity();

  Future<void> chargerAttente() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final brute = prefs.getString(AppScope.of(context).cle('cuisine-attente'));
    final gardees = brute == null ? <Json>[] : List<Json>.from(jsonDecode(brute) as List);
    _retardees.addAll(gardees);
    // une étape cochée pendant la lecture vient après
    setState(() => _enAttente = [...gardees, ..._enAttente]);
    unawaited(synchroniser());
  }

  // un foyer oublié entre-temps n'a plus de file à écrire
  Future<void> _sauverAttente(AppState s) async {
    final prefs = await SharedPreferences.getInstance();
    if (_enAttente.isEmpty && !prefs.containsKey(s.cle('cuisine-attente'))) return;
    await prefs.setString(s.cle('cuisine-attente'), jsonEncode(_enAttente));
  }

  // un seul envoi à la fois : deux boucles renverraient la même étape, et la seconde retirerait la suivante de la file
  Future<void>? _envoi;

  // Rejoue les étapes en attente dans l'ordre, une à la fois, puis relit l'avancée.
  Future<void> synchroniser() async {
    if (!mounted) return;
    final s = AppScope.of(context);
    if (_enAttente.isNotEmpty) await (_envoi ??= _envoyerTout(s));
    if (mounted) await s.loadWeek().catchError((_) {});
  }

  Future<void> _envoyerTout(AppState s) async {
    try {
      while (_enAttente.isNotEmpty) {
        if (!await _envoyerUne(s)) return;
      }
    } finally {
      _envoi = null;
    }
  }

  // false : toujours hors ligne, on réessaiera à la prochaine relecture ; page fermée, l'étape partie quitte quand même la file
  Future<bool> _envoyerUne(AppState s) async {
    final op = _enAttente.first;
    try {
      await s.api.patch('/semaines/${op['semaine']}/session/${op['etape']}', op['body'] as Json);
    } on Exception catch (e) {
      // refusée par l'API : on le dit et la page revient en arrière ; une étape déjà gardée hors ligne ne se perd que refusée pour de bon, sinon elle bloquerait les suivantes
      if (e is ApiError && e.parApi && (!_retardees.contains(op) || const [400, 404, 409].contains(e.status))) {
        _refusees.add(op);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(snack(e.toString()));
      } else {
        if (e is! ApiError || !e.parApi) s.signalerHorsLigne();
        _retardees.addAll(_enAttente);
        if (mounted) setState(() {});
        return false;
      }
    }
    _enAttente = [for (final o in _enAttente) if (!identical(o, op)) o];
    _retardees.remove(op);
    if (mounted) setState(() {});
    await _sauverAttente(s);
    return mounted;
  }

  // true si envoyé (tout de suite ou gardé en file hors ligne) ; false si le serveur l'a refusé, déjà dit.
  Future<bool> appel(AppState s, int etape, Json body) async {
    final op = {'semaine': s.semaine, 'etape': etape, 'body': body};
    _enAttente = [..._enAttente, op];
    await (await SharedPreferences.getInstance()).setString(s.cle('cuisine-attente'), jsonEncode(_enAttente));
    await synchroniser();
    return !_refusees.remove(op);
  }

  // Les changements restés sur le téléphone, fusionnés par étape (une étape peut avoir été prise puis faite hors ligne).
  Json enAttentePour(AppState s, int etape) {
    final m = <String, dynamic>{};
    for (final o in _enAttente) {
      if (_retardees.contains(o) && o['semaine'] == s.semaine && o['etape'] == etape) m.addAll(o['body'] as Json);
    }
    return m;
  }
}
