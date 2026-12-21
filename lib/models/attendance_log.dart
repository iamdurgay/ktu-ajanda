class AttendanceLog {
  const AttendanceLog({
    required this.id,
    required this.courseId,
    required this.date,
    required this.hours,
    this.reason = '',
  });

  final String id;
  final String courseId;
  final DateTime date;
  final int hours;
  final String reason;

  AttendanceLog copyWith({
    String? id,
    String? courseId,
    DateTime? date,
    int? hours,
    String? reason,
  }) {
    return AttendanceLog(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      date: date ?? this.date,
      hours: hours ?? this.hours,
      reason: reason ?? this.reason,
    );
  }

  factory AttendanceLog.fromJson(Map<String, dynamic> json) {
    return AttendanceLog(
      id: json['id'] as String,
      courseId: json['course_id'] as String,
      date: DateTime.parse(json['log_date'] as String),
      hours: (json['hours'] as num?)?.toInt() ?? 1,
      reason: (json['reason'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson({String? userId}) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final map = <String, dynamic>{
      'id': id,
      'course_id': courseId,
      'log_date': '$y-$m-$d',
      'hours': hours,
      'reason': reason,
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    return map;
  }
}
