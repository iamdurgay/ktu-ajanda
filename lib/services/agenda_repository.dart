import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/config/supabase_config.dart';
import '../models/attendance_log.dart';
import '../models/course.dart';
import '../models/course_note.dart';
import '../models/exam.dart';
import '../models/semester.dart';
import 'ktu_catalog_service.dart';

class AgendaBundle {
  const AgendaBundle({
    required this.semesters,
    required this.courses,
    required this.exams,
    required this.attendanceLogs,
    required this.notes,
  });

  final List<Semester> semesters;
  final List<Course> courses;
  final List<Exam> exams;
  final List<AttendanceLog> attendanceLogs;
  final List<CourseNote> notes;
}

abstract class AgendaRepository {
  bool get isCloud;

  Future<AgendaBundle> loadAll();

  Future<Semester> upsertSemester(Semester semester);
  Future<void> deleteSemester(String semesterId);
  Future<void> setActiveSemester(String semesterId);

  Future<Course> upsertCourse(Course course);
  Future<void> deleteCourse(String courseId);

  Future<Exam> upsertExam(Exam exam);
  Future<void> deleteExam(String examId);

  Future<AttendanceLog> addAttendanceLog(AttendanceLog log);
  Future<void> deleteAttendanceLog(String logId);

  Future<CourseNote> upsertNote(CourseNote note);
  Future<void> deleteNote(String noteId);

  Future<NoteAttachment> uploadAttachment({
    required String noteId,
    required String fileName,
    required Uint8List bytes,
    required AttachmentType fileType,
    required String mimeType,
  });

  Future<void> deleteAttachment(NoteAttachment attachment);
}

// ============================================================================
// SUPABASE BULUT REPOSITORY
// ============================================================================
class SupabaseAgendaRepository implements AgendaRepository {
  SupabaseAgendaRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  @override
  bool get isCloud => true;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Oturum açık değil. Lütfen giriş yapın.');
    }
    return user.id;
  }

  @override
  Future<AgendaBundle> loadAll() async {
    final uid = _userId;

    final results = await Future.wait<dynamic>([
      _client
          .from('semesters')
          .select()
          .eq('user_id', uid)
          .order('start_date', ascending: true),
      _client
          .from('courses')
          .select()
          .eq('user_id', uid)
          .order('name', ascending: true),
      _client
          .from('course_schedules')
          .select()
          .eq('user_id', uid)
          .order('day_of_week', ascending: true),
      _client
          .from('exams')
          .select()
          .eq('user_id', uid)
          .order('exam_date', ascending: true),
      _client
          .from('attendance_logs')
          .select()
          .eq('user_id', uid)
          .order('log_date', ascending: false),
      _client
          .from('course_notes')
          .select()
          .eq('user_id', uid)
          .order('updated_at', ascending: false),
      _client
          .from('note_attachments')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: true),
    ]);

    final semesterRows = (results[0] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final courseRows = (results[1] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final scheduleRows = (results[2] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final examRows = (results[3] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final attendanceRows = (results[4] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final noteRows = (results[5] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final attachmentRows = (results[6] as List<dynamic>)
        .cast<Map<String, dynamic>>();

    final schedulesByCourse = <String, List<CourseSchedule>>{};
    for (final row in scheduleRows) {
      final schedule = CourseSchedule.fromJson(row);
      schedulesByCourse.putIfAbsent(schedule.courseId, () => []).add(schedule);
    }

    final attachmentsByNote = <String, List<NoteAttachment>>{};
    for (final row in attachmentRows) {
      var attachment = NoteAttachment.fromJson(row);
      if (attachment.storagePath.isNotEmpty) {
        try {
          final signedUrl = await _client.storage
              .from(SupabaseConfig.storageBucket)
              .createSignedUrl(attachment.storagePath, 60 * 60 * 24);
          attachment = attachment.copyWith(signedUrl: signedUrl);
        } catch (_) {
          // Signed URL oluşturulamadıysa metadata korunur.
        }
      }
      attachmentsByNote.putIfAbsent(attachment.noteId, () => []).add(attachment);
    }

    return AgendaBundle(
      semesters: semesterRows.map(Semester.fromJson).toList(),
      courses: courseRows
          .map(
            (row) => Course.fromJson(
              row,
              schedules: schedulesByCourse[row['id'] as String] ?? const [],
            ),
          )
          .toList(),
      exams: examRows.map(Exam.fromJson).toList(),
      attendanceLogs: attendanceRows.map(AttendanceLog.fromJson).toList(),
      notes: noteRows
          .map(
            (row) => CourseNote.fromJson(
              row,
              attachments: attachmentsByNote[row['id'] as String] ?? const [],
            ),
          )
          .toList(),
    );
  }

  @override
  Future<Semester> upsertSemester(Semester semester) async {
    final uid = _userId;
    final id = _ensureUuid(semester.id);
    final normalized = semester.copyWith(id: id);
    await _client.from('semesters').upsert(normalized.toJson(userId: uid));
    return normalized;
  }

  @override
  Future<void> deleteSemester(String semesterId) async {
    await _client
        .from('semesters')
        .delete()
        .eq('id', semesterId)
        .eq('user_id', _userId);
  }

  @override
  Future<void> setActiveSemester(String semesterId) async {
    final uid = _userId;
    await _client
        .from('semesters')
        .update({'is_active': false})
        .eq('user_id', uid);
    await _client
        .from('semesters')
        .update({'is_active': true})
        .eq('id', semesterId)
        .eq('user_id', uid);
  }

  @override
  Future<Course> upsertCourse(Course course) async {
    final uid = _userId;
    final courseId = _ensureUuid(course.id);
    final normalizedCourse = course.copyWith(id: courseId);

    await _client
        .from('courses')
        .upsert(normalizedCourse.toJson(userId: uid));

    await _client
        .from('course_schedules')
        .delete()
        .eq('course_id', courseId)
        .eq('user_id', uid);

    final updatedSchedules = normalizedCourse.schedules
        .map(
          (s) => s.copyWith(
            id: _ensureUuid(s.id),
            courseId: courseId,
          ),
        )
        .toList();

    if (updatedSchedules.isNotEmpty) {
      await _client.from('course_schedules').insert(
            updatedSchedules.map((s) => s.toJson(userId: uid)).toList(),
          );
    }

    return normalizedCourse.copyWith(schedules: updatedSchedules);
  }

  @override
  Future<void> deleteCourse(String courseId) async {
    await _client
        .from('courses')
        .delete()
        .eq('id', courseId)
        .eq('user_id', _userId);
  }

  @override
  Future<Exam> upsertExam(Exam exam) async {
    final uid = _userId;
    final id = _ensureUuid(exam.id);
    final normalized = exam.copyWith(id: id);
    await _client.from('exams').upsert(normalized.toJson(userId: uid));
    return normalized;
  }

  @override
  Future<void> deleteExam(String examId) async {
    await _client
        .from('exams')
        .delete()
        .eq('id', examId)
        .eq('user_id', _userId);
  }

  @override
  Future<AttendanceLog> addAttendanceLog(AttendanceLog log) async {
    final uid = _userId;
    final id = _ensureUuid(log.id);
    final normalized = log.copyWith(id: id);
    await _client
        .from('attendance_logs')
        .insert(normalized.toJson(userId: uid));
    return normalized;
  }

  @override
  Future<void> deleteAttendanceLog(String logId) async {
    await _client
        .from('attendance_logs')
        .delete()
        .eq('id', logId)
        .eq('user_id', _userId);
  }

  @override
  Future<CourseNote> upsertNote(CourseNote note) async {
    final uid = _userId;
    final id = _ensureUuid(note.id);
    final normalized = note.copyWith(id: id, updatedAt: DateTime.now());
    await _client
        .from('course_notes')
        .upsert(normalized.toJson(userId: uid));
    return normalized;
  }

  @override
  Future<void> deleteNote(String noteId) async {
    final uid = _userId;
    final rows = await _client
        .from('note_attachments')
        .select('storage_path')
        .eq('note_id', noteId)
        .eq('user_id', uid);
    final paths = (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((r) => (r['storage_path'] as String?) ?? '')
        .where((p) => p.isNotEmpty)
        .toList();

    if (paths.isNotEmpty) {
      try {
        await _client.storage.from(SupabaseConfig.storageBucket).remove(paths);
      } catch (_) {
        // Dosya önceden silinmiş olabilir.
      }
    }

    await _client
        .from('course_notes')
        .delete()
        .eq('id', noteId)
        .eq('user_id', uid);
  }

  @override
  Future<NoteAttachment> uploadAttachment({
    required String noteId,
    required String fileName,
    required Uint8List bytes,
    required AttachmentType fileType,
    required String mimeType,
  }) async {
    final uid = _userId;
    final attachmentId = _uuid.v4();
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath = '$uid/$noteId/${attachmentId}_$safeName';

    await _client.storage.from(SupabaseConfig.storageBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );

    final signedUrl = await _client.storage
        .from(SupabaseConfig.storageBucket)
        .createSignedUrl(storagePath, 60 * 60 * 24);

    final attachment = NoteAttachment(
      id: attachmentId,
      noteId: noteId,
      fileName: fileName,
      fileType: fileType,
      mimeType: mimeType,
      fileSize: bytes.length,
      storagePath: storagePath,
      signedUrl: signedUrl,
      createdAt: DateTime.now(),
    );

    await _client
        .from('note_attachments')
        .insert(attachment.toJson(userId: uid));
    return attachment;
  }

  @override
  Future<void> deleteAttachment(NoteAttachment attachment) async {
    final uid = _userId;
    if (attachment.storagePath.isNotEmpty) {
      try {
        await _client.storage
            .from(SupabaseConfig.storageBucket)
            .remove(<String>[attachment.storagePath]);
      } catch (_) {
        // Storage kaydı yoksa DB kaydını yine temizle.
      }
    }
    await _client
        .from('note_attachments')
        .delete()
        .eq('id', attachment.id)
        .eq('user_id', uid);
  }

  static String _ensureUuid(String candidate) {
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(candidate);
    return isUuid ? candidate : _uuid.v4();
  }
}

// ============================================================================
// YEREL / DEMO REPOSITORY (SharedPreferences)
// ============================================================================
class LocalAgendaRepository implements AgendaRepository {
  static const String _storageKey = 'ktu_ajanda_local_bundle_v1';
  static const _uuid = Uuid();

  @override
  bool get isCloud => false;

  @override
  Future<AgendaBundle> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      final seed = _createInitialSeed();
      await _saveBundle(seed);
      return seed;
    }

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final semesters = ((decoded['semesters'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(Semester.fromJson)
          .toList();
      final courses = ((decoded['courses'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(Course.fromJson)
          .toList();
      final exams = ((decoded['exams'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(Exam.fromJson)
          .toList();
      final logs = ((decoded['attendance_logs'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(AttendanceLog.fromJson)
          .toList();
      final notes = ((decoded['notes'] as List<dynamic>?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(CourseNote.fromJson)
          .toList();

      return AgendaBundle(
        semesters: semesters,
        courses: courses,
        exams: exams,
        attendanceLogs: logs,
        notes: notes,
      );
    } catch (_) {
      final seed = _createInitialSeed();
      await _saveBundle(seed);
      return seed;
    }
  }

  Future<void> _saveBundle(AgendaBundle bundle) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = <String, dynamic>{
      'semesters': bundle.semesters.map((s) => s.toJson()).toList(),
      'courses': bundle.courses
          .map((c) => c.toJson(includeSchedules: true))
          .toList(),
      'exams': bundle.exams.map((e) => e.toJson()).toList(),
      'attendance_logs': bundle.attendanceLogs.map((l) => l.toJson()).toList(),
      'notes': bundle.notes
          .map((n) => n.toJson(includeLocalAttachments: true))
          .toList(),
    };
    await prefs.setString(_storageKey, jsonEncode(payload));
  }

  @override
  Future<Semester> upsertSemester(Semester semester) async {
    final bundle = await loadAll();
    final updated = List<Semester>.from(bundle.semesters);
    final idx = updated.indexWhere((s) => s.id == semester.id);
    if (idx >= 0) {
      updated[idx] = semester;
    } else {
      updated.add(semester);
    }
    await _saveBundle(
      AgendaBundle(
        semesters: updated,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: bundle.notes,
      ),
    );
    return semester;
  }

  @override
  Future<void> deleteSemester(String semesterId) async {
    final bundle = await loadAll();
    final removedCourseIds = bundle.courses
        .where((c) => c.semesterId == semesterId)
        .map((c) => c.id)
        .toSet();
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters.where((s) => s.id != semesterId).toList(),
        courses:
            bundle.courses.where((c) => c.semesterId != semesterId).toList(),
        exams: bundle.exams
            .where((e) => !removedCourseIds.contains(e.courseId))
            .toList(),
        attendanceLogs: bundle.attendanceLogs
            .where((l) => !removedCourseIds.contains(l.courseId))
            .toList(),
        notes: bundle.notes
            .where((n) => !removedCourseIds.contains(n.courseId))
            .toList(),
      ),
    );
  }

  @override
  Future<void> setActiveSemester(String semesterId) async {
    final bundle = await loadAll();
    final updated = bundle.semesters
        .map((s) => s.copyWith(isActive: s.id == semesterId))
        .toList();
    await _saveBundle(
      AgendaBundle(
        semesters: updated,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: bundle.notes,
      ),
    );
  }

  @override
  Future<Course> upsertCourse(Course course) async {
    final bundle = await loadAll();
    final updated = List<Course>.from(bundle.courses);
    final idx = updated.indexWhere((c) => c.id == course.id);
    if (idx >= 0) {
      updated[idx] = course;
    } else {
      updated.add(course);
    }
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: updated,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: bundle.notes,
      ),
    );
    return course;
  }

  @override
  Future<void> deleteCourse(String courseId) async {
    final bundle = await loadAll();
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses.where((c) => c.id != courseId).toList(),
        exams: bundle.exams.where((e) => e.courseId != courseId).toList(),
        attendanceLogs:
            bundle.attendanceLogs.where((l) => l.courseId != courseId).toList(),
        notes: bundle.notes.where((n) => n.courseId != courseId).toList(),
      ),
    );
  }

  @override
  Future<Exam> upsertExam(Exam exam) async {
    final bundle = await loadAll();
    final updated = List<Exam>.from(bundle.exams);
    final idx = updated.indexWhere((e) => e.id == exam.id);
    if (idx >= 0) {
      updated[idx] = exam;
    } else {
      updated.add(exam);
    }
    updated.sort((a, b) => a.examDate.compareTo(b.examDate));
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: updated,
        attendanceLogs: bundle.attendanceLogs,
        notes: bundle.notes,
      ),
    );
    return exam;
  }

  @override
  Future<void> deleteExam(String examId) async {
    final bundle = await loadAll();
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams.where((e) => e.id != examId).toList(),
        attendanceLogs: bundle.attendanceLogs,
        notes: bundle.notes,
      ),
    );
  }

  @override
  Future<AttendanceLog> addAttendanceLog(AttendanceLog log) async {
    final bundle = await loadAll();
    final updated = <AttendanceLog>[log, ...bundle.attendanceLogs];
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: updated,
        notes: bundle.notes,
      ),
    );
    return log;
  }

  @override
  Future<void> deleteAttendanceLog(String logId) async {
    final bundle = await loadAll();
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs:
            bundle.attendanceLogs.where((l) => l.id != logId).toList(),
        notes: bundle.notes,
      ),
    );
  }

  @override
  Future<CourseNote> upsertNote(CourseNote note) async {
    final bundle = await loadAll();
    final updated = List<CourseNote>.from(bundle.notes);
    final idx = updated.indexWhere((n) => n.id == note.id);
    final stamped = note.copyWith(updatedAt: DateTime.now());
    if (idx >= 0) {
      updated[idx] = stamped;
    } else {
      updated.insert(0, stamped);
    }
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: updated,
      ),
    );
    return stamped;
  }

  @override
  Future<void> deleteNote(String noteId) async {
    final bundle = await loadAll();
    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: bundle.notes.where((n) => n.id != noteId).toList(),
      ),
    );
  }

  @override
  Future<NoteAttachment> uploadAttachment({
    required String noteId,
    required String fileName,
    required Uint8List bytes,
    required AttachmentType fileType,
    required String mimeType,
  }) async {
    // Yerel modda görseller küçükse base64 olarak önizlenebilir,
    // PDF'ler ise metadata olarak saklanır (bulut senkronizasyonu Supabase ile).
    final shouldEmbedBytes =
        fileType == AttachmentType.image && bytes.length <= 1200000;
    final attachment = NoteAttachment(
      id: _uuid.v4(),
      noteId: noteId,
      fileName: fileName,
      fileType: fileType,
      mimeType: mimeType,
      fileSize: bytes.length,
      storagePath: 'local/$noteId/$fileName',
      localBytesBase64: shouldEmbedBytes ? base64Encode(bytes) : null,
      createdAt: DateTime.now(),
    );

    final bundle = await loadAll();
    final updatedNotes = bundle.notes.map((n) {
      if (n.id == noteId) {
        return n.copyWith(
          attachments: <NoteAttachment>[...n.attachments, attachment],
          updatedAt: DateTime.now(),
        );
      }
      return n;
    }).toList();

    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: updatedNotes,
      ),
    );
    return attachment;
  }

  @override
  Future<void> deleteAttachment(NoteAttachment attachment) async {
    final bundle = await loadAll();
    final updatedNotes = bundle.notes.map((n) {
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

    await _saveBundle(
      AgendaBundle(
        semesters: bundle.semesters,
        courses: bundle.courses,
        exams: bundle.exams,
        attendanceLogs: bundle.attendanceLogs,
        notes: updatedNotes,
      ),
    );
  }

  AgendaBundle _createInitialSeed() {
    final now = DateTime.now();
    final semesters = KtuCatalogService.defaultKtuSemesters(referenceDate: now);
    final activeSemester =
        semesters.firstWhere((s) => s.isActive, orElse: () => semesters.first);

    final c1Id = _uuid.v4();
    final c2Id = _uuid.v4();
    final c3Id = _uuid.v4();

    final courses = <Course>[
      Course(
        id: c1Id,
        semesterId: activeSemester.id,
        code: 'TDE101',
        name: 'Osmanlı Türkçesi I',
        instructor: 'Prof. Dr. Örnek Öğretim Üyesi',
        room: 'Edebiyat B-204',
        credits: 4,
        weeklyHours: 3,
        maxAbsenceHours: Course.calculateAbsenceLimit(
          weeklyHours: 3,
          isLabOrApplied: false,
        ),
        colorHex: '#00406C',
        schedules: <CourseSchedule>[
          CourseSchedule(
            id: _uuid.v4(),
            courseId: c1Id,
            dayOfWeek: DateTime.monday,
            startTime: '09:00',
            endTime: '11:45',
            room: 'Edebiyat B-204',
          ),
        ],
      ),
      Course(
        id: c2Id,
        semesterId: activeSemester.id,
        code: 'TDE103',
        name: 'Türkiye Türkçesi Ses Bilgisi',
        instructor: 'Doç. Dr. Örnek Öğretim Üyesi',
        room: 'Edebiyat A-108',
        credits: 3,
        weeklyHours: 3,
        maxAbsenceHours: Course.calculateAbsenceLimit(
          weeklyHours: 3,
          isLabOrApplied: false,
        ),
        colorHex: '#0066B3',
        schedules: <CourseSchedule>[
          CourseSchedule(
            id: _uuid.v4(),
            courseId: c2Id,
            dayOfWeek: DateTime.wednesday,
            startTime: '13:00',
            endTime: '15:45',
            room: 'Edebiyat A-108',
          ),
        ],
      ),
      Course(
        id: c3Id,
        semesterId: activeSemester.id,
        code: 'TDE105',
        name: 'Eski Türk Edebiyatına Giriş',
        instructor: 'Dr. Öğr. Üyesi Örnek Hoca',
        room: 'Edebiyat B-112',
        credits: 3,
        weeklyHours: 2,
        maxAbsenceHours: Course.calculateAbsenceLimit(
          weeklyHours: 2,
          isLabOrApplied: false,
        ),
        colorHex: '#0D9488',
        schedules: <CourseSchedule>[
          CourseSchedule(
            id: _uuid.v4(),
            courseId: c3Id,
            dayOfWeek: DateTime.friday,
            startTime: '10:00',
            endTime: '11:50',
            room: 'Edebiyat B-112',
          ),
        ],
      ),
    ];

    final exams = <Exam>[
      Exam(
        id: _uuid.v4(),
        courseId: c1Id,
        examType: ExamType.vize,
        title: 'Ara Sınav (Vize)',
        examDate: DateTime(now.year, now.month, now.day, 10, 0)
            .add(const Duration(days: 5)),
        location: 'Edebiyat Derslik 3',
        weight: 40,
        notes: 'İlk 6 haftanın metin okuma ve imla kuralları dahil.',
        reminderDays: const <int>[7, 3, 1, 0],
      ),
      Exam(
        id: _uuid.v4(),
        courseId: c2Id,
        examType: ExamType.finalExam,
        title: 'Yarıyıl Sonu (Final)',
        examDate: DateTime(now.year, now.month, now.day, 14, 0)
            .add(const Duration(days: 22)),
        location: 'Edebiyat Amfi 1',
        weight: 60,
        notes: 'Ünlü-ünsüz uyumları ve ses olayları kapsamlı tekrar.',
        reminderDays: const <int>[7, 3, 1, 0],
      ),
      Exam(
        id: _uuid.v4(),
        courseId: c3Id,
        examType: ExamType.quiz,
        title: 'Nazım Şekilleri Kısa Sınav',
        examDate: DateTime(now.year, now.month, now.day, 10, 30)
            .add(const Duration(days: 12)),
        location: 'Edebiyat B-112',
        weight: 15,
        reminderDays: const <int>[3, 1, 0],
      ),
    ];

    final attendanceLogs = <AttendanceLog>[
      AttendanceLog(
        id: _uuid.v4(),
        courseId: c1Id,
        date: now.subtract(const Duration(days: 6)),
        hours: 2,
        reason: 'Örnek kayıt (silebilir veya düzenleyebilirsiniz)',
      ),
      AttendanceLog(
        id: _uuid.v4(),
        courseId: c3Id,
        date: now.subtract(const Duration(days: 10)),
        hours: 6,
        reason: 'Raporlu gün (sınır uyarısı örneği)',
      ),
    ];

    final notes = <CourseNote>[
      CourseNote(
        id: _uuid.v4(),
        courseId: c1Id,
        title: 'Osmanlı Türkçesi – Giriş ve Ekler Özeti',
        content:
            '• Ek-fiil ve iyelik eklerinin yazım kurallarını karşılaştır.\n'
            '• Vize öncesi 3 metin çözümlemesi yapılacak.\n'
            '• Bu nota sağ üstteki butonlardan PDF veya tahta fotoğrafı ekleyebilirsiniz.',
        isPinned: true,
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 3)),
      ),
    ];

    return AgendaBundle(
      semesters: semesters,
      courses: courses,
      exams: exams,
      attendanceLogs: attendanceLogs,
      notes: notes,
    );
  }
}
