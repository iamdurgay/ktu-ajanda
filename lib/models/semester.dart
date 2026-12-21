enum TermType {
  guz,
  bahar,
  yaz;

  String get label {
    switch (this) {
      case TermType.guz:
        return 'Güz';
      case TermType.bahar:
        return 'Bahar';
      case TermType.yaz:
        return 'Yaz';
    }
  }

  String get dbValue {
    switch (this) {
      case TermType.guz:
        return 'guz';
      case TermType.bahar:
        return 'bahar';
      case TermType.yaz:
        return 'yaz';
    }
  }

  static TermType fromDbValue(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'bahar':
        return TermType.bahar;
      case 'yaz':
        return TermType.yaz;
      default:
        return TermType.guz;
    }
  }
}

class Semester {
  const Semester({
    required this.id,
    required this.name,
    required this.academicYear,
    required this.term,
    required this.startDate,
    required this.endDate,
    this.isActive = false,
    this.sourceUrl,
  });

  final String id;
  final String name;
  final String academicYear;
  final TermType term;
  final DateTime startDate;
  final DateTime endDate;
  final bool isActive;
  final String? sourceUrl;

  int get totalWeeks {
    final days = endDate.difference(startDate).inDays + 1;
    if (days <= 0) return 1;
    return ((days + 6) ~/ 7).clamp(1, 30);
  }

  int currentWeek(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    if (today.isBefore(start)) return 0;
    if (today.isAfter(end)) return totalWeeks;
    final diffDays = today.difference(start).inDays;
    return (diffDays ~/ 7) + 1;
  }

  double progress(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    final totalDays = end.difference(start).inDays;
    if (totalDays <= 0) return 1.0;
    if (today.isBefore(start)) return 0.0;
    if (today.isAfter(end)) return 1.0;
    return (today.difference(start).inDays / totalDays).clamp(0.0, 1.0);
  }

  String statusLabel(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    if (today.isBefore(start)) {
      final days = start.difference(today).inDays;
      return 'Başlamasına $days gün var';
    }
    if (today.isAfter(end)) {
      return 'Dönem tamamlandı';
    }
    return '${currentWeek(now)}. hafta / $totalWeeks hafta';
  }

  Semester copyWith({
    String? id,
    String? name,
    String? academicYear,
    TermType? term,
    DateTime? startDate,
    DateTime? endDate,
    bool? isActive,
    String? sourceUrl,
  }) {
    return Semester(
      id: id ?? this.id,
      name: name ?? this.name,
      academicYear: academicYear ?? this.academicYear,
      term: term ?? this.term,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isActive: isActive ?? this.isActive,
      sourceUrl: sourceUrl ?? this.sourceUrl,
    );
  }

  factory Semester.fromJson(Map<String, dynamic> json) {
    return Semester(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'Dönem',
      academicYear: (json['academic_year'] as String?) ?? '2026-2027',
      term: TermType.fromDbValue(json['term'] as String?),
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      isActive: (json['is_active'] as bool?) ?? false,
      sourceUrl: json['source_url'] as String?,
    );
  }

  Map<String, dynamic> toJson({String? userId}) {
    final map = <String, dynamic>{
      'id': id,
      'name': name,
      'academic_year': academicYear,
      'term': term.dbValue,
      'start_date': _formatDateOnly(startDate),
      'end_date': _formatDateOnly(endDate),
      'is_active': isActive,
      'source_url': sourceUrl,
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    return map;
  }

  static String _formatDateOnly(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
