import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/l10n.dart';

// Rappels programmés sur ce téléphone ; reprogrammés à chaque chargement, la semaine a pu changer sur un autre téléphone.
// Les minuteurs ont leurs propres ids (décalés loin des rappels) : reprogrammer les rappels ne doit jamais les annuler.
class Rappels {
  final _plugin = FlutterLocalNotificationsPlugin();
  late final Future<void> _pret = _plugin.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
    onDidReceiveNotificationResponse: (r) => _ouvrir(r.payload),
  );
  Set<int> _idsRappels = {};

  // la semaine dont on a touché la notification « Combien as-tu dépensé ? » : Home ouvre la saisie, puis remet à null
  final depenseDemandee = ValueNotifier<String?>(null);

  void _ouvrir(String? payload) {
    if (payload != null && payload.startsWith(_depense)) depenseDemandee.value = payload.substring(_depense.length);
  }

  // l'app lancée par un toucher sur la notification : la réponse n'arrive pas par le callback
  Future<void> lireLancement() async {
    await _pret;
    final lancement = await _plugin.getNotificationAppLaunchDetails();
    if (lancement?.didNotificationLaunchApp == true) _ouvrir(lancement!.notificationResponse?.payload);
  }

  static const _depense = 'depense:';
  // entre les rappels (0..quelques dizaines) et les minuteurs (1000000+)
  static const _idDepense = 900000;

  // une seule à la fois : celle de la semaine cible, annulée dès que la dépense est notée (quand null)
  // date : le début de la semaine, déjà écrit (« 18 oct. »)
  Future<void> programmerDepense(DateTime? quand, String semaine, String date) async {
    await _pret;
    await _plugin.cancel(id: _idDepense);
    if (quand == null) return;
    await _plugin.zonedSchedule(
      id: _idDepense,
      scheduledDate: tz.TZDateTime.from(quand, tz.UTC),
      notificationDetails: _canalRappels(),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: traduction.depenseTitre,
      body: traduction.depenseCorps(date),
      payload: '$_depense$semaine',
    );
  }

  NotificationDetails _canalRappels() =>
      NotificationDetails(android: AndroidNotificationDetails('rappels', traduction.canalRappels, channelDescription: traduction.canalRappelsDescription));

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  // Le Play Store réserve USE_EXACT_ALARM aux réveils : les minuteurs demandent SCHEDULE_EXACT_ALARM, refusée par défaut depuis Android 14.
  // Les rappels du soir s'en passent ; on ne la demande qu'au premier minuteur, en expliquant pourquoi (l'écran système est en anglais).
  Future<bool> _exact() async => await _android?.canScheduleExactNotifications() ?? false;

  Future<bool> demanderPermission() async {
    await _pret;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  Future<bool> permis() async {
    await _pret;
    return await _android?.areNotificationsEnabled() ?? false;
  }

  Future<bool> minuteursALHeure() async {
    await _pret;
    return _exact();
  }

  Future<void> autoriserMinuteursALHeure() async {
    await _pret;
    await _android?.requestExactAlarmsPermission();
  }

  Future<void> programmer(List<(DateTime, String, String)> rappels) async {
    await _pret;
    for (final id in _idsRappels) {
      await _plugin.cancel(id: id);
    }
    _idsRappels = {for (var i = 0; i < rappels.length; i++) i};
    for (final (i, (quand, titre, texte)) in rappels.indexed) {
      await _plugin.zonedSchedule(
        id: i,
        // l'instant exact suffit : pas besoin de connaître le fuseau du téléphone
        scheduledDate: tz.TZDateTime.from(quand, tz.UTC),
        notificationDetails: _canalRappels(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: titre,
        body: texte,
      );
    }
  }

  // id stable et hors de la plage des rappels (0..quelques dizaines) : un même minuteur garde le même id pour pouvoir l'annuler
  int _idMinuteur(String id) => 1000000 + id.hashCode.abs() % 1000000;

  Future<void> programmerMinuteur(String id, String nom, DateTime fin) async {
    await _pret;
    await _plugin.zonedSchedule(
      id: _idMinuteur(id),
      scheduledDate: tz.TZDateTime.from(fin, tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'minuteurs',
          traduction.canalMinuteurs,
          channelDescription: traduction.canalMinuteursDescription,
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      // l'app peut être en arrière-plan, mains mouillées : l'alarme doit sonner à l'heure dite, même en veille ; sans l'autorisation, Android lève une exception
      androidScheduleMode: await _exact() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: traduction.minuteurTitre,
      body: traduction.minuteurCorps(nom),
    );
  }

  Future<void> annulerMinuteur(String id) async {
    await _pret;
    await _plugin.cancel(id: _idMinuteur(id));
  }
}
