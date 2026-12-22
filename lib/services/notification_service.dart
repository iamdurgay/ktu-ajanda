import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/course.dart';
import '../models/exam.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  static const String _channelId = 'ktu_exam_reminders';
  static const String _channelName = 'Üniversite Ajandam Sınav Hatırlatıcıları';
  static const String _channelDescription =
      'Vize, final, bütünleme ve ödev tarihleri için yerel bildirimler.';

  /// Web ve Windows üzerinde MissingPluginException oluşmaması için yalnızca
  /// desteklenen yerel platformlarda eklenti çağrılarını çalıştırır.
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  Future<void> init() async {
    if (_initialized || !isSupported) return;

    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const linuxSettings = LinuxInitializationSettings(
      defaultActionName: 'Aç',
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
      linux: linuxSettings,
    );

    await _plugin.initialize(initSettings);
    _initialized = true;
  }

  Future<bool> requestPermissions() async {
    if (!isSupported) return false;
    await init();

    bool granted = true;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final result = await androidImpl?.requestNotificationsPermission();
      granted = result ?? true;
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      final iosImpl = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final result = await iosImpl?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      granted = result ?? false;
    } else if (defaultTargetPlatform == TargetPlatform.macOS) {
      final macImpl = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      final result = await macImpl?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      granted = result ?? false;
    }
    return granted;
  }

  NotificationDetails _details() {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const linuxDetails = LinuxNotificationDetails();

    return const NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      linux: linuxDetails,
    );
  }

  Future<bool> showTestNotification() async {
    if (!isSupported) return false;
    await init();
    final granted = await requestPermissions();
    if (!granted) return false;

    await _plugin.show(
      900001,
      'Üniversite Ajandam Bildirimleri Aktif',
      'Vize ve final hatırlatıcılarınız bu kanal üzerinden iletilecek.',
      _details(),
    );
    return true;
  }

  Future<void> scheduleExamReminders(Exam exam, String courseName) async {
    if (!isSupported) return;
    await init();
    await cancelExamReminders(exam.id);

    final now = DateTime.now();
    final dateFmt = DateFormat('d MMMM HH:mm', 'tr_TR');

    for (final daysBefore in exam.reminderDays) {
      final slot = _slotForDays(daysBefore);
      if (slot == null) continue;

      final DateTime triggerTime;
      final String body;
      if (daysBefore == 0) {
        triggerTime = exam.examDate.subtract(const Duration(hours: 2));
        body =
            '$courseName - ${exam.title} bugün ${DateFormat('HH:mm', 'tr_TR').format(exam.examDate)} saatinde başlıyor.';
      } else {
        final targetDay = exam.examDate.subtract(Duration(days: daysBefore));
        triggerTime = DateTime(
          targetDay.year,
          targetDay.month,
          targetDay.day,
          9,
          0,
        );
        body =
            '$courseName - ${exam.title} sınavına $daysBefore gün kaldı (${dateFmt.format(exam.examDate)}).';
      }

      if (!triggerTime.isAfter(now)) continue;

      final scheduledDate = tz.TZDateTime.from(triggerTime, tz.local);
      final notificationId = _notificationId(exam.id, slot);

      await _plugin.zonedSchedule(
        notificationId,
        '${exam.examType.label} Hatırlatması • $courseName',
        body,
        scheduledDate,
        _details(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  Future<void> cancelExamReminders(String examId) async {
    if (!isSupported) return;
    await init();
    for (var slot = 0; slot < 8; slot++) {
      await _plugin.cancel(_notificationId(examId, slot));
    }
  }

  Future<void> cancelAll() async {
    if (!isSupported) return;
    await init();
    await _plugin.cancelAll();
  }

  Future<void> rescheduleAll(List<Exam> exams, List<Course> courses) async {
    if (!isSupported) return;
    await init();
    await cancelAll();

    final courseNames = <String, String>{
      for (final c in courses) c.id: c.name,
    };

    for (final exam in exams) {
      if (exam.isPast(DateTime.now())) continue;
      final courseName = courseNames[exam.courseId] ?? 'Ders';
      await scheduleExamReminders(exam, courseName);
    }
  }

  static int? _slotForDays(int days) {
    switch (days) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 3:
        return 2;
      case 7:
        return 3;
      case 14:
        return 4;
      default:
        if (days > 0 && days < 60) return 5;
        return null;
    }
  }

  static int _notificationId(String examId, int slot) {
    // 31-bit pozitif deterministik bildirim ID'si
    final base = (examId.hashCode.abs() % 200000000) * 10;
    return base + slot;
  }
}
