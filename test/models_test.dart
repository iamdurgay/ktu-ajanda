import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:universite_ajandam/models/course.dart';
import 'package:universite_ajandam/models/exam.dart';
import 'package:universite_ajandam/models/semester.dart';
import 'package:universite_ajandam/services/ktu_bilgisayar_sync_service.dart';
import 'package:universite_ajandam/services/ktu_catalog_service.dart';

void main() {
  group('Exam countdown and urgency', () {
    test('calculates remaining days and urgency accurately', () {
      final now = DateTime(2026, 12, 21, 10, 0);

      final criticalExam = Exam(
        id: '1',
        courseId: 'c1',
        examType: ExamType.vize,
        title: 'Vize',
        examDate: DateTime(2026, 12, 23, 14, 0),
      );
      expect(criticalExam.daysRemaining(now), 2);
      expect(criticalExam.urgency(now), ExamUrgency.critical);
      expect(criticalExam.countdownText(now), '2 gün kaldı');

      final soonExam = criticalExam.copyWith(
        examDate: DateTime(2026, 12, 27, 9, 0),
      );
      expect(soonExam.daysRemaining(now), 6);
      expect(soonExam.urgency(now), ExamUrgency.soon);

      final pastExam = criticalExam.copyWith(
        examDate: DateTime(2026, 12, 18, 9, 0),
      );
      expect(pastExam.isPast(now), isTrue);
      expect(pastExam.urgency(now), ExamUrgency.past);
    });
  });

  group('Semester progress', () {
    test('computes total weeks and current week inside range', () {
      final sem = Semester(
        id: 's1',
        name: '2026-2027 Güz',
        academicYear: '2026-2027',
        term: TermType.guz,
        startDate: DateTime(2026, 9, 21),
        endDate: DateTime(2027, 1, 22),
        isActive: true,
      );
      expect(sem.totalWeeks, 18);
      expect(sem.currentWeek(DateTime(2026, 9, 21)), 1);
      expect(sem.currentWeek(DateTime(2026, 9, 28)), 2);
      expect(sem.progress(DateTime(2026, 9, 20)), 0.0);
      expect(sem.progress(DateTime(2027, 2, 1)), 1.0);
    });
  });

  group('Course KTÜ absence calculation', () {
    test('calculates %30 theoretical and %20 lab limits', () {
      expect(
        Course.calculateAbsenceLimit(weeklyHours: 3, isLabOrApplied: false),
        12,
      );
      expect(
        Course.calculateAbsenceLimit(weeklyHours: 3, isLabOrApplied: true),
        8,
      );
    });
  });

  group('KtuCatalogService', () {
    test('extracts Güz and Bahar ranges from HTML', () async {
      final mockClient = MockClient((_) async {
        return http.Response.bytes(
          utf8.encode('''
          <html>
            <head><title>Türk Dili ve Edebiyatı - KTÜ Katalog</title></head>
            <body>
              <p>Güz Yarıyılı: 21.09.2026 - 22.01.2027</p>
              <p>Bahar Yarıyılı: 08.02.2027 - 04.06.2027</p>
            </body>
          </html>
          '''),
          200,
          headers: const <String, String>{
            'content-type': 'text/html; charset=utf-8',
          },
        );
      });

      final service = KtuCatalogService(client: mockClient);
      final result = await service.fetchFromCatalog(
        'https://katalog.ktu.edu.tr/program/9?sekme=genel-bilgi',
      );
      expect(result.success, isTrue);
      expect(result.usedFallback, isFalse);
      expect(result.semesters.length, 2);
      expect(result.semesters.first.term, TermType.guz);
      expect(result.semesters.last.term, TermType.bahar);
    });

    test('falls back to defaults on network error', () async {
      final mockClient = MockClient((_) async {
        throw Exception('HTTP/2 protocol error');
      });

      final service = KtuCatalogService(client: mockClient);
      final result = await service.fetchFromCatalog(
        'https://katalog.ktu.edu.tr/program/9?sekme=genel-bilgi',
      );
      expect(result.success, isFalse);
      expect(result.usedFallback, isTrue);
      expect(result.semesters.length, 2);
    });
  });

  group('KtuBilgisayarSyncService', () {
    test('converts Google Sheets edit URL to CSV export URL', () {
      const editUrl =
          'https://docs.google.com/spreadsheets/d/1ROX1drFoBJ1kb5-WjYnfC3pdxlLFL8N3nH69kHIsIsk/edit?gid=1285520077#gid=1285520077';
      expect(
        KtuBilgisayarSyncService.toGoogleSheetCsvUrl(editUrl),
        'https://docs.google.com/spreadsheets/d/1ROX1drFoBJ1kb5-WjYnfC3pdxlLFL8N3nH69kHIsIsk/export?format=csv&gid=1285520077',
      );
    });

    test('parses 1. Sınıf courses from weekly schedule CSV', () {
      const sampleCsv = '''
Sınıflar: D1, D2
PAZARTESİ
,08:00,09:00,10:00,11:00,,13:00,14:00,15:00
1. Sınıf,,Programming - I - B (D2) (Ö.Ç.),Programming - I - B (D2) (Ö.Ç.),Programming - I - B (D2) (Ö.Ç.),,Computer Fundamentals - (D2) (S.E.),Computer Fundamentals - (D2) (S.E.),Computer Fundamentals - (D2) (S.E.)
2. Sınıf,,,Diferansiyel Denklemler (D1) (İ.Ö.),Diferansiyel Denklemler (D1) (İ.Ö.),,,,
SALI
,08:00,09:00,10:00,11:00,,13:00,14:00,15:00,16:00,17:00,18:00,19:00
1. Sınıf,,,,,,,,,,,,"Kök Türkçe (Uzem) 19:00 - 19:50"
''';
      final courses = KtuBilgisayarSyncService.parseCourseScheduleCsv(
        sampleCsv,
        gradeFilter: 1,
      );
      expect(courses.length, 3);
      final prog = courses.firstWhere((c) => c.name == 'Programming - I');
      expect(prog.slots.length, 1);
      expect(prog.slots.first.startTime, '09:00');
      expect(prog.slots.first.endTime, '12:00');
      expect(prog.slots.first.section, 'B');
      final kok = courses.firstWhere((c) => c.name == 'Kök Türkçe');
      expect(kok.slots.first.startTime, '19:00');
      expect(kok.slots.first.endTime, '19:50');
    });

    test('discovers current semester exam links from KTÜ HTML', () {
      const html = '''
      <h1>2026 - 2027 Güz Dönemi (Güncel Dönem)</h1>
      <a href="https://docs.google.com/spreadsheets/d/VIZE_ID/edit?usp=sharing">Arasınav Programı</a>
      <a href="https://docs.google.com/spreadsheets/d/FINAL_ID/edit?usp=sharing">Final Sınavı Programı</a>
      <a href="/dosyalar/butunleme.pdf">Bütünleme Sınavı Programı</a>
      <h1>2025 - 2026 Bahar Dönemi</h1>
      <a href="https://docs.google.com/spreadsheets/d/OLD_FINAL/edit">Final Sınavı Programı</a>
      ''';
      final sem = Semester(
        id: 's1',
        name: '2026-2027 Güz Yarıyılı',
        academicYear: '2026-2027',
        term: TermType.guz,
        startDate: DateTime(2026, 9, 21),
        endDate: DateTime(2027, 1, 22),
      );
      final discovered = KtuBilgisayarSyncService.discoverExamLinksFromPage(
        html,
        activeSemester: sem,
      );
      expect(discovered.length, 3);
      expect(discovered.first.examType, ExamType.vize);
      expect(discovered.last.isPdf, isTrue);
      expect(
        discovered.last.url,
        'https://www.ktu.edu.tr/dosyalar/butunleme.pdf',
      );
    });

    test('parses exam grid CSV with 2 rows per day and rooms', () {
      const sampleExamCsv = '''
GÜN \\ SAAT,08:00,08:30,09:00,09:30,10:00,10:30,11:00,11:30,12:00,12:30,13:00,13:30
16 Kasım Pazartesi,,,,,,,,ÖĞLE ARASI,,Computer Fundamentals,
,,,,,,,,,,,D1 - D2,
4 Ocak Pazartesi,,,English - I,,,,,,,,
,,,D1 - D8,,,,,,,,
Renkler ve sınıflar:
''';
      final exams = KtuBilgisayarSyncService.parseExamScheduleCsv(
        sampleExamCsv,
        examType: ExamType.finalExam,
        academicStartYear: 2026,
      );
      expect(exams.length, 2);
      final eng = exams.firstWhere((e) => e.courseName == 'English - I');
      expect(eng.examDate, DateTime(2027, 1, 4, 9, 0));
      expect(eng.location, 'D1 - D8');
    });

    test('parses exam entries extracted from PDF text', () {
      const pdfText = '''
      11.01.2027 13:00 Computer Fundamentals - D1 - D8
      07.01.2027 10:00 Matematik - I - D1 - D8
      ''';
      final exams = KtuBilgisayarSyncService.parseExamSchedulePdfText(
        pdfText,
        examType: ExamType.finalExam,
        academicStartYear: 2026,
      );
      expect(exams.length, 2);
      expect(exams.first.examDate, DateTime(2027, 1, 7, 10, 0));
      expect(exams.first.location, 'D1 - D8');
    });
  });
}
