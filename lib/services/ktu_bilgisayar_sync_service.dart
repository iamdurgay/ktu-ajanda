import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../core/config/supabase_config.dart';
import '../models/exam.dart';
import '../models/semester.dart';

class ParsedScheduleSlot {
  const ParsedScheduleSlot({
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.room = '',
    this.section = '',
  });

  final int dayOfWeek; // 1=Pazartesi .. 7=Pazar
  final String startTime; // '09:00'
  final String endTime; // '12:00'
  final String room;
  final String section;
}

class ParsedCourseEntry {
  const ParsedCourseEntry({
    required this.name,
    required this.gradeLevel,
    required this.weeklyHours,
    required this.slots,
    this.instructor = '',
    this.room = '',
  });

  final String name;
  final int gradeLevel;
  final int weeklyHours;
  final List<ParsedScheduleSlot> slots;
  final String instructor;
  final String room;
}

class ParsedExamEntry {
  const ParsedExamEntry({
    required this.courseName,
    required this.examType,
    required this.title,
    required this.examDate,
    this.location = '',
  });

  final String courseName;
  final ExamType examType;
  final String title;
  final DateTime examDate;
  final String location;
}

class DiscoveredExamSource {
  const DiscoveredExamSource({
    required this.examType,
    required this.url,
    required this.label,
    required this.isPdf,
  });

  final ExamType examType;
  final String url;
  final String label;
  final bool isPdf;
}

class KtuSyncPreview {
  const KtuSyncPreview({
    required this.courses,
    required this.exams,
    required this.warnings,
    required this.sourceSummary,
  });

  final List<ParsedCourseEntry> courses;
  final List<ParsedExamEntry> exams;
  final List<String> warnings;
  final String sourceSummary;
}

class KtuBilgisayarSyncService {
  const KtuBilgisayarSyncService({http.Client? client}) : _client = client;

  final http.Client? _client;

  static const Map<String, int> _turkishDays = <String, int>{
    'pazartesi': DateTime.monday,
    'sali': DateTime.tuesday,
    'salı': DateTime.tuesday,
    'carsamba': DateTime.wednesday,
    'çarşamba': DateTime.wednesday,
    'persembe': DateTime.thursday,
    'perşembe': DateTime.thursday,
    'cuma': DateTime.friday,
    'cumartesi': DateTime.saturday,
    'pazar': DateTime.sunday,
  };

  static const Map<String, int> _turkishMonths = <String, int>{
    'ocak': 1,
    'subat': 2,
    'şubat': 2,
    'mart': 3,
    'nisan': 4,
    'mayis': 5,
    'mayıs': 5,
    'haziran': 6,
    'temmuz': 7,
    'agustos': 8,
    'ağustos': 8,
    'eylul': 9,
    'eylül': 9,
    'ekim': 10,
    'kasim': 11,
    'kasım': 11,
    'aralik': 12,
    'aralık': 12,
  };

  static const Map<String, String> _knownAliases = <String, String>{
    'bilgisayar muh giris': 'bilgisayar muhendisligine giris',
    'bilgisayar muhendisligi giris': 'bilgisayar muhendisligine giris',
    'bilgisayar guv tem': 'bilgisayar guvenliginin temelleri',
    'oop': 'object oriented programming',
    'donanim tan dil': 'donanim tanimlama dilleri',
    'cok dis muh uyg': 'cok disiplinli muhendislik uygulamalari',
    'ataturk ilkeleri ve inkilap tarihi i': 'ataturk ilkeleri ve inkilap tarihi i',
    'temel fizik': 'fizik i',
  };

  static const Set<String> _grade1CommonCourses = <String>{
    'turk dili i',
    'turk dili ii',
    'ataturk ilkeleri ve inkilap tarihi i',
    'ataturk ilkeleri ve inkilap tarihi ii',
    'kok turkce',
  };

  static bool isGrade1CommonCourse(String name) =>
      _grade1CommonCourses.contains(normalizeCourseName(name));

  /// Google Sheets düzenleme URL'sini doğrudan CSV indirme URL'sine çevirir.
  static String toGoogleSheetCsvUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.contains('/export?') && trimmed.contains('format=csv')) {
      return trimmed;
    }
    final idMatch = RegExp(
      r'docs\.google\.com/spreadsheets/d/([a-zA-Z0-9_-]+)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (idMatch == null) return trimmed;

    final sheetId = idMatch.group(1)!;
    final gidMatch = RegExp(r'(?:[?#&])gid=(\d+)').firstMatch(trimmed);
    if (gidMatch != null) {
      return 'https://docs.google.com/spreadsheets/d/$sheetId/export?format=csv&gid=${gidMatch.group(1)}';
    }
    return 'https://docs.google.com/spreadsheets/d/$sheetId/export?format=csv';
  }

  /// Türkçe karakter, noktalama ve kısaltmalara duyarlı ders adı normalleştirme.
  static String normalizeCourseName(String raw) {
    var s = raw
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .replaceAll('ı', 'i')
        .replaceAll('Ğ', 'g')
        .replaceAll('ğ', 'g')
        .replaceAll('Ü', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('Ş', 's')
        .replaceAll('ş', 's')
        .replaceAll('Ö', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('Ç', 'c')
        .replaceAll('ç', 'c')
        .toLowerCase();

    // Ders kodu parantezlerini temizle: (BIL4015)
    s = s.replaceAll(RegExp(r'\([a-z0-9\s._-]+\)'), ' ');
    s = s.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();

    return _knownAliases[s] ?? s;
  }

  /// KTÜ Bilgisayar Mühendisliği haftalık ders programı CSV tablosunu ayrıştırır.
  static List<ParsedCourseEntry> parseCourseScheduleCsv(
    String csvText, {
    int? gradeFilter,
  }) {
    final normalizedCsv = csvText
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final rows = const CsvToListConverter(
      eol: '\n',
      shouldParseNumbers: false,
    ).convert(normalizedCsv);

    final coursesByKey = <String, _MutableCourse>{};

    int? currentDay;
    List<String> currentTimeHeaders = const [];

    for (final rawRow in rows) {
      final row = rawRow.map((e) => (e ?? '').toString()).toList();
      if (row.isEmpty) continue;

      final firstCell = row.first.trim();
      final normFirst = _foldTurkish(firstCell);

      // Gün başlığı satırı (PAZARTESİ, SALI, ...)
      final matchedDay = _turkishDays[normFirst];
      if (matchedDay != null) {
        currentDay = matchedDay;
        currentTimeHeaders = const [];
        continue;
      }

      if (currentDay == null) continue;

      // Saat başlık satırı (08:00, 09:00, ...)
      final timeMatches =
          row.where((c) => RegExp(r'^\d{1,2}:\d{2}$').hasMatch(c.trim())).length;
      if (timeMatches >= 4) {
        currentTimeHeaders = row.map((c) => _padTime(c.trim())).toList();
        continue;
      }

      // Sınıf satırı (1. Sınıf .. 4. Sınıf)
      final gradeMatch =
          RegExp(r'^([1-4])\s*\.?\s*s[iı]n[iı]f', caseSensitive: false)
              .firstMatch(firstCell);
      if (gradeMatch == null || currentTimeHeaders.isEmpty) continue;

      final grade = int.parse(gradeMatch.group(1)!);
      if (gradeFilter != null && grade != gradeFilter) continue;

      // Her hücredeki ders satırlarını saatlik sütun bazında topla
      final seenTokens = <String, _RawScheduleSpan>{};
      final maxCols = row.length < currentTimeHeaders.length
          ? row.length
          : currentTimeHeaders.length;

      for (var col = 1; col < maxCols; col++) {
        final hourStart = currentTimeHeaders[col];
        if (!RegExp(r'^\d{2}:\d{2}$').hasMatch(hourStart)) continue;
        final cellText = row[col].trim();
        if (cellText.isEmpty) continue;

        final fragments = _splitScheduleCellFragments(cellText);
        for (final fragment in fragments) {
          final parsed = _parseCourseCellFragment(fragment, hourStart);
          if (parsed == null) continue;

          final courseKey = '$grade|${normalizeCourseName(parsed.name)}';
          final spanKey =
              '$courseKey|${parsed.section}|${parsed.room}|${parsed.explicitRange}';

          final existingSpan = seenTokens[spanKey];
          if (existingSpan != null &&
              !parsed.explicitRange &&
              _isNextHour(existingSpan.endTime, hourStart)) {
            existingSpan.endTime = _addOneHour(hourStart);
            existingSpan.hours += 1;
          } else if (existingSpan != null && parsed.explicitRange) {
            // Aynı açık saat aralığı birden fazla sütuna yayılmışsa tekrar ekleme
            continue;
          } else {
            final newSpan = _RawScheduleSpan(
              courseName: parsed.name,
              gradeLevel: grade,
              instructor: parsed.instructor,
              room: parsed.room,
              section: parsed.section,
              dayOfWeek: currentDay,
              startTime: parsed.startTime,
              endTime: parsed.endTime,
              hours: parsed.hours,
            );
            seenTokens[spanKey] = newSpan;
            final mc = coursesByKey.putIfAbsent(
              courseKey,
              () => _MutableCourse(
                name: parsed.name,
                gradeLevel: grade,
              ),
            );
            if (mc.instructor.isEmpty && parsed.instructor.isNotEmpty) {
              mc.instructor = parsed.instructor;
            }
            if (mc.room.isEmpty && parsed.room.isNotEmpty) {
              mc.room = parsed.room;
            }
            mc.spans.add(newSpan);
          }
        }
      }
    }

    final result = <ParsedCourseEntry>[];
    for (final mc in coursesByKey.values) {
      mc.spans.sort((a, b) {
        final d = a.dayOfWeek.compareTo(b.dayOfWeek);
        if (d != 0) return d;
        return a.startTime.compareTo(b.startTime);
      });

      final slots = mc.spans
          .map(
            (s) => ParsedScheduleSlot(
              dayOfWeek: s.dayOfWeek,
              startTime: s.startTime,
              endTime: s.endTime,
              room: s.room,
              section: s.section,
            ),
          )
          .toList();

      // Şubeli derslerde toplam haftalık saat için şube başına maksimum saati al.
      final totalHours = _computeWeeklyHours(mc.spans);
      result.add(
        ParsedCourseEntry(
          name: mc.name,
          gradeLevel: mc.gradeLevel,
          weeklyHours: totalHours.clamp(1, 20),
          slots: slots,
          instructor: mc.instructor,
          room: mc.room,
        ),
      );
    }

    result.sort((a, b) {
      final g = a.gradeLevel.compareTo(b.gradeLevel);
      if (g != 0) return g;
      return a.name.compareTo(b.name);
    });
    return result;
  }

  static int _computeWeeklyHours(List<_RawScheduleSpan> spans) {
    final bySection = <String, int>{};
    var unsectioned = 0;
    for (final s in spans) {
      if (s.section.isEmpty) {
        unsectioned += s.hours;
      } else {
        bySection[s.section] = (bySection[s.section] ?? 0) + s.hours;
      }
    }
    if (bySection.isEmpty) return unsectioned > 0 ? unsectioned : 2;
    var maxSection = 0;
    for (final val in bySection.values) {
      if (val > maxSection) maxSection = val;
    }
    return unsectioned + maxSection;
  }

  static List<String> _splitScheduleCellFragments(String rawCell) {
    final results = <String>[];
    final lines = rawCell.split('\n');
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      // Tek satırda 3+ boşlukla ayrılmış paralel dersleri böl (saat aralığı hariç)
      if (RegExp(r'\s{4,}').hasMatch(line) &&
          !RegExp(r'\d{1,2}:\d{2}\s*[-–]\s*\d{1,2}:\d{2}').hasMatch(line)) {
        for (final part in line.split(RegExp(r'\s{4,}'))) {
          if (part.trim().isNotEmpty) results.add(part.trim());
        }
      } else {
        results.add(line);
      }
    }
    return results;
  }

  static _ParsedCellFragment? _parseCourseCellFragment(
    String fragment,
    String colStartTime,
  ) {
    var text = fragment.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length < 3) return null;

    var startTime = colStartTime;
    var endTime = _addOneHour(colStartTime);
    var hours = 1;
    var explicitRange = false;

    final timeRangeMatch =
        RegExp(r'(\d{1,2}:\d{2})\s*[-–—]\s*(\d{1,2}:\d{2})').firstMatch(text);
    if (timeRangeMatch != null) {
      startTime = _padTime(timeRangeMatch.group(1)!);
      endTime = _padTime(timeRangeMatch.group(2)!);
      explicitRange = true;
      hours = _diffHoursRounded(startTime, endTime);
      text = text.replaceRange(timeRangeMatch.start, timeRangeMatch.end, ' ').trim();
    }

    // Parantez içindeki oda ve öğretim üyesi bilgilerini ayıkla
    final parens = RegExp(r'\(([^)]+)\)')
        .allMatches(text)
        .map((m) => m.group(1)!.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final namePartRaw = text.replaceAll(RegExp(r'\([^)]*\)'), ' ');

    String room = '';
    String instructor = '';
    for (final p in parens) {
      if (_looksLikeRoom(p) && room.isEmpty) {
        room = p;
      } else if (instructor.isEmpty) {
        instructor = p;
      } else if (room.isEmpty) {
        room = p;
      }
    }

    // Şube (- A / - B) ve sonda kalan tireleri temizle
    var cleanName = namePartRaw.replaceAll(RegExp(r'\s+'), ' ').trim();
    String section = '';
    final sectionMatch = RegExp(r'[-–—]\s*([ABab])\s*$').firstMatch(cleanName);
    if (sectionMatch != null) {
      section = sectionMatch.group(1)!.toUpperCase();
      cleanName = cleanName.substring(0, sectionMatch.start).trim();
    }
    cleanName = cleanName
        .replaceAll(RegExp(r'\s*[-–—]\s*$'), '')
        .replaceAll(RegExp(r'\s*[-–—]\s*[-–—]\s*'), ' - ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleanName.isEmpty) return null;

    return _ParsedCellFragment(
      name: cleanName,
      instructor: instructor,
      room: room,
      section: section,
      startTime: startTime,
      endTime: endTime,
      hours: hours,
      explicitRange: explicitRange,
    );
  }

  /// KTÜ Bilgisayar sayfasındaki HTML içerikten aktif döneme ait sınav linklerini bulur.
  static List<DiscoveredExamSource> discoverExamLinksFromPage(
    String html, {
    required Semester activeSemester,
  }) {
    final sources = <DiscoveredExamSource>[];
    final headingPattern = RegExp(r'<h1[^>]*>(.*?)</h1>',
        caseSensitive: false, dotAll: true);
    final matches = headingPattern.allMatches(html).toList();

    String targetSectionHtml = html;
    if (matches.isNotEmpty) {
      final yearParts = activeSemester.academicYear.split('-');
      final termLabel = activeSemester.term.label.toLowerCase();
      int chosenIdx = -1;

      for (var i = 0; i < matches.length; i++) {
        final headingText = _foldTurkish(_stripTags(matches[i].group(1) ?? ''));
        final matchesYear = yearParts.every((p) => headingText.contains(p.trim()));
        final matchesTerm = headingText.contains(_foldTurkish(termLabel));
        if (matchesYear && matchesTerm) {
          chosenIdx = i;
          break;
        }
      }
      if (chosenIdx < 0) {
        chosenIdx = matches.indexWhere((m) {
          final h = _foldTurkish(_stripTags(m.group(1) ?? ''));
          return h.contains('guncel') || h.contains('donem');
        });
      }
      if (chosenIdx >= 0) {
        final start = matches[chosenIdx].end;
        final end = chosenIdx + 1 < matches.length
            ? matches[chosenIdx + 1].start
            : html.length;
        targetSectionHtml = html.substring(start, end);
      }
    }

    final anchorPattern = RegExp(
      r'''<a[^>]+href=["']([^"']+)["'][^>]*>(.*?)</a>''',
      caseSensitive: false,
      dotAll: true,
    );

    final seenTypes = <ExamType>{};
    for (final m in anchorPattern.allMatches(targetSectionHtml)) {
      final rawHref = (m.group(1) ?? '').trim();
      final label = _stripTags(m.group(2) ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (rawHref.isEmpty || label.isEmpty) continue;

      final normLabel = _foldTurkish(label);
      ExamType? examType;
      if (normLabel.contains('arasinav') || normLabel.contains('ara sinav') || normLabel.contains('vize')) {
        examType = ExamType.vize;
      } else if (normLabel.contains('final')) {
        examType = ExamType.finalExam;
      } else if (normLabel.contains('butunleme')) {
        examType = ExamType.butunleme;
      }
      if (examType == null || seenTypes.contains(examType)) continue;

      final resolvedUrl = rawHref.startsWith('http')
          ? rawHref
          : Uri.parse('https://www.ktu.edu.tr').resolve(rawHref).toString();
      final isPdf = resolvedUrl.toLowerCase().contains('.pdf');
      final isSheet = resolvedUrl.toLowerCase().contains('docs.google.com/spreadsheets');
      if (!isPdf && !isSheet) continue;

      seenTypes.add(examType);
      sources.add(
        DiscoveredExamSource(
          examType: examType,
          url: resolvedUrl,
          label: label,
          isPdf: isPdf,
        ),
      );
    }

    return sources;
  }

  /// KTÜ sınav programı Google Sheets CSV çıktısını ayrıştırır (2 satır / gün yapısı).
  static List<ParsedExamEntry> parseExamScheduleCsv(
    String csvText, {
    required ExamType examType,
    required int academicStartYear,
  }) {
    final normalizedCsv = csvText
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final rows = const CsvToListConverter(
      eol: '\n',
      shouldParseNumbers: false,
    ).convert(normalizedCsv);

    final results = <ParsedExamEntry>[];
    var headerIdx = -1;
    var timeHeaders = <String>[];

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i].map((e) => (e ?? '').toString().trim()).toList();
      final timeCount =
          row.where((c) => RegExp(r'^\d{1,2}:\d{2}$').hasMatch(c)).length;
      if (timeCount >= 6) {
        headerIdx = i;
        timeHeaders = row.map(_padTime).toList();
        break;
      }
    }

    if (headerIdx < 0) return results;

    for (var r = headerIdx + 1; r < rows.length; r += 2) {
      final rowTop = rows[r].map((e) => (e ?? '').toString()).toList();
      if (rowTop.isEmpty) continue;
      final dateCell = rowTop.first.trim();
      final date = _parseTurkishDayDate(dateCell, academicStartYear);
      if (date == null) {
        // Bitiş açıklama satırına ulaştık.
        if (_foldTurkish(dateCell).contains('renkler')) break;
        r -= 1; // Tek satırlık boşluk olabilir; 1 satır kaydır.
        continue;
      }

      final rowBottom = (r + 1 < rows.length)
          ? rows[r + 1].map((e) => (e ?? '').toString()).toList()
          : const <String>[];

      final maxCols = timeHeaders.length;
      for (var c = 1; c < maxCols; c++) {
        final startTime = timeHeaders[c];
        if (!RegExp(r'^\d{2}:\d{2}$').hasMatch(startTime)) continue;

        final topText = c < rowTop.length ? rowTop[c].trim() : '';
        final bottomText = c < rowBottom.length ? rowBottom[c].trim() : '';

        if (topText.isEmpty && bottomText.isEmpty) continue;
        final foldTop = _foldTurkish(topText);
        if (foldTop.contains('ogle arasi') || foldTop.contains('sinav yoktur')) {
          continue;
        }

        final bottomLooksRoomOnly =
            bottomText.isNotEmpty && _isRoomOnlyLine(bottomText);

        if (topText.isNotEmpty) {
          final topLines = topText
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();

          if (bottomLooksRoomOnly) {
            final room = bottomText.replaceAll('\n', ' / ').trim();
            for (final line in topLines) {
              _addExamFromLine(
                out: results,
                line: line,
                defaultRoom: room,
                date: date,
                startTime: startTime,
                examType: examType,
              );
            }
          } else {
            for (final line in topLines) {
              _addExamFromLine(
                out: results,
                line: line,
                defaultRoom: '',
                date: date,
                startTime: startTime,
                examType: examType,
              );
            }
            if (bottomText.isNotEmpty) {
              for (final line in bottomText
                  .split('\n')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)) {
                _addExamFromLine(
                  out: results,
                  line: line,
                  defaultRoom: '',
                  date: date,
                  startTime: startTime,
                  examType: examType,
                );
              }
            }
          }
        } else if (bottomText.isNotEmpty && !bottomLooksRoomOnly) {
          for (final line in bottomText
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)) {
            _addExamFromLine(
              out: results,
              line: line,
              defaultRoom: '',
              date: date,
              startTime: startTime,
              examType: examType,
            );
          }
        }
      }
    }

    return _deduplicateExams(results);
  }

  /// PDF dosyasından (byte dizisi) metin çıkarıp sınav tarihlerini ayrıştırır.
  static List<ParsedExamEntry> parseExamSchedulePdfBytes(
    Uint8List pdfBytes, {
    required ExamType examType,
    required int academicStartYear,
  }) {
    final document = PdfDocument(inputBytes: pdfBytes);
    try {
      final text = PdfTextExtractor(document).extractText();
      return parseExamSchedulePdfText(
        text,
        examType: examType,
        academicStartYear: academicStartYear,
      );
    } finally {
      document.dispose();
    }
  }

  /// PDF'ten çıkarılmış düz metinden tarih/saat/ders/salon satırlarını ayrıştırır.
  static List<ParsedExamEntry> parseExamSchedulePdfText(
    String text, {
    required ExamType examType,
    required int academicStartYear,
  }) {
    final results = <ParsedExamEntry>[];
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');

    DateTime? currentDate;
    for (final rawLine in lines) {
      final line = rawLine.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (line.isEmpty) continue;

      final numericDate = RegExp(r'(\d{1,2})[./](\d{1,2})[./](\d{4})').firstMatch(line);
      final wordDate = _parseTurkishDayDate(line, academicStartYear);

      String working = line;
      if (numericDate != null) {
        final d = int.tryParse(numericDate.group(1) ?? '');
        final m = int.tryParse(numericDate.group(2) ?? '');
        final y = int.tryParse(numericDate.group(3) ?? '');
        if (d != null && m != null && y != null && m >= 1 && m <= 12) {
          currentDate = DateTime(y, m, d);
          working = working.replaceRange(numericDate.start, numericDate.end, ' ');
        }
      } else if (wordDate != null) {
        currentDate = wordDate;
        working = working.replaceFirst(
          RegExp(
            r'\b\d{1,2}\s+[A-Za-zÇĞİÖŞÜçğıöşü]+(?:\s+[A-Za-zÇĞİÖŞÜçğıöşü]+)?\b',
          ),
          ' ',
        );
      }

      if (currentDate == null) continue;
      final timeMatch = RegExp(r'(\d{1,2}:\d{2})(?:\s*[-–]\s*\d{1,2}:\d{2})?')
          .firstMatch(working);
      if (timeMatch == null) continue;

      final startTime = _padTime(timeMatch.group(1)!);
      working = working.replaceRange(timeMatch.start, timeMatch.end, ' ').trim();

      // Gün adı kalıntılarını temizle
      working = working
          .replaceAll(
            RegExp(
              r'\b(Pazartesi|Salı|Sali|Çarşamba|Carsamba|Perşembe|Persembe|Cuma|Cumartesi|Pazar)\b',
              caseSensitive: false,
            ),
            ' ',
          )
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (working.length < 3) continue;
      _addExamFromLine(
        out: results,
        line: working,
        defaultRoom: '',
        date: currentDate,
        startTime: startTime,
        examType: examType,
      );
    }

    return _deduplicateExams(results);
  }

  /// Canlı KTÜ Google Sheets ders programı ve sınav takvimi sayfasını birlikte çeker.
  Future<KtuSyncPreview> fetchAll({
    required Semester activeSemester,
    int? gradeFilter,
    String? scheduleSheetUrl,
    String? examPageUrl,
  }) async {
    final warnings = <String>[];
    final sheetUrl = (scheduleSheetUrl ?? '').trim().isEmpty
        ? SupabaseConfig.defaultKtuScheduleSheetUrl
        : scheduleSheetUrl!.trim();
    final pageUrl = (examPageUrl ?? '').trim().isEmpty
        ? SupabaseConfig.defaultKtuExamPageUrl
        : examPageUrl!.trim();

    final academicStartYear = activeSemester.startDate.year;
    final client = _client ?? http.Client();
    final shouldClose = _client == null;

    var courses = <ParsedCourseEntry>[];
    var exams = <ParsedExamEntry>[];
    var webCorsWarned = false;

    void addCorsWarning() {
      if (!webCorsWarned) {
        webCorsWarned = true;
        warnings.add(
          'Tarayıcı güvenlik kısıtlaması (CORS) nedeniyle canlı çekim Web sürümünde kısıtlı olabilir. Ders/sınav çekimini Android veya Windows uygulamasından yapabilir, Web üzerinde PDF/CSV aktarabilirsiniz.',
        );
      }
    }

    try {
      // 1. Ders programı Google Sheets CSV
      try {
        final csvUrl = toGoogleSheetCsvUrl(sheetUrl);
        final res = await client
            .get(Uri.parse(csvUrl))
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          final csvText = utf8.decode(res.bodyBytes, allowMalformed: true);
          courses = parseCourseScheduleCsv(csvText, gradeFilter: gradeFilter);
        } else {
          warnings.add(
            'Ders programı tablosu HTTP ${res.statusCode} yanıtı verdi.',
          );
        }
      } catch (_) {
        if (kIsWeb) {
          addCorsWarning();
        } else {
          warnings.add(
            'Ders programı indirilemedi. İnternet bağlantınızı kontrol edin.',
          );
        }
      }

      // 2. Sınav takvimi sayfasındaki Vize / Final / Bütünleme bağlantıları
      try {
        final pageRes = await client
            .get(Uri.parse(pageUrl))
            .timeout(const Duration(seconds: 15));
        if (pageRes.statusCode == 200) {
          final html = utf8.decode(pageRes.bodyBytes, allowMalformed: true);
          final sources = discoverExamLinksFromPage(
            html,
            activeSemester: activeSemester,
          );
          if (sources.isEmpty) {
            warnings.add(
              'Sınav sayfasında ${activeSemester.name} için uygun Vize/Final/Bütünleme bağlantısı bulunamadı.',
            );
          }

          for (final src in sources) {
            try {
              if (src.isPdf) {
                final pdfRes = await client
                    .get(Uri.parse(src.url))
                    .timeout(const Duration(seconds: 25));
                if (pdfRes.statusCode == 200) {
                  final parsed = parseExamSchedulePdfBytes(
                    pdfRes.bodyBytes,
                    examType: src.examType,
                    academicStartYear: academicStartYear,
                  );
                  exams.addAll(parsed);
                } else {
                  warnings.add('${src.label} PDF indirilemedi (HTTP ${pdfRes.statusCode}).');
                }
              } else {
                final csvUrl = toGoogleSheetCsvUrl(src.url);
                final csvRes = await client
                    .get(Uri.parse(csvUrl))
                    .timeout(const Duration(seconds: 20));
                if (csvRes.statusCode == 200) {
                  final csvText =
                      utf8.decode(csvRes.bodyBytes, allowMalformed: true);
                  final parsed = parseExamScheduleCsv(
                    csvText,
                    examType: src.examType,
                    academicStartYear: academicStartYear,
                  );
                  exams.addAll(parsed);
                } else {
                  warnings.add('${src.label} tablosu indirilemedi (HTTP ${csvRes.statusCode}).');
                }
              }
            } catch (_) {
              if (kIsWeb) {
                addCorsWarning();
              } else {
                warnings.add('${src.label} ayrıştırılamadı.');
              }
            }
          }
        } else {
          warnings.add('Sınav takvimi sayfası HTTP ${pageRes.statusCode} yanıtı verdi.');
        }
      } catch (_) {
        if (kIsWeb) {
          addCorsWarning();
        } else {
          warnings.add('Sınav takvimi kaynağına şu anda erişilemedi.');
        }
      }
    } finally {
      if (shouldClose) client.close();
    }

    // Sınıf filtresi seçiliyse sınavları o sınıfa ait derslerle sınırla.
    if (gradeFilter != null && courses.isNotEmpty) {
      final allowed = courses
          .map((c) => normalizeCourseName(c.name))
          .toSet();
      if (gradeFilter == 1) {
        allowed.addAll(_grade1CommonCourses);
      }
      exams = exams
          .where((e) => allowed.contains(normalizeCourseName(e.courseName)))
          .toList();
    }

    final summary =
        '${courses.length} ders, ${exams.length} sınav bulundu${gradeFilter != null ? ' ($gradeFilter. Sınıf)' : ''}.';
    return KtuSyncPreview(
      courses: courses,
      exams: exams,
      warnings: warnings,
      sourceSummary: summary,
    );
  }

  static void _addExamFromLine({
    required List<ParsedExamEntry> out,
    required String line,
    required String defaultRoom,
    required DateTime date,
    required String startTime,
    required ExamType examType,
  }) {
    var cleaned = line.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length < 3) return;
    if (_foldTurkish(cleaned).contains('ogle arasi') ||
        _foldTurkish(cleaned).contains('sinav yoktur')) {
      return;
    }

    var room = defaultRoom;
    // Satır sonundaki "- D1 - D8" veya "- PC Lab." salon bilgisini ayır
    if (room.isEmpty) {
      final roomMatch = RegExp(
        r'\s*[-–—]\s*((?:[ABab]\s*[ŞşSs]ubesi\s*[-–—]\s*)?(?:D\d+|Z\d+|PC\.?\s*Lab\.?|Uzem)(?:\s*[-–—/]\s*(?:D\d+|Z\d+|PC\.?\s*Lab\.?|Uzem))*)\s*$',
        caseSensitive: false,
      ).firstMatch(cleaned);
      if (roomMatch != null) {
        room = roomMatch.group(1)!.trim();
        cleaned = cleaned.substring(0, roomMatch.start).trim();
      }
    }

    if (cleaned.length < 3 || _isRoomOnlyLine(cleaned)) return;

    final timeParts = startTime.split(':');
    final hour = int.tryParse(timeParts[0]) ?? 9;
    final minute = timeParts.length > 1 ? (int.tryParse(timeParts[1]) ?? 0) : 0;
    final examDate = DateTime(date.year, date.month, date.day, hour, minute);

    final title = switch (examType) {
      ExamType.vize => 'Ara Sınav (Vize)',
      ExamType.finalExam => 'Yarıyıl Sonu (Final)',
      ExamType.butunleme => 'Bütünleme Sınavı',
      ExamType.quiz => 'Kısa Sınav (Quiz)',
      ExamType.odev => 'Ödev Teslimi',
    };

    out.add(
      ParsedExamEntry(
        courseName: cleaned,
        examType: examType,
        title: title,
        examDate: examDate,
        location: room,
      ),
    );
  }

  static List<ParsedExamEntry> _deduplicateExams(List<ParsedExamEntry> list) {
    final seen = <String, ParsedExamEntry>{};
    for (final e in list) {
      final key = '${normalizeCourseName(e.courseName)}|${e.examType.dbValue}';
      final prev = seen[key];
      if (prev == null || (prev.location.isEmpty && e.location.isNotEmpty)) {
        seen[key] = e;
      }
    }
    return seen.values.toList()..sort((a, b) => a.examDate.compareTo(b.examDate));
  }

  static DateTime? _parseTurkishDayDate(String text, int academicStartYear) {
    final match = RegExp(
      r'\b(\d{1,2})\s+([A-Za-zÇĞİÖŞÜçğıöşü]+)\b',
    ).firstMatch(text.trim());
    if (match == null) return null;
    final day = int.tryParse(match.group(1) ?? '');
    final monthToken = _foldTurkish(match.group(2) ?? '');
    final month = _turkishMonths[monthToken];
    if (day == null || month == null || day < 1 || day > 31) return null;
    final year = month >= 8 ? academicStartYear : academicStartYear + 1;
    return DateTime(year, month, day);
  }

  static bool _looksLikeRoom(String value) {
    final fold = _foldTurkish(value);
    return fold.startsWith('d1') ||
        fold.startsWith('d2') ||
        fold.startsWith('d8') ||
        fold.startsWith('d9') ||
        fold.startsWith('z1') ||
        fold.startsWith('z2') ||
        fold.contains('lab') ||
        fold.contains('uzem') ||
        fold.contains('amfi') ||
        fold.contains('derslik');
  }

  static bool _isRoomOnlyLine(String value) {
    final fold = _foldTurkish(value).replaceAll(RegExp(r'\s+'), ' ').trim();
    return RegExp(
      r'^(?:[ab]\s*subesi\s*[-–—]?\s*)?(?:d\d+|z\d+|pc\.?\s*lab\.?|lab|uzem)(?:\s*[-–—/\n]\s*(?:[ab]\s*subesi\s*[-–—]?\s*)?(?:d\d+|z\d+|pc\.?\s*lab\.?|lab|uzem))*$',
    ).hasMatch(fold);
  }

  static String _foldTurkish(String input) {
    return input
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .replaceAll('ı', 'i')
        .replaceAll('Ğ', 'g')
        .replaceAll('ğ', 'g')
        .replaceAll('Ü', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('Ş', 's')
        .replaceAll('ş', 's')
        .replaceAll('Ö', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('Ç', 'c')
        .replaceAll('ç', 'c')
        .toLowerCase()
        .trim();
  }

  static String _padTime(String raw) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
    if (match == null) return raw.trim();
    final h = match.group(1)!.padLeft(2, '0');
    final m = match.group(2)!;
    return '$h:$m';
  }

  static String _addOneHour(String hhmm) {
    final parts = hhmm.split(':');
    final h = (int.tryParse(parts[0]) ?? 9) + 1;
    final m = parts.length > 1 ? parts[1] : '00';
    return '${h.toString().padLeft(2, '0')}:$m';
  }

  static bool _isNextHour(String prevEnd, String nextStart) => prevEnd == nextStart;

  static int _diffHoursRounded(String start, String end) {
    final s = start.split(':');
    final e = end.split(':');
    final sMin = (int.tryParse(s[0]) ?? 0) * 60 + (int.tryParse(s[1]) ?? 0);
    final eMin = (int.tryParse(e[0]) ?? 0) * 60 + (int.tryParse(e[1]) ?? 0);
    final diff = eMin - sMin;
    if (diff <= 0) return 1;
    return ((diff + 29) ~/ 60).clamp(1, 8);
  }

  static String _stripTags(String input) {
    return input
        .replaceAll(RegExp(r'<script[^>]*>.*?</script>', dotAll: true), ' ')
        .replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&');
  }
}

class _ParsedCellFragment {
  const _ParsedCellFragment({
    required this.name,
    required this.instructor,
    required this.room,
    required this.section,
    required this.startTime,
    required this.endTime,
    required this.hours,
    required this.explicitRange,
  });

  final String name;
  final String instructor;
  final String room;
  final String section;
  final String startTime;
  final String endTime;
  final int hours;
  final bool explicitRange;
}

class _RawScheduleSpan {
  _RawScheduleSpan({
    required this.courseName,
    required this.gradeLevel,
    required this.instructor,
    required this.room,
    required this.section,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.hours,
  });

  final String courseName;
  final int gradeLevel;
  final String instructor;
  final String room;
  final String section;
  final int dayOfWeek;
  final String startTime;
  String endTime;
  int hours;
}

class _MutableCourse {
  _MutableCourse({required this.name, required this.gradeLevel});

  final String name;
  final int gradeLevel;
  String instructor = '';
  String room = '';
  final List<_RawScheduleSpan> spans = <_RawScheduleSpan>[];
}
