enum ExamType {
  vize,
  finalExam,
  butunleme,
  quiz,
  odev;

  String get label {
    switch (this) {
      case ExamType.vize:
        return 'Vize';
      case ExamType.finalExam:
        return 'Final';
      case ExamType.butunleme:
        return 'Bütünleme';
      case ExamType.quiz:
        return 'Quiz';
      case ExamType.odev:
        return 'Ödev';
    }
  }

  String get dbValue {
    switch (this) {
      case ExamType.vize:
        return 'vize';
      case ExamType.finalExam:
        return 'final';
      case ExamType.butunleme:
        return 'butunleme';
      case ExamType.quiz:
        return 'quiz';
      case ExamType.odev:
        return 'odev';
    }
  }

  static ExamType fromDbValue(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'final':
      case 'finalexam':
        return ExamType.finalExam;
      case 'butunleme':
        return ExamType.butunleme;
      case 'quiz':
        return ExamType.quiz;
      case 'odev':
        return ExamType.odev;
      default:
        return ExamType.vize;
    }
  }
}

enum ExamUrgency {
  past,
  critical, // 0..3 gün
  soon, // 4..7 gün
  upcoming, // 8+ gün
}

class Exam {
  const Exam({
    required this.id,
    required this.courseId,
    required this.examType,
    required this.title,
    required this.examDate,
    this.location = '',
    this.weight,
    this.score,
    this.notes = '',
    this.reminderDays = const <int>[7, 3, 1, 0],
  });

  final String id;
  final String courseId;
  final ExamType examType;
  final String title;
  final DateTime examDate;
  final String location;
  final int? weight;
  final double? score;
  final String notes;
  final List<int> reminderDays;

  int daysRemaining(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(examDate.year, examDate.month, examDate.day);
    return target.difference(today).inDays;
  }

  bool isPast(DateTime now) => examDate.isBefore(now);

  ExamUrgency urgency(DateTime now) {
    final days = daysRemaining(now);
    if (days < 0 || (days == 0 && examDate.isBefore(now))) {
      return ExamUrgency.past;
    }
    if (days <= 3) return ExamUrgency.critical;
    if (days <= 7) return ExamUrgency.soon;
    return ExamUrgency.upcoming;
  }

  String countdownText(DateTime now) {
    final days = daysRemaining(now);
    if (days < 0) {
      return '${days.abs()} gün geçti';
    }
    if (days == 0) {
      if (examDate.isBefore(now)) return 'Tamamlandı';
      final diffHours = examDate.difference(now).inHours;
      if (diffHours <= 0) {
        final diffMin = examDate.difference(now).inMinutes.clamp(1, 59);
        return '$diffMin dk kaldı';
      }
      return 'Bugün ($diffHours sa)';
    }
    if (days == 1) return 'Yarın';
    return '$days gün kaldı';
  }

  Exam copyWith({
    String? id,
    String? courseId,
    ExamType? examType,
    String? title,
    DateTime? examDate,
    String? location,
    int? weight,
    bool clearWeight = false,
    double? score,
    bool clearScore = false,
    String? notes,
    List<int>? reminderDays,
  }) {
    return Exam(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      examType: examType ?? this.examType,
      title: title ?? this.title,
      examDate: examDate ?? this.examDate,
      location: location ?? this.location,
      weight: clearWeight ? null : (weight ?? this.weight),
      score: clearScore ? null : (score ?? this.score),
      notes: notes ?? this.notes,
      reminderDays: reminderDays ?? this.reminderDays,
    );
  }

  factory Exam.fromJson(Map<String, dynamic> json) {
    final rawReminders = json['reminder_days'];
    final parsedReminders = rawReminders is List
        ? rawReminders
            .map((e) => (e as num).toInt())
            .toSet()
            .toList()
        : <int>[7, 3, 1, 0];
    parsedReminders.sort((a, b) => b.compareTo(a));

    return Exam(
      id: json['id'] as String,
      courseId: json['course_id'] as String,
      examType: ExamType.fromDbValue(json['exam_type'] as String?),
      title: (json['title'] as String?) ?? 'Sınav',
      examDate: DateTime.parse(json['exam_date'] as String).toLocal(),
      location: (json['location'] as String?) ?? '',
      weight: (json['weight'] as num?)?.toInt(),
      score: (json['score'] as num?)?.toDouble(),
      notes: (json['notes'] as String?) ?? '',
      reminderDays: parsedReminders,
    );
  }

  Map<String, dynamic> toJson({String? userId}) {
    final map = <String, dynamic>{
      'id': id,
      'course_id': courseId,
      'exam_type': examType.dbValue,
      'title': title,
      'exam_date': examDate.toUtc().toIso8601String(),
      'location': location,
      'weight': weight,
      'score': score,
      'notes': notes,
      'reminder_days': reminderDays,
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    return map;
  }
}
