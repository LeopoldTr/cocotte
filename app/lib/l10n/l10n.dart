import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

// Le français est la langue source : toute autre langue, et tout contexte sans localisation (un test sur un MaterialApp nu), retombe dessus.
const langues = [Locale('fr'), Locale('en')];

// chacune dans sa propre langue : on reconnaît la sienne sans lire l'autre
const nomsLangues = {'fr': 'Français', 'en': 'English'};

extension Traduction on BuildContext {
  // le seul accès aux textes : context.t.annuler
  AppLocalizations get t => Localizations.of<AppLocalizations>(this, AppLocalizations) ?? lookupAppLocalizations(langues.first);
}

// Retient une langue gérée pour le code sans contexte (formats, rappels, partage, requêtes).
Locale resoudreLangue(Locale? demandee, Iterable<Locale> gerees) {
  final l = gerees.firstWhere((g) => g.languageCode == demandee?.languageCode, orElse: () => gerees.first);
  Intl.defaultLocale = l.languageCode;
  return l;
}

var _donneesDates = false;

// La langue active : celle que resoudreLangue a retenue, le français sinon.
String get langue {
  if (!_donneesDates) {
    _donneesDates = true;
    for (final l in langues) {
      initializeDateFormatting(l.languageCode);
    }
  }
  final code = Intl.defaultLocale;
  return langues.any((l) => l.languageCode == code) ? code! : 'fr';
}

// Pour ce qui n'a pas de BuildContext : l'état, les notifications, les helpers de formatage
AppLocalizations get traduction => lookupAppLocalizations(Locale(langue));
