import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../core/config/supabase_config.dart';
import '../models/semester.dart';

class KtuCatalogResult {
  const KtuCatalogResult({
    required this.success,
    required this.programTitle,
    required this.sourceUrl,
    required this.semesters,
    required this.message,
    this.usedFallback = false,
  });

  final bool success;
  final String programTitle;
  final String sourceUrl;
  final List<Semester> semesters;
  final String message;
  final bool usedFallback;
}

class KtuCatalogService {
  const KtuCatalogService({http.Client? client}) : _client = client;

  final http.Client? _client;
  static const _uuid = Uuid();

  /// KTÜ 2026-2027 Önlisans/Lisans Akademik Takvim varsayılan dönemleri.
  static List<Semester> defaultKtuSemesters({
    String? sourceUrl,
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    // Eylül - Ocak arası Güz, Şubat - Haziran arası Bahar aktif seçilir.
    final isGuzActive = now.month >= 8 || now.month == 1;
    final url = sourceUrl ?? SupabaseConfig.defaultKtuCatalogUrl;

    return <Semester>[
      Semester(
        id: 'ktu-2026-2027-guz',
        name: '2026-2027 Güz Yarıyılı',
        academicYear: '2026-2027',
        term: TermType.guz,
        startDate: DateTime(2026, 9, 21),
        endDate: DateTime(2027, 1, 22),
        isActive: isGuzActive,
        sourceUrl: url,
      ),
      Semester(
        id: 'ktu-2026-2027-bahar',
        name: '2026-2027 Bahar Yarıyılı',
        academicYear: '2026-2027',
        term: TermType.bahar,
        startDate: DateTime(2027, 2, 8),
        endDate: DateTime(2027, 6, 4),
        isActive: !isGuzActive,
        sourceUrl: url,
      ),
    ];
  }

  /// Verilen KTÜ katalog URL'sini (varsayılan: program/9?sekme=genel-bilgi)
  /// okuyarak program adını ve varsa Güz/Bahar tarihlerini ayıklar.
  /// Sunucuya erişilemezse veya tarih bilgisi HTML içinde yer almıyorsa
  /// KTÜ 2026-2027 akademik takvim varsayılanlarını güvenli biçimde döndürür.
  Future<KtuCatalogResult> fetchFromCatalog(String rawUrl) async {
    final url = rawUrl.trim().isEmpty
        ? SupabaseConfig.defaultKtuCatalogUrl
        : rawUrl.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      return KtuCatalogResult(
        success: false,
        programTitle: SupabaseConfig.defaultDepartment,
        sourceUrl: url,
        semesters: defaultKtuSemesters(sourceUrl: url),
        message:
            'Geçersiz katalog bağlantısı. Varsayılan KTÜ 2026-2027 tarihleri kullanıldı.',
        usedFallback: true,
      );
    }

    final defaults = defaultKtuSemesters(sourceUrl: url);
    try {
      final client = _client ?? http.Client();
      final response = await client.get(
        uri,
        headers: const <String, String>{
          'Accept': 'text/html,application/json;q=0.9,*/*;q=0.8',
          'Accept-Language': 'tr-TR,tr;q=0.9,en;q=0.8',
        },
      ).timeout(const Duration(seconds: 10));
      if (_client == null) {
        client.close();
      }

      if (response.statusCode != 200) {
        return KtuCatalogResult(
          success: false,
          programTitle: SupabaseConfig.defaultDepartment,
          sourceUrl: url,
          semesters: defaults,
          message:
              'KTÜ katalog sunucusu HTTP ${response.statusCode} yanıtı verdi. KTÜ 2026-2027 varsayılan tarihleri yüklendi; Ayarlar bölümünden düzenleyebilirsiniz.',
          usedFallback: true,
        );
      }

            final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final programTitle = extractProgramTitle(body) ??
          SupabaseConfig.defaultDepartment;
      final parsedSemesters = extractSemestersFromHtml(body, sourceUrl: url);

      if (parsedSemesters.isNotEmpty) {
        return KtuCatalogResult(
          success: true,
          programTitle: programTitle,
          sourceUrl: url,
          semesters: parsedSemesters,
          message:
              '$programTitle programından ${parsedSemesters.length} dönem tarihi başarıyla alındı.',
          usedFallback: false,
        );
      }

      return KtuCatalogResult(
        success: true,
        programTitle: programTitle,
        sourceUrl: url,
        semesters: defaults,
        message:
            '$programTitle sayfasına erişildi ancak açık Güz/Bahar tarih aralığı bulunamadı. KTÜ 2026-2027 akademik takvim varsayılanları uygulandı.',
        usedFallback: true,
      );
    } catch (_) {
      return KtuCatalogResult(
        success: false,
        programTitle: SupabaseConfig.defaultDepartment,
        sourceUrl: url,
        semesters: defaults,
        message:
            'KTÜ katalog sunucusuna şu anda ulaşılamıyor (ağ veya protokol hatası). KTÜ 2026-2027 varsayılan tarihleri yüklendi; istediğiniz zaman manuel düzenleyebilirsiniz.',
        usedFallback: true,
      );
    }
  }

  /// HTML içerikten `<title>` veya başlık bilgisini ayıklar.
  static String? extractProgramTitle(String html) {
    final titleMatch = RegExp(
      r'<title[^>]*>(.*?)</title>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    if (titleMatch != null) {
      final cleaned = _stripTags(titleMatch.group(1) ?? '').trim();
      if (cleaned.isNotEmpty) return cleaned;
    }

    final headingMatch = RegExp(
      r'<h1[^>]*>(.*?)</h1>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    if (headingMatch != null) {
      final cleaned = _stripTags(headingMatch.group(1) ?? '').trim();
      if (cleaned.isNotEmpty) return cleaned;
    }
    return null;
  }

  /// HTML/JSON metninde Güz veya Bahar anahtar kelimesi yakınındaki
  /// `dd.MM.yyyy - dd.MM.yyyy` tarih aralıklarını yakalar.
  static List<Semester> extractSemestersFromHtml(
    String html, {
    required String sourceUrl,
    DateTime? referenceDate,
  }) {
    final plainText = _stripTags(html).replaceAll(RegExp(r'\s+'), ' ');
    final now = referenceDate ?? DateTime.now();
    final isGuzActive = now.month >= 8 || now.month == 1;
    final found = <Semester>[];

    final rangePattern = RegExp(
      r'(Güz|Guz|Bahar|Yaz)\s+(?:Yarıyılı|Dönemi|Donemi)?[^0-9]{0,60}(\d{1,2})[./](\d{1,2})[./](\d{4})\s*[-–—]\s*(\d{1,2})[./](\d{1,2})[./](\d{4})',
      caseSensitive: false,
    );

    final seenTerms = <TermType>{};
    for (final match in rangePattern.allMatches(plainText)) {
      final termToken = (match.group(1) ?? '').toLowerCase();
      final TermType term;
      if (termToken.startsWith('bahar')) {
        term = TermType.bahar;
      } else if (termToken.startsWith('yaz')) {
        term = TermType.yaz;
      } else {
        term = TermType.guz;
      }
      if (seenTerms.contains(term)) continue;

      final start = _safeDate(
        match.group(4),
        match.group(3),
        match.group(2),
      );
      final end = _safeDate(
        match.group(7),
        match.group(6),
        match.group(5),
      );
      if (start == null || end == null || end.isBefore(start)) continue;

      seenTerms.add(term);
      final academicYear = term == TermType.guz
          ? '${start.year}-${start.year + 1}'
          : '${end.year - 1}-${end.year}';
      final active = (term == TermType.guz && isGuzActive) ||
          (term == TermType.bahar && !isGuzActive);

      found.add(
        Semester(
          id: _uuid.v4(),
          name: '$academicYear ${term.label} Yarıyılı',
          academicYear: academicYear,
          term: term,
          startDate: start,
          endDate: end,
          isActive: active,
          sourceUrl: sourceUrl,
        ),
      );
    }

    return found;
  }

  static DateTime? _safeDate(String? yStr, String? mStr, String? dStr) {
    final y = int.tryParse(yStr ?? '');
    final m = int.tryParse(mStr ?? '');
    final d = int.tryParse(dStr ?? '');
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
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
