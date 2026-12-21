import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ktu_ajanda/models/course.dart';
import 'package:ktu_ajanda/models/exam.dart';
import 'package:ktu_ajanda/models/semester.dart';
import 'package:ktu_ajanda/services/ktu_catalog_service.dart';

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
}
