import 'package:flutter/material.dart';

import '../core/theme/ktu_theme.dart';

const List<String> turkishDayNames = <String>[
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];

const List<String> turkishDayShortNames = <String>[
  'Pzt',
  'Sal',
  'Çar',
  'Per',
  'Cum',
  'Cmt',
  'Paz',
];

class CourseSchedule {
  const CourseSchedule({
    required this.id,
    required this.courseId,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.room = '',
  });

  final String id;
  final String courseId;
  final int dayOfWeek; // 1 = Pazartesi .. 7 = Pazar
  final String startTime; // '09:00'
  final String endTime; // '11:45'
  final String room;

  String get dayNameTr {
    final index = (dayOfWeek - 1).clamp(0, 6);
    return turkishDayNames[index];
  }

  String get dayShortTr {
    final index = (dayOfWeek - 1).clamp(0, 6);
    return turkishDayShortNames[index];
  }

  String get summary => '$dayShortTr $startTime–$endTime';

  CourseSchedule copyWith({
    String? id,
    String? courseId,
    int? dayOfWeek,
    String? startTime,
    String? endTime,
    String? room,
  }) {
    return CourseSchedule(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      room: room ?? this.room,
    );
  }

  factory CourseSchedule.fromJson(Map<String, dynamic> json) {
    return CourseSchedule(
      id: json['id'] as String,
      courseId: json['course_id'] as String,
      dayOfWeek: ((json['day_of_week'] as num?)?.toInt() ?? 1).clamp(1, 7),
      startTime: (json['start_time'] as String?) ?? '09:00',
      endTime: (json['end_time'] as String?) ?? '10:50',
      room: (json['room'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson({String? userId}) {
    final map = <String, dynamic>{
      'id': id,
      'course_id': courseId,
      'day_of_week': dayOfWeek,
      'start_time': startTime,
      'end_time': endTime,
      'room': room,
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    return map;
  }
}

class Course {
  const Course({
    required this.id,
    required this.semesterId,
    required this.name,
    this.code = '',
    this.instructor = '',
    this.room = '',
    this.credits = 3,
    this.weeklyHours = 3,
    this.maxAbsenceHours = 12,
    this.gradeLevel,
    this.colorHex = '#00406C',
    this.schedules = const <CourseSchedule>[],
  });

  final String id;
  final String semesterId;
  final String code;
  final String name;
  final String instructor;
  final String room;
  final int credits;
  final int weeklyHours;
  final int maxAbsenceHours;
  final int? gradeLevel; // 1..4 (opsiyonel)
  final String colorHex;
  final List<CourseSchedule> schedules;

  Color get colorValue => parseHexColor(colorHex);

  /// KTÜ standart hesaplama: 14 hafta üzerinden teorik (%30) veya uygulamalı (%20).
  static int calculateAbsenceLimit({
    required int weeklyHours,
    required bool isLabOrApplied,
    int totalWeeks = 14,
  }) {
    final totalHours = weeklyHours * totalWeeks;
    final ratio = isLabOrApplied ? 0.20 : 0.30;
    return (totalHours * ratio).floor();
  }

  Course copyWith({
    String? id,
    String? semesterId,
    String? code,
    String? name,
    String? instructor,
    String? room,
    int? credits,
    int? weeklyHours,
    int? maxAbsenceHours,
    int? gradeLevel,
    bool clearGradeLevel = false,
    String? colorHex,
    List<CourseSchedule>? schedules,
  }) {
    return Course(
      id: id ?? this.id,
      semesterId: semesterId ?? this.semesterId,
      code: code ?? this.code,
      name: name ?? this.name,
      instructor: instructor ?? this.instructor,
      room: room ?? this.room,
      credits: credits ?? this.credits,
      weeklyHours: weeklyHours ?? this.weeklyHours,
      maxAbsenceHours: maxAbsenceHours ?? this.maxAbsenceHours,
      gradeLevel: clearGradeLevel ? null : (gradeLevel ?? this.gradeLevel),
      colorHex: colorHex ?? this.colorHex,
      schedules: schedules ?? this.schedules,
    );
  }

  factory Course.fromJson(
    Map<String, dynamic> json, {
    List<CourseSchedule>? schedules,
  }) {
    List<CourseSchedule> parsedSchedules = schedules ?? const [];
    if (schedules == null && json['schedules'] is List) {
      parsedSchedules = (json['schedules'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(CourseSchedule.fromJson)
          .toList();
    }
    return Course(
      id: json['id'] as String,
      semesterId: json['semester_id'] as String,
      code: (json['code'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Ders',
      instructor: (json['instructor'] as String?) ?? '',
      room: (json['room'] as String?) ?? '',
      credits: (json['credits'] as num?)?.toInt() ?? 3,
      weeklyHours: (json['weekly_hours'] as num?)?.toInt() ?? 3,
      maxAbsenceHours: (json['max_absence_hours'] as num?)?.toInt() ?? 12,
      gradeLevel: (json['grade_level'] as num?)?.toInt(),
      colorHex: (json['color_hex'] as String?) ?? '#00406C',
      schedules: parsedSchedules,
    );
  }

  Map<String, dynamic> toJson({
    String? userId,
    bool includeSchedules = false,
  }) {
    final map = <String, dynamic>{
      'id': id,
      'semester_id': semesterId,
      'code': code,
      'name': name,
      'instructor': instructor,
      'room': room,
      'credits': credits,
      'weekly_hours': weeklyHours,
      'max_absence_hours': maxAbsenceHours,
      'grade_level': gradeLevel,
      'color_hex': colorHex,
    };
    if (userId != null) {
      map['user_id'] = userId;
    }
    if (includeSchedules) {
      map['schedules'] = schedules.map((s) => s.toJson()).toList();
    }
    return map;
  }
}
