import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/config/supabase_config.dart';
import '../models/attendance_log.dart';
import '../models/course.dart';
import '../models/course_note.dart';
import '../models/exam.dart';
import '../models/semester.dart';
import '../services/agenda_repository.dart';
import '../services/ktu_catalog_service.dart';
import '../services/notification_service.dart';

class AppState extends ChangeNotifier {
  AppState({
    KtuCatalogService? catalogService,
    NotificationService? notificationService,
  })  : _catalogService = catalogService ?? const KtuCatalogService(),
        _notificationService =
            notificationService ?? NotificationService.instance;

  final KtuCatalogService _catalogService;
  final NotificationService _notificationService;
  static const _uuid = Uuid();

  static const String _prefThemeKey = 'ktu_ajanda_theme_mode';
  static const String _prefCatalogUrlKey = 'ktu_ajanda_catalog_url';
  static const String _prefDemoModeKey = 'ktu_ajanda_demo_mode';
  static const String _prefNotificationsKey = 'ktu_ajanda_notifications';

  AgendaRepository _repository = LocalAgendaRepository();
  StreamSubscription<AuthState>? _authSubscription;

  bool _initializing = true;
  bool _busy = false;
  bool _demoMode = false;
  bool _notificationsEnabled = true;
  ThemeMode _themeMode = ThemeMode.light;
  String _catalogUrl = SupabaseConfig.defaultKtuCatalogUrl;
  String? _errorMessage;
  String? _lastCatalogMessage;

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
  ThemeMode get themeMode => _themeMode;
  String get catalogUrl => _catalogUrl;
  String? get errorMessage => _errorMessage;
  String? get lastCatalogMessage => _lastCatalogMessage;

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

  List<Course> get activeCourses {
    final sem = activeSemester;
    if (sem == null) return _courses;
    return _courses.where((c) => c.semesterId == sem.id).toList();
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
    _notificationsEnabled = prefs.getBool(_prefNotificationsKey) ?? true;
    _demoMode = prefs.getBool(_prefDemoModeKey) ?? false;

    if (SupabaseConfig.isConfigured) {
      final client = Supabase.instance.client;
      _authSubscription?.cancel();
      _authSubscription = client.auth.onAuthStateChange.listen((data) {
        final session = data.session;
        if (session != null) {
          _demoMode = false;
          _repository = SupabaseAgendaRepository(client);
          refreshData();
        } else if (!_demoMode) {
          _clearData();
          notifyListeners();
        }
      });

      if (client.auth.currentSession != null) {
        _demoMode = false;
        _repository = SupabaseAgendaRepository(client);
        await refreshData();
      } else if (_demoMode) {
        _repository = LocalAgendaRepository();
        await refreshData();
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
  Future<void> enterDemoMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDemoModeKey, true);
    _demoMode = true;
    _errorMessage = null;
    _repository = LocalAgendaRepository();
    await refreshData();
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı. Yerel Demo Modu ile devam edebilirsiniz.';
    }
    _setBusy(true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDemoModeKey, false);
      _demoMode = false;
      _repository = SupabaseAgendaRepository(Supabase.instance.client);
      await refreshData();
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Giriş yapılamadı. İnternet bağlantınızı kontrol edin.';
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı.';
    }
    _setBusy(true);
    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: <String, dynamic>{'full_name': fullName.trim()},
      );
      if (response.session != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefDemoModeKey, false);
        _demoMode = false;
        _repository = SupabaseAgendaRepository(Supabase.instance.client);
        await refreshData();
        return null;
      }
      return 'Kayıt başarılı! E-posta adresinize gönderilen doğrulama bağlantısına tıklayıp giriş yapabilirsiniz.';
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Kayıt oluşturulurken bir hata oluştu.';
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> resetPassword(String email) async {
    if (!SupabaseConfig.isConfigured) {
      return 'Supabase yapılandırması bulunamadı.';
    }
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email.trim());
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Şifre sıfırlama bağlantısı gönderilemedi.';
    }
  }

  Future<void> signOut() async {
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

  // --- Sync & Data Loading ---
  Future<void> refreshData() async {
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
        await _notificationService.rescheduleAll(_exams, _courses);
      }
    } catch (e) {
      _errorMessage = 'Veriler yüklenemedi: $e';
    } finally {
      _setBusy(false);
    }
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
      await _notificationService.rescheduleAll(_exams, _courses);
    } else {
      await _notificationService.cancelAll();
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
      await _notificationService.cancelExamReminders(exam.id);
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
      await _notificationService.scheduleExamReminders(saved, courseName);
    }
    notifyListeners();
    return saved;
  }

  Future<void> deleteExam(String examId) async {
    await _notificationService.cancelExamReminders(examId);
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
