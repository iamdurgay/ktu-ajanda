import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/config/supabase_config.dart';
import '../core/theme/ktu_theme.dart';
import '../models/attendance_log.dart';
import '../models/course.dart';
import '../models/course_note.dart';
import '../models/exam.dart';
import '../models/semester.dart';
import '../services/agenda_repository.dart';
import '../services/ktu_bilgisayar_sync_service.dart';
import '../services/ktu_catalog_service.dart';
import '../services/notification_service.dart';

class AuthActionResult {
  const AuthActionResult({
    required this.ok,
    this.requiresEmailVerification = false,
    this.message,
  });

  final bool ok;
  final bool requiresEmailVerification;
  final String? message;
}

class AppState extends ChangeNotifier {
  AppState({
    KtuCatalogService? catalogService,
    KtuBilgisayarSyncService? syncService,
    NotificationService? notificationService,
    bool initialPasswordRecovery = false,
  })  : _catalogService = catalogService ?? const KtuCatalogService(),
        _syncService = syncService ?? const KtuBilgisayarSyncService(),
        _notificationService =
            notificationService ?? NotificationService.instance,
        _passwordRecoveryPending = initialPasswordRecovery;

  final KtuCatalogService _catalogService;
  final KtuBilgisayarSyncService _syncService;
  final NotificationService _notificationService;
  static const _uuid = Uuid();

  static const String _prefThemeKey = 'ktu_ajanda_theme_mode';
  static const String _prefCatalogUrlKey = 'ktu_ajanda_catalog_url';
  static const String _prefScheduleSheetUrlKey = 'ktu_ajanda_schedule_sheet_url';
  static const String _prefExamPageUrlKey = 'ktu_ajanda_exam_page_url';
  static const String _prefSelectedGradeKey = 'ktu_ajanda_selected_grade';
  static const String _prefDemoModeKey = 'ktu_ajanda_demo_mode';
  static const String _prefNotificationsKey = 'ktu_ajanda_notifications';
  static const String _prefPendingOtpEmailKey = 'ktu_ajanda_pending_otp_email';
  static const String _prefPendingOtpTsKey = 'ktu_ajanda_pending_otp_ts';
  static const String _prefPendingOtpResendKey =
      'ktu_ajanda_pending_otp_resend_until';

  static const Duration pendingOtpTtl = Duration(minutes: 5);

  AgendaRepository _repository = LocalAgendaRepository();
  StreamSubscription<AuthState>? _authSubscription;

  bool _initializing = true;
  bool _busy = false;
  bool _refreshInFlight = false;
  bool _demoMode = false;
  bool _notificationsEnabled = true;
  bool _passwordRecoveryPending = false;
  ThemeMode _themeMode = ThemeMode.light;
  int? _selectedGrade = 1; // null = Tümü, 1..4 = ilgili sınıf
  String? _pendingOtpEmail;
  int _pendingOtpResendUntilMs = 0;
  String _catalogUrl = SupabaseConfig.defaultKtuCatalogUrl;
  String _scheduleSheetUrl = SupabaseConfig.defaultKtuScheduleSheetUrl;
  String _examPageUrl = SupabaseConfig.defaultKtuExamPageUrl;
  String? _errorMessage;
  String? _lastCatalogMessage;
  String? _lastSyncMessage;

  List<Semester> _semesters = const [];
  List<Course> _courses = const [];
  List<Exam> _exams = const [];
  List<AttendanceLog> _attendanceLogs = const [];
  List<CourseNote> _notes = const [];
  String? _selectedSemesterId;

  // --- Getters ---
  bool get initializing => _initializing;
  bool get busy => _busy;
  bool get isCloudConfigured => SupabaseConfig.isConfigured;
  bool get isDemoMode => _demoMode;
  bool get isCloudActive => _repository.isCloud;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get passwordRecoveryPending => _passwordRecoveryPending;
  ThemeMode get themeMode => _themeMode;
  int? get selectedGrade => _selectedGrade;
  String get catalogUrl => _catalogUrl;
  String get scheduleSheetUrl => _scheduleSheetUrl;
  String get examPageUrl => _examPageUrl;
  String? get errorMessage => _errorMessage;
  String? get lastCatalogMessage => _lastCatalogMessage;
  String? get lastSyncMessage => _lastSyncMessage;
  String? get pendingOtpEmail => _pendingOtpEmail;

  int get pendingOtpResendRemainingSeconds {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final diff = _pendingOtpResendUntilMs - nowMs;
    if (diff <= 0) return 0;
    return ((diff + 999) ~/ 1000).clamp(0, 120);
  }

  User? get currentUser {
    if (!SupabaseConfig.isConfigured) return null;
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool get isAuthenticated => _demoMode || currentUser != null;

  List<Semester> get semesters => List.unmodifiable(_semesters);
  List<Course> get courses => List.unmodifiable(_courses);
  List<Exam> get exams => List.unmodifiable(_exams);
  List<AttendanceLog> get attendanceLogs => List.unmodifiable(_attendanceLogs);
  List<CourseNote> get notes => List.unmodifiable(_notes);

  Semester? get activeSemester {
    if (_semesters.isEmpty) return null;
    if (_selectedSemesterId != null) {
      for (final s in _semesters) {
        if (s.id == _selectedSemesterId) return s;
      }
    }
    return _semesters.firstWhere(
      (s) => s.isActive,
      orElse: () => _semesters.first,
    );
  }

  List<Course> get allActiveSemesterCourses {
    final sem = activeSemester;
    if (sem == null) return _courses;
    return _courses.where((c) => c.semesterId == sem.id).toList();
  }

  List<Course> get activeCourses {
    final semCourses = allActiveSemesterCourses;
    if (_selectedGrade == null) return semCourses;
    return semCourses
        .where((c) => c.gradeLevel == _selectedGrade || c.gradeLevel == null)
        .toList();
  }

  Set<String> get _activeCourseIds =>
      activeCourses.map((c) => c.id).toSet();

  List<Exam> get activeExams {
    final ids = _activeCourseIds;
    final list = _exams.where((e) => ids.contains(e.courseId)).toList()
      ..sort((a, b) => a.examDate.compareTo(b.examDate));
    return list;
  }

  List<Exam> get upcomingExams {
    final now = DateTime.now();
    return activeExams.where((e) => !e.isPast(now)).toList();
  }

  Exam? get nextExam => upcomingExams.isEmpty ? null : upcomingExams.first;

  List<CourseNote> get activeNotes {
    final ids = _activeCourseIds;
    final list = _notes.where((n) => ids.contains(n.courseId)).toList()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return list;
  }

  List<({Course course, CourseSchedule schedule})> get todaySchedules {
    final weekday = DateTime.now().weekday;
    final entries = <({Course course, CourseSchedule schedule})>[];
    for (final course in activeCourses) {
      for (final schedule in course.schedules) {
        if (schedule.dayOfWeek == weekday) {
          entries.add((course: course, schedule: schedule));
        }
      }
    }
    entries.sort((a, b) => a.schedule.startTime.compareTo(b.schedule.startTime));
    return entries;
  }

  Course? courseById(String id) {
    for (final c in _courses) {
      if (c.id == id) return c;
    }
    return null;
  }

  int usedAbsenceHours(String courseId) {
    var total = 0;
    for (final log in _attendanceLogs) {
      if (log.courseId == courseId) total += log.hours;
    }
    return total;
  }

  double absenceRatio(String courseId) {
    final course = courseById(courseId);
    if (course == null || course.maxAbsenceHours <= 0) return 0;
    return (usedAbsenceHours(courseId) / course.maxAbsenceHours).clamp(0.0, 1.5);
  }

  bool isAttendanceWarning(String courseId) {
    final ratio = absenceRatio(courseId);
    return ratio >= 0.7 && ratio < 1.0;
  }

  bool isAttendanceCritical(String courseId) {
    return absenceRatio(courseId) >= 1.0;
  }

  List<AttendanceLog> logsForCourse(String courseId) {
    final list = _attendanceLogs.where((l) => l.courseId == courseId).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  // --- Initialization ---
  Future<void> initialize() async {
    _initializing = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString(_prefThemeKey);
    if (themeStr == 'dark') {
      _themeMode = ThemeMode.dark;
    } else if (themeStr == 'system') {
      _themeMode = ThemeMode.system;
    } else {
      _themeMode = ThemeMode.light;
    }

    _catalogUrl = prefs.getString(_prefCatalogUrlKey) ??
        SupabaseConfig.defaultKtuCatalogUrl;
    _scheduleSheetUrl = prefs.getString(_prefScheduleSheetUrlKey) ??
        SupabaseConfig.defaultKtuScheduleSheetUrl;
    _examPageUrl = prefs.getString(_prefExamPageUrlKey) ??
        SupabaseConfig.defaultKtuExamPageUrl;
    if (prefs.containsKey(_prefSelectedGradeKey)) {
      final storedGrade = prefs.getInt(_prefSelectedGradeKey) ?? 0;
      _selectedGrade = storedGrade >= 1 && storedGrade <= 4 ? storedGrade : null;
    } else {
      _selectedGrade = 1;
    }
    _notificationsEnabled = prefs.getBool(_prefNotificationsKey) ?? true;
    _demoMode = prefs.getBool(_prefDemoModeKey) ?? false;

    final savedOtpEmail = prefs.getString(_prefPendingOtpEmailKey);
    final savedOtpTs = prefs.getInt(_prefPendingOtpTsKey);
    final savedResendUntil = prefs.getInt(_prefPendingOtpResendKey) ?? 0;
    if (savedOtpEmail != null &&
        savedOtpEmail.isNotEmpty &&
        savedOtpTs != null) {
      final elapsed = DateTime.now().millisecondsSinceEpoch - savedOtpTs;
      if (elapsed >= 0 && elapsed < pendingOtpTtl.inMilliseconds) {
        _pendingOtpEmail = savedOtpEmail;
        _pendingOtpResendUntilMs = savedResendUntil;
      } else {
        await prefs.remove(_prefPendingOtpEmailKey);
        await prefs.remove(_prefPendingOtpTsKey);
        await prefs.remove(_prefPendingOtpResendKey);
      }
    }

    if (SupabaseConfig.isConfigured) {
      final client = Supabase.instance.client;
      _authSubscription?.cancel();
      _authSubscription = client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.passwordRecovery) {
          _passwordRecoveryPending = true;
          _demoMode = false;
          notifyListeners();
          return;
        }
        final session = data.session;
        if (session != null) {
          _demoMode = false;
          _repository = SupabaseAgendaRepository(client);
          if (_passwordRecoveryPending) {
            notifyListeners();
          } else {
            refreshData();
          }
        } else if (!_demoMode) {
          _passwordRecoveryPending = false;
          _clearData();
          notifyListeners();
        }
      });

      if (client.auth.currentSession != null) {
        _demoMode = false;
        _repository = SupabaseAgendaRepository(client);
        if (!_passwordRecoveryPending) {
          await refreshData();
        }
      } else {
        if (_passwordRecoveryPending) {
          _passwordRecoveryPending = false;
        }
        if (_demoMode) {
          _repository = LocalAgendaRepository();
          await refreshData();
        }
      }
    } else {
      // Supabase anahtarları henüz verilmediyse demo modunu kullanıcı tetikleyebilir
      // veya daha önce seçtiyse otomatik devam eder.
      if (_demoMode) {
        _repository = LocalAgendaRepository();
        await refreshData();
      }
    }

    _initializing = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  // --- Auth & Mode ---
  Future<void> setPendingOtp(
    String email, {
    bool startCooldown = false,
  }) async {
    final cleaned = email.trim();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _pendingOtpEmail = cleaned;
    if (startCooldown) {
      _pendingOtpResendUntilMs = nowMs + 60000;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefPendingOtpEmailKey, cleaned);
    await prefs.setInt(_prefPendingOtpTsKey, nowMs);
    if (startCooldown) {
      await prefs.setInt(_prefPendingOtpResendKey, _pendingOtpResendUntilMs);
    }
    notifyListeners();
  }

  Future<void> clearPendingOtp() async {
    _pendingOtpEmail = null;
    _pendingOtpResendUntilMs = 0;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefPendingOtpEmailKey);
    await prefs.remove(_prefPendingOtpTsKey);
    await prefs.remove(_prefPendingOtpResendKey);
    notifyListeners();
  }

  Future<void> enterDemoMode() async {
    await clearPendingOtp();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDemoModeKey, true);
    _demoMode = true;
    _errorMessage = null;
    _repository = LocalAgendaRepository();
    await refreshData();
  }

  static const Set<String> _diagnosticEmails = <String>{
    'durgayseyhmus47@gmail.com',
    'durgayseyhmu47@gmail.com',
  };

  bool get isDiagnosticUser => _diagnosticEmails.contains(
        (currentUser?.email ?? '').trim().toLowerCase(),
      );

  Future<String?> _safeRescheduleNotifications() async {
    try {
      await _notificationService.rescheduleAll(_exams, _courses);
      return null;
    } catch (e) {
      if (isDiagnosticUser) {
        return 'Bildirim hatası: $e';
      }
      return null;
    }
  }

  Future<AuthActionResult> signIn({
    required String email,
    required String password,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return const AuthActionResult(
        ok: false,
        message:
            'Supabase yapılandırması bulunamadı. Yerel Demo Modu ile devam edebilirsiniz.',
      );
    }
    _setBusy(true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      await clearPendingOtp();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoModeKey, false);
      _demoMode = false;
      _repository = SupabaseAgendaRepository(Supabase.instance.client);
      await refreshData();
      return const AuthActionResult(ok: true);
    } on AuthException catch (e) {
      final isUnconfirmed = e.code == 'email_not_confirmed' ||
          e.message.toLowerCase().contains('not confirmed');
      if (isUnconfirmed) {
        await setPendingOtp(email, startCooldown: false);
        return const AuthActionResult(
          ok: false,
          requiresEmailVerification: true,
          message:
              'E-posta adresiniz henüz doğrulanmamış. Gelen 6 haneli kodu girin veya tekrar gönderin.',
        );
      }
      return AuthActionResult(ok: false, message: e.message);
    } catch (_) {
      return const AuthActionResult(
        ok: false,
        message: 'Giriş yapılamadı. İnternet bağlantınızı kontrol edin.',
      );
    } finally {
      _setBusy(false);
    }
  }

  Future<AuthActionResult> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return const AuthActionResult(
        ok: false,
        message: 'Supabase yapılandırması bulunamadı.',
      );
    }
    _setBusy(true);
    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: <String, dynamic>{'full_name': fullName.trim()},
      );
      if (response.session != null) {
        await clearPendingOtp();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefDemoModeKey, false);
        _demoMode = false;
        _repository = SupabaseAgendaRepository(Supabase.instance.client);
        await refreshData();
        return const AuthActionResult(ok: true);
      }
      await setPendingOtp(email, startCooldown: true);
      return AuthActionResult(
        ok: true,
        requiresEmailVerification: true,
        message:
            '6 haneli doğrulama kodu ${email.trim()} adresine gönderildi.',
      );
    } on AuthException catch (e) {
      return AuthActionResult(ok: false, message: e.message);
    } catch (_) {
      return const AuthActionResult(
        ok: false,
        message: 'Kayıt oluşturulurken bir hata oluştu.',
      );
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> verifySignupOtp({
    required String email,
    required String token,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı.';
    }
    _setBusy(true);
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.signup,
        email: email.trim(),
        token: token.trim(),
      );
      if (response.session == null) {
        return 'Doğrulama tamamlanamadı. Kodu kontrol edip tekrar deneyin.';
      }
      await clearPendingOtp();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoModeKey, false);
      _demoMode = false;
      _repository = SupabaseAgendaRepository(Supabase.instance.client);
      await refreshData();
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Doğrulama kodu geçersiz veya süresi dolmuş.';
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> resendSignupOtp(String email) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı.';
    }
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email.trim(),
      );
      await setPendingOtp(email, startCooldown: true);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Doğrulama kodu tekrar gönderilemedi.';
    }
  }

  Future<String?> resetPassword(String email) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı.';
    }
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: SupabaseConfig.webAppUrl,
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Şifre sıfırlama bağlantısı gönderilemedi.';
    }
  }

  Future<String?> completePasswordReset(String newPassword) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı.';
    }
    if (newPassword.length < 6) {
      return 'Yeni şifre en az 6 karakter olmalı.';
    }
    _setBusy(true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      _passwordRecoveryPending = false;
      _demoMode = false;
      _repository = SupabaseAgendaRepository(Supabase.instance.client);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoModeKey, false);
      await refreshData();
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Şifre güncellenemedi. Bağlantının süresi dolmuş olabilir, lütfen tekrar sıfırlama isteyin.';
    } finally {
      _setBusy(false);
    }
  }

  Future<void> cancelPasswordReset() async {
    _passwordRecoveryPending = false;
    await signOut();
  }

  Future<void> signOut() async {
    await clearPendingOtp();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDemoModeKey, false);
    _demoMode = false;
    if (SupabaseConfig.isConfigured) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {
        // Sessizce yerel durumu sıfırla.
      }
    }
    _clearData();
    notifyListeners();
  }

  /// Kullanıcının şifresini doğrulayarak Storage dosyalarını ve Supabase hesabını
  /// (tüm ilişkili verilerle birlikte) kalıcı olarak siler.
  Future<String?> deleteAccount({required String password}) async {
    if (!SupabaseConfig.isConfigured || !isCloudActive) {
      return 'Hesap silme yalnızca bulut hesapları için kullanılabilir.';
    }
    final user = currentUser;
    final email = user?.email?.trim() ?? '';
    if (user == null || email.isEmpty) {
      return 'Aktif oturum bulunamadı.';
    }
    if (password.isEmpty) {
      return 'Lütfen mevcut şifrenizi girin.';
    }

    _setBusy(true);
    try {
      final client = Supabase.instance.client;

      // 1. Şifre ile yeniden doğrula
      try {
        await client.auth.signInWithPassword(
          email: email,
          password: password,
        );
      } on AuthException {
        return 'Girilen şifre hatalı. Hesap silinmedi.';
      }

      // 2. Kullanıcının yüklediği tüm PDF/fotoğraf dosyalarını Storage'dan temizle
      try {
        final rows = await client
            .from('note_attachments')
            .select('storage_path')
            .eq('user_id', user.id);
        final paths = (rows as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .map((r) => (r['storage_path'] as String?) ?? '')
            .where((p) => p.isNotEmpty)
            .toList();

        const batchSize = 50;
        for (var i = 0; i < paths.length; i += batchSize) {
          final end =
              (i + batchSize < paths.length) ? i + batchSize : paths.length;
          await client.storage
              .from(SupabaseConfig.storageBucket)
              .remove(paths.sublist(i, end));
        }
      } catch (_) {
        // Storage nesnesi zaten silinmişse hesap silme adımına devam et.
      }

      // 3. Hesabı ve ON DELETE CASCADE ile tüm tabloları kalıcı olarak sil
      await client.rpc('delete_my_account');

      // 4. Yerel bildirimleri ve oturumu temizle
      try {
        await _notificationService.cancelAll();
      } catch (_) {
        // Sessiz geç.
      }
      await clearPendingOtp();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoModeKey, false);
      _demoMode = false;
      try {
        await client.auth.signOut();
      } catch (_) {
        // Kullanıcı silindiği için sunucu signOut hatası yoksayılır.
      }
      _clearData();
      notifyListeners();
      return null;
    } on PostgrestException catch (e) {
      return 'Hesap silinemedi: ${e.message}';
    } catch (_) {
      return 'Hesap silme işlemi sırasında bir hata oluştu.';
    } finally {
      _setBusy(false);
    }
  }

  // --- Sync & Data Loading ---
  Future<void> refreshData() async {
    if (_refreshInFlight) return;
    _refreshInFlight = true;
    _setBusy(true);
    _errorMessage = null;
    try {
      final bundle = await _repository.loadAll();
      _semesters = bundle.semesters;
      _courses = bundle.courses;
      _exams = bundle.exams;
      _attendanceLogs = bundle.attendanceLogs;
      _notes = bundle.notes;

      if (_semesters.isEmpty) {
        // İlk bulut girişinde KTÜ 2026-2027 dönemlerini otomatik ekle.
        final defaults = KtuCatalogService.defaultKtuSemesters(
          sourceUrl: _catalogUrl,
        );
        final saved = <Semester>[];
        for (final sem in defaults) {
          saved.add(await _repository.upsertSemester(sem));
        }
        _semesters = saved;
      }

      if (_selectedSemesterId == null ||
          !_semesters.any((s) => s.id == _selectedSemesterId)) {
        final active = _semesters.firstWhere(
          (s) => s.isActive,
          orElse: () => _semesters.first,
        );
        _selectedSemesterId = active.id;
      }

      if (_notificationsEnabled) {
        final notifError = await _safeRescheduleNotifications();
        if (notifError != null) {
          _errorMessage = notifError;
        }
      }
    } catch (e) {
      _errorMessage = 'Veriler yüklenemedi: $e';
    } finally {
      _refreshInFlight = false;
      _setBusy(false);
    }
  }

  Future<void> setSelectedGrade(int? grade) async {
    final normalized =
        (grade != null && grade >= 1 && grade <= 4) ? grade : null;
    _selectedGrade = normalized;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefSelectedGradeKey, normalized ?? 0);
  }

  /// Canlı KTÜ Google Sheets ders programı ve sınav takvimini çekip
  /// mevcut kayıtları güncelleyerek (upsert) ekler.
  Future<String> syncFromKtuBilgisayar({
    int? grade,
    bool useCurrentGrade = true,
    String? scheduleUrl,
    String? examPageUrl,
  }) async {
    final sem = activeSemester;
    if (sem == null) {
      const msg = 'Önce aktif bir dönem seçin.';
      _lastSyncMessage = msg;
      notifyListeners();
      return msg;
    }

    final targetGrade = useCurrentGrade ? _selectedGrade : grade;
    final cleanSheetUrl = (scheduleUrl ?? _scheduleSheetUrl).trim().isEmpty
        ? SupabaseConfig.defaultKtuScheduleSheetUrl
        : (scheduleUrl ?? _scheduleSheetUrl).trim();
    final cleanExamUrl = (examPageUrl ?? _examPageUrl).trim().isEmpty
        ? SupabaseConfig.defaultKtuExamPageUrl
        : (examPageUrl ?? _examPageUrl).trim();

    _scheduleSheetUrl = cleanSheetUrl;
    _examPageUrl = cleanExamUrl;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefScheduleSheetUrlKey, cleanSheetUrl);
    await prefs.setString(_prefExamPageUrlKey, cleanExamUrl);

    _setBusy(true);
    try {
      final preview = await _syncService.fetchAll(
        activeSemester: sem,
        gradeFilter: targetGrade,
        scheduleSheetUrl: cleanSheetUrl,
        examPageUrl: cleanExamUrl,
      );

      final courseCounts = await _upsertParsedCourses(
        sem: sem,
        entries: preview.courses,
      );
      final examCounts = await _upsertParsedExams(
        sem: sem,
        entries: preview.exams,
        defaultGrade: targetGrade,
      );

      String? notifError;
      if (_notificationsEnabled) {
        notifError = await _safeRescheduleNotifications();
      }

      final parts = <String>[
        '${courseCounts.added} yeni ders, ${courseCounts.updated} ders güncellendi',
        '${examCounts.added} yeni sınav, ${examCounts.updated} sınav güncellendi',
      ];
      var msg = parts.join(' • ');
      if (preview.warnings.isNotEmpty) {
        msg = '$msg (Uyarı: ${preview.warnings.first})';
      }
      if (notifError != null) {
        msg = '$msg\n$notifError';
      }
      _lastSyncMessage = msg;
      return msg;
    } catch (e) {
      final msg = isDiagnosticUser
          ? 'Senkronizasyon hatası: ${e.toString().replaceAll(RegExp(r'https?://\S+'), '[kaynak]')}'
          : 'Senkronizasyon sırasında bir bağlantı hatası oluştu.';
      _lastSyncMessage = msg;
      return msg;
    } finally {
      _setBusy(false);
    }
  }

  /// Kullanıcının seçtiği yerel PDF veya CSV dosyasından sınav tarihlerini ayrıştırıp günceller.
  Future<String> importExamsFromFile({
    required Uint8List bytes,
    required String fileName,
    required ExamType examType,
  }) async {
    final sem = activeSemester;
    if (sem == null) {
      const msg = 'Önce aktif bir dönem seçin.';
      _lastSyncMessage = msg;
      notifyListeners();
      return msg;
    }

    _setBusy(true);
    try {
      final academicStartYear = sem.startDate.year;
      final isPdf = fileName.toLowerCase().endsWith('.pdf');
      final parsed = isPdf
          ? KtuBilgisayarSyncService.parseExamSchedulePdfBytes(
              bytes,
              examType: examType,
              academicStartYear: academicStartYear,
            )
          : KtuBilgisayarSyncService.parseExamScheduleCsv(
              utf8.decode(bytes, allowMalformed: true),
              examType: examType,
              academicStartYear: academicStartYear,
            );

      if (parsed.isEmpty) {
        final msg =
            '$fileName içinde ${examType.label} sınavı ayrıştırılamadı.';
        _lastSyncMessage = msg;
        return msg;
      }

      // Aktif sınıf seçiliyse yalnızca ilgili sınıfın dersleriyle eşleştir.
      final allowedCourses = activeCourses
          .map((c) => KtuBilgisayarSyncService.normalizeCourseName(c.name))
          .toSet();
      if (_selectedGrade == 1) {
        allowedCourses.addAll(<String>[
          'turk dili i',
          'turk dili ii',
          'ataturk ilkeleri ve inkilap tarihi i',
          'ataturk ilkeleri ve inkilap tarihi ii',
          'kok turkce',
        ]);
      }

      final filtered = (_selectedGrade != null && allowedCourses.isNotEmpty)
          ? parsed
              .where(
                (e) => allowedCourses.contains(
                  KtuBilgisayarSyncService.normalizeCourseName(e.courseName),
                ),
              )
              .toList()
          : parsed;

      final counts = await _upsertParsedExams(
        sem: sem,
        entries: filtered,
        defaultGrade: _selectedGrade,
      );

      String? notifError;
      if (_notificationsEnabled) {
        notifError = await _safeRescheduleNotifications();
      }

      var msg =
          '$fileName aktarıldı: ${counts.added} yeni sınav, ${counts.updated} sınav güncellendi.';
      if (notifError != null) {
        msg = '$msg\n$notifError';
      }
      _lastSyncMessage = msg;
      return msg;
    } catch (e) {
      final msg = 'Dosya ayrıştırma hatası: $e';
      _lastSyncMessage = msg;
      return msg;
    } finally {
      _setBusy(false);
    }
  }

  Future<({int added, int updated})> _upsertParsedCourses({
    required Semester sem,
    required List<ParsedCourseEntry> entries,
  }) async {
    var added = 0;
    var updated = 0;
    var colorIdx = _courses.length;

    for (final entry in entries) {
      final norm = KtuBilgisayarSyncService.normalizeCourseName(entry.name);
      Course? existing;
      for (final c in _courses) {
        if (c.semesterId == sem.id &&
            KtuBilgisayarSyncService.normalizeCourseName(c.name) == norm) {
          existing = c;
          break;
        }
      }

      final courseId = existing?.id ?? _uuid.v4();
      final newSchedules = entry.slots
          .map(
            (s) => CourseSchedule(
              id: _uuid.v4(),
              courseId: courseId,
              dayOfWeek: s.dayOfWeek,
              startTime: s.startTime,
              endTime: s.endTime,
              room: s.section.isNotEmpty
                  ? (s.room.isNotEmpty
                      ? '${s.section} Şb. • ${s.room}'
                      : '${s.section} Şb.')
                  : s.room,
            ),
          )
          .toList();

      final maxAbsence = Course.calculateAbsenceLimit(
        weeklyHours: entry.weeklyHours,
        isLabOrApplied: false,
      );

      final toSave = existing != null
          ? existing.copyWith(
              room: entry.room.isNotEmpty ? entry.room : existing.room,
              instructor: (existing.instructor.length > entry.instructor.length)
                  ? existing.instructor
                  : (entry.instructor.isNotEmpty
                      ? entry.instructor
                      : existing.instructor),
              weeklyHours: entry.weeklyHours,
              maxAbsenceHours: maxAbsence,
              gradeLevel: entry.gradeLevel,
              schedules: newSchedules,
            )
          : Course(
              id: courseId,
              semesterId: sem.id,
              name: entry.name,
              instructor: entry.instructor,
              room: entry.room,
              credits: entry.weeklyHours.clamp(2, 5),
              weeklyHours: entry.weeklyHours,
              maxAbsenceHours: maxAbsence,
              gradeLevel: entry.gradeLevel,
              colorHex: KtuColors.courseColorOptions[
                  colorIdx++ % KtuColors.courseColorOptions.length],
              schedules: newSchedules,
            );

      final saved = await _repository.upsertCourse(toSave);
      final list = List<Course>.from(_courses);
      final idx = list.indexWhere((c) => c.id == saved.id);
      if (idx >= 0) {
        list[idx] = saved;
        updated++;
      } else {
        list.add(saved);
        added++;
      }
      list.sort((a, b) => a.name.compareTo(b.name));
      _courses = list;
    }

    return (added: added, updated: updated);
  }

  Future<({int added, int updated})> _upsertParsedExams({
    required Semester sem,
    required List<ParsedExamEntry> entries,
    int? defaultGrade,
  }) async {
    var added = 0;
    var updated = 0;
    var colorIdx = _courses.length;

    for (final entry in entries) {
      final norm = KtuBilgisayarSyncService.normalizeCourseName(entry.courseName);
      Course? course;
      for (final c in _courses) {
        if (c.semesterId == sem.id &&
            KtuBilgisayarSyncService.normalizeCourseName(c.name) == norm) {
          course = c;
          break;
        }
      }

      if (course == null) {
        // 1. sınıf ortak dersleri (Türk Dili / Atatürk İlkeleri) otomatik oluştur.
        if (defaultGrade == 1 &&
            KtuBilgisayarSyncService.isGrade1CommonCourse(entry.courseName)) {
          final created = Course(
            id: _uuid.v4(),
            semesterId: sem.id,
            name: entry.courseName,
            room: 'Uzem',
            credits: 2,
            weeklyHours: 2,
            maxAbsenceHours: 8,
            gradeLevel: 1,
            colorHex: KtuColors.courseColorOptions[
                colorIdx++ % KtuColors.courseColorOptions.length],
          );
          course = await _repository.upsertCourse(created);
          _courses = <Course>[..._courses, course]
            ..sort((a, b) => a.name.compareTo(b.name));
        } else {
          continue;
        }
      }

      Exam? existingExam;
      for (final e in _exams) {
        if (e.courseId == course.id && e.examType == entry.examType) {
          existingExam = e;
          break;
        }
      }

      final toSave = existingExam != null
          ? existingExam.copyWith(
              title: entry.title,
              examDate: entry.examDate,
              location: entry.location.isNotEmpty
                  ? entry.location
                  : existingExam.location,
            )
          : Exam(
              id: _uuid.v4(),
              courseId: course.id,
              examType: entry.examType,
              title: entry.title,
              examDate: entry.examDate,
              location: entry.location,
              reminderDays: const <int>[7, 3, 1, 0],
            );

      final saved = await _repository.upsertExam(toSave);
      final list = List<Exam>.from(_exams);
      final idx = list.indexWhere((e) => e.id == saved.id);
      if (idx >= 0) {
        list[idx] = saved;
        updated++;
      } else {
        list.add(saved);
        added++;
      }
      list.sort((a, b) => a.examDate.compareTo(b.examDate));
      _exams = list;
    }

    return (added: added, updated: updated);
  }

  // --- Settings ---
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final raw = mode == ThemeMode.dark
        ? 'dark'
        : mode == ThemeMode.system
            ? 'system'
            : 'light';
    await prefs.setString(_prefThemeKey, raw);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    _notificationsEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefNotificationsKey, enabled);

    if (enabled) {
      await _notificationService.requestPermissions();
      await _safeRescheduleNotifications();
    } else {
      try {
        await _notificationService.cancelAll();
      } catch (_) {
        // Bildirim iptali hata verse bile ayarı koru.
      }
    }
  }

  Future<bool> sendTestNotification() async {
    return _notificationService.showTestNotification();
  }

  // --- KTÜ Katalog & Dönem Yönetimi ---
  Future<KtuCatalogResult> syncFromKtuCatalog(String url) async {
    final cleanedUrl = url.trim().isEmpty
        ? SupabaseConfig.defaultKtuCatalogUrl
        : url.trim();
    _catalogUrl = cleanedUrl;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCatalogUrlKey, cleanedUrl);

    _setBusy(true);
    try {
      final result = await _catalogService.fetchFromCatalog(cleanedUrl);
      _lastCatalogMessage = result.message;

      for (final fetched in result.semesters) {
        final existingIdx = _semesters.indexWhere(
          (s) =>
              s.academicYear == fetched.academicYear && s.term == fetched.term,
        );
        final toSave = existingIdx >= 0
            ? _semesters[existingIdx].copyWith(
                name: fetched.name,
                startDate: fetched.startDate,
                endDate: fetched.endDate,
                sourceUrl: fetched.sourceUrl,
              )
            : fetched.copyWith(id: _uuid.v4());
        final saved = await _repository.upsertSemester(toSave);
        if (existingIdx >= 0) {
          _semesters = List<Semester>.from(_semesters)..[existingIdx] = saved;
        } else {
          _semesters = <Semester>[..._semesters, saved];
        }
      }

      if (_selectedSemesterId == null && _semesters.isNotEmpty) {
        _selectedSemesterId = _semesters.first.id;
      }
      return result;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> selectSemester(String semesterId) async {
    _selectedSemesterId = semesterId;
    await _repository.setActiveSemester(semesterId);
    _semesters = _semesters
        .map((s) => s.copyWith(isActive: s.id == semesterId))
        .toList();
    notifyListeners();
  }

  Future<void> saveSemester(Semester semester) async {
    final isNew = semester.id.isEmpty;
    final toSave = isNew ? semester.copyWith(id: _uuid.v4()) : semester;
    final saved = await _repository.upsertSemester(toSave);
    final updated = List<Semester>.from(_semesters);
    final idx = updated.indexWhere((s) => s.id == saved.id);
    if (idx >= 0) {
      updated[idx] = saved;
    } else {
      updated.add(saved);
    }
    _semesters = updated;
    if (saved.isActive) {
      await selectSemester(saved.id);
    } else {
      notifyListeners();
    }
  }

  Future<void> deleteSemester(String semesterId) async {
    await _repository.deleteSemester(semesterId);
    final removedCourseIds = _courses
        .where((c) => c.semesterId == semesterId)
        .map((c) => c.id)
        .toSet();
    _semesters = _semesters.where((s) => s.id != semesterId).toList();
    _courses = _courses.where((c) => c.semesterId != semesterId).toList();
    _exams = _exams.where((e) => !removedCourseIds.contains(e.courseId)).toList();
    _attendanceLogs = _attendanceLogs
        .where((l) => !removedCourseIds.contains(l.courseId))
        .toList();
    _notes = _notes.where((n) => !removedCourseIds.contains(n.courseId)).toList();
    if (_selectedSemesterId == semesterId) {
      _selectedSemesterId = _semesters.isNotEmpty ? _semesters.first.id : null;
    }
    notifyListeners();
  }

  // --- Ders CRUD ---
  Future<Course> saveCourse(Course course) async {
    final semId = course.semesterId.isNotEmpty
        ? course.semesterId
        : (activeSemester?.id ?? '');
    final courseId = course.id.isEmpty ? _uuid.v4() : course.id;
    final normalized = course.copyWith(
      id: courseId,
      semesterId: semId,
      schedules: course.schedules
          .map(
            (s) => s.copyWith(
              id: s.id.isEmpty ? _uuid.v4() : s.id,
              courseId: courseId,
            ),
          )
          .toList(),
    );

    final saved = await _repository.upsertCourse(normalized);
    final updated = List<Course>.from(_courses);
    final idx = updated.indexWhere((c) => c.id == saved.id);
    if (idx >= 0) {
      updated[idx] = saved;
    } else {
      updated.add(saved);
    }
    updated.sort((a, b) => a.name.compareTo(b.name));
    _courses = updated;
    notifyListeners();
    return saved;
  }

  Future<void> deleteCourse(String courseId) async {
    final relatedExams =
        _exams.where((e) => e.courseId == courseId).toList();
    for (final exam in relatedExams) {
      try {
        await _notificationService.cancelExamReminders(exam.id);
      } catch (_) {
        // Silme işlemini engelleme.
      }
    }
    await _repository.deleteCourse(courseId);
    _courses = _courses.where((c) => c.id != courseId).toList();
    _exams = _exams.where((e) => e.courseId != courseId).toList();
    _attendanceLogs =
        _attendanceLogs.where((l) => l.courseId != courseId).toList();
    _notes = _notes.where((n) => n.courseId != courseId).toList();
    notifyListeners();
  }

  // --- Sınav CRUD ---
  Future<Exam> saveExam(Exam exam) async {
    final normalized = exam.id.isEmpty ? exam.copyWith(id: _uuid.v4()) : exam;
    final saved = await _repository.upsertExam(normalized);
    final updated = List<Exam>.from(_exams);
    final idx = updated.indexWhere((e) => e.id == saved.id);
    if (idx >= 0) {
      updated[idx] = saved;
    } else {
      updated.add(saved);
    }
    updated.sort((a, b) => a.examDate.compareTo(b.examDate));
    _exams = updated;

    if (_notificationsEnabled) {
      final courseName = courseById(saved.courseId)?.name ?? 'Ders';
      try {
        await _notificationService.scheduleExamReminders(saved, courseName);
      } catch (_) {
        // Sınav kaydı başarıyla tamamlandı.
      }
    }
    notifyListeners();
    return saved;
  }

  Future<void> deleteExam(String examId) async {
    try {
      await _notificationService.cancelExamReminders(examId);
    } catch (_) {
      // Silme işlemini engelleme.
    }
    await _repository.deleteExam(examId);
    _exams = _exams.where((e) => e.id != examId).toList();
    notifyListeners();
  }

  // --- Devamsızlık CRUD ---
  Future<AttendanceLog> addAttendance({
    required String courseId,
    required DateTime date,
    required int hours,
    String reason = '',
  }) async {
    final log = AttendanceLog(
      id: _uuid.v4(),
      courseId: courseId,
      date: date,
      hours: hours,
      reason: reason.trim(),
    );
    final saved = await _repository.addAttendanceLog(log);
    _attendanceLogs = <AttendanceLog>[saved, ..._attendanceLogs];
    notifyListeners();
    return saved;
  }

  Future<void> deleteAttendance(String logId) async {
    await _repository.deleteAttendanceLog(logId);
    _attendanceLogs = _attendanceLogs.where((l) => l.id != logId).toList();
    notifyListeners();
  }

  // --- Not & Dosya Eki CRUD ---
  Future<CourseNote> saveNote(CourseNote note) async {
    final now = DateTime.now();
    final normalized = note.id.isEmpty
        ? note.copyWith(id: _uuid.v4(), createdAt: now, updatedAt: now)
        : note.copyWith(updatedAt: now);
    final saved = await _repository.upsertNote(normalized);
    final updated = List<CourseNote>.from(_notes);
    final idx = updated.indexWhere((n) => n.id == saved.id);
    if (idx >= 0) {
      // Mevcut ekleri koru.
      updated[idx] = saved.copyWith(attachments: updated[idx].attachments);
    } else {
      updated.insert(0, saved);
    }
    _notes = updated;
    notifyListeners();
    return idx >= 0 ? _notes[idx] : saved;
  }

  Future<void> deleteNote(String noteId) async {
    await _repository.deleteNote(noteId);
    _notes = _notes.where((n) => n.id != noteId).toList();
    notifyListeners();
  }

  Future<NoteAttachment> uploadAttachment({
    required String noteId,
    required String fileName,
    required Uint8List bytes,
    required AttachmentType fileType,
    required String mimeType,
  }) async {
    final attachment = await _repository.uploadAttachment(
      noteId: noteId,
      fileName: fileName,
      bytes: bytes,
      fileType: fileType,
      mimeType: mimeType,
    );
    _notes = _notes.map((n) {
      if (n.id == noteId) {
        return n.copyWith(
          attachments: <NoteAttachment>[...n.attachments, attachment],
          updatedAt: DateTime.now(),
        );
      }
      return n;
    }).toList();
    notifyListeners();
    return attachment;
  }

  Future<void> deleteAttachment(NoteAttachment attachment) async {
    await _repository.deleteAttachment(attachment);
    _notes = _notes.map((n) {
      if (n.id == attachment.noteId) {
        return n.copyWith(
          attachments: n.attachments
              .where((a) => a.id != attachment.id)
              .toList(),
          updatedAt: DateTime.now(),
        );
      }
      return n;
    }).toList();
    notifyListeners();
  }

  void _clearData() {
    _semesters = const [];
    _courses = const [];
    _exams = const [];
    _attendanceLogs = const [];
    _notes = const [];
    _selectedSemesterId = null;
    _errorMessage = null;
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }
}
