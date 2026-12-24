import '../l10n/l10n.dart';
import 'sejours.dart';
import 'weeks.dart';

// « dimanche soir » dans les six jours, « le 27 déc. au soir » au-delà : le jour seul deviendrait ambigu
String quandRepas(RepasDate r, DateTime maintenant) {
  final dans = creneau(r.jour, 'midi') ~/ 2 - creneau(maintenant, 'midi') ~/ 2;
  return dans >= 0 && dans <= 6 ? traduction.sejRepasProche(jours[r.jour.weekday - 1], momentTexte(r.moment)) : traduction.sejRepasLoin(r.moment, jourDuMois(r.jour));
}

// « Premier repas dimanche soir, dernier vendredi midi. »
String datesSejour(Sejour s, DateTime maintenant) => traduction.sejDates(quandRepas(s.debut, maintenant), quandRepas(s.fin, maintenant));

// « dans 3 jours », « en ce moment »
String attenteSejour(Sejour s, DateTime maintenant) => s.etat(maintenant) == EtatSejour.enCours ? traduction.sejEnCours : traduction.sejDansJours(s.joursAvant(maintenant).clamp(0, 9999));
