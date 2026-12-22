import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/ktu_theme.dart';
import '../../models/course.dart';
import '../../models/exam.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.onNavigate,
  });

  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final now = DateTime.now();
    final dateFmt = DateFormat('d MMMM EEEE', 'tr_TR');
    final examDateFmt = DateFormat('d MMMM • HH:mm', 'tr_TR');

    final activeSemester = state.activeSemester;
    final nextExam = state.nextExam;
    final nextExamCourse =
        nextExam != null ? state.courseById(nextExam.courseId) : null;
    final upcoming = state.upcomingExams.take(4).toList();
    final todaySchedules = state.todaySchedules;
    final warningCourses = state.activeCourses
        .where(
          (c) =>
              state.isAttendanceWarning(c.id) ||
              state.isAttendanceCritical(c.id),
        )
        .toList();

    final isWide = MediaQuery.sizeOf(context).width >= 960;

    return RefreshIndicator(
      onRefresh: state.refreshData,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Üst başlık + tarih
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateFmt.format(now),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activeSemester?.name ?? 'Akademik Dönem',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (activeSemester != null)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    PopupMenuButton<int>(
                      tooltip: 'Sınıf filtresi değiştir',
                      onSelected: (val) =>
                          state.setSelectedGrade(val == 0 ? null : val),
                      itemBuilder: (_) => const [
                        PopupMenuItem<int>(value: 1, child: Text('1. Sınıf')),
                        PopupMenuItem<int>(value: 2, child: Text('2. Sınıf')),
                        PopupMenuItem<int>(value: 3, child: Text('3. Sınıf')),
                        PopupMenuItem<int>(value: 4, child: Text('4. Sınıf')),
                        PopupMenuItem<int>(
                          value: 0,
                          child: Text('Tüm Sınıflar'),
                        ),
                      ],
                      child: Chip(
                        avatar: const Icon(Icons.school_outlined, size: 15),
                        label: Text(
                          state.selectedGrade != null
                              ? '${state.selectedGrade}. Sınıf'
                              : 'Tümü',
                        ),
                      ),
                    ),
                    Chip(
                      avatar:
                          const Icon(Icons.calendar_today_rounded, size: 15),
                      label: Text(activeSemester.statusLabel(now)),
                    ),
                  ],
                ),
            ],
          ),
          if (activeSemester != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: activeSemester.progress(now),
                minHeight: 5,
                backgroundColor: theme.brightness == Brightness.dark
                    ? KtuColors.borderDark
                    : KtuColors.iceBlue,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  KtuColors.secondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),

          // Hero: En yakın sınav geri sayımı
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[KtuColors.primary, KtuColors.secondary],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: nextExam == null
                ? Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sıradaki Sınav',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Yaklaşan sınav kaydınız yok',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Vize veya final tarihlerini ekleyerek canlı geri sayım ve hatırlatıcı başlatın.',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: KtuColors.primary,
                        ),
                        onPressed: () => onNavigate(2),
                        child: const Text('Sınav Ekle'),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${nextExam.examType.label} • EN YAKIN SINAV',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              nextExamCourse?.name ?? 'Ders',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${nextExam.title} • ${examDateFmt.format(nextExam.examDate)}'
                              '${nextExam.location.isNotEmpty ? ' • ${nextExam.location}' : ''}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.25),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              nextExam.daysRemaining(now).clamp(0, 999).toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'GÜN KALDI',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 18),

          // KPI kartları
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 700 ? 4 : 2;
              const spacing = 12.0;
              final cardWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  _StatCard(
                    width: cardWidth,
                    label: 'Aktif Ders',
                    value: '${state.activeCourses.length}',
                    icon: Icons.menu_book_rounded,
                    color: KtuColors.primary,
                    onTap: () => onNavigate(1),
                  ),
                  _StatCard(
                    width: cardWidth,
                    label: 'Yaklaşan Sınav',
                    value: '${state.upcomingExams.length}',
                    icon: Icons.event_note_rounded,
                    color: KtuColors.secondary,
                    onTap: () => onNavigate(2),
                  ),
                  _StatCard(
                    width: cardWidth,
                    label: 'Ders Notu',
                    value: '${state.activeNotes.length}',
                    icon: Icons.description_rounded,
                    color: KtuColors.success,
                    onTap: () => onNavigate(4),
                  ),
                  _StatCard(
                    width: cardWidth,
                    label: 'Devamsızlık Uyarısı',
                    value: '${warningCourses.length}',
                    icon: Icons.warning_amber_rounded,
                    color: warningCourses.isEmpty
                        ? KtuColors.success
                        : KtuColors.warning,
                    onTap: () => onNavigate(3),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),

          // Ana iki kolonlu alan (masaüstünde yan yana)
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _TodayScheduleCard(
                    todaySchedules: todaySchedules,
                    onSeeAll: () => onNavigate(1),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _UpcomingExamsCard(
                    exams: upcoming,
                    onSeeAll: () => onNavigate(2),
                  ),
                ),
              ],
            )
          else ...[
            _TodayScheduleCard(
              todaySchedules: todaySchedules,
              onSeeAll: () => onNavigate(1),
            ),
            const SizedBox(height: 16),
            _UpcomingExamsCard(
              exams: upcoming,
              onSeeAll: () => onNavigate(2),
            ),
          ],

          if (warningCourses.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Devamsızlık Dikkat',
              subtitle: 'Sınırın %70’ini aşan dersleriniz',
              trailing: TextButton(
                onPressed: () => onNavigate(3),
                child: const Text('Tümünü Gör'),
              ),
            ),
            const SizedBox(height: 8),
            ...warningCourses.map((course) {
              final used = state.usedAbsenceHours(course.id);
              final critical = state.isAttendanceCritical(course.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: MinimalCard(
                  borderColor: (critical ? KtuColors.danger : KtuColors.warning)
                      .withOpacity(0.45),
                  onTap: () => onNavigate(3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            critical
                                ? Icons.error_outline_rounded
                                : Icons.warning_amber_rounded,
                            size: 18,
                            color: critical
                                ? KtuColors.danger
                                : KtuColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              course.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '$used / ${course.maxAbsenceHours} saat',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: critical
                                  ? KtuColors.danger
                                  : KtuColors.warning,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AbsenceProgressBar(
                        usedHours: used,
                        maxHours: course.maxAbsenceHours,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final double width;
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: MinimalCard(
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayScheduleCard extends StatelessWidget {
  const _TodayScheduleCard({
    required this.todaySchedules,
    required this.onSeeAll,
  });

  final List<({Course course, CourseSchedule schedule})> todaySchedules;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MinimalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Bugünkü Dersler',
            subtitle: '${todaySchedules.length} ders planlandı',
            trailing: TextButton(
              onPressed: onSeeAll,
              child: const Text('Program'),
            ),
          ),
          const SizedBox(height: 12),
          if (todaySchedules.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Row(
                children: [
                  Icon(
                    Icons.wb_sunny_outlined,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bugün kayıtlı dersiniz bulunmuyor.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...todaySchedules.map((item) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 40,
                      decoration: BoxDecoration(
                        color: item.course.colorValue,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.course.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            item.schedule.room.isNotEmpty
                                ? item.schedule.room
                                : (item.course.room.isNotEmpty
                                    ? item.course.room
                                    : item.course.instructor),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${item.schedule.startTime}–${item.schedule.endTime}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _UpcomingExamsCard extends StatelessWidget {
  const _UpcomingExamsCard({
    required this.exams,
    required this.onSeeAll,
  });

  final List<Exam> exams;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final fmt = DateFormat('d MMM, HH:mm', 'tr_TR');

    return MinimalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Yaklaşan Sınavlar',
            subtitle: 'Vize, final ve diğer değerlendirmeler',
            trailing: TextButton(
              onPressed: onSeeAll,
              child: const Text('Tümü'),
            ),
          ),
          const SizedBox(height: 12),
          if (exams.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'Henüz yaklaşan sınav eklenmedi.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...exams.map((exam) {
              final course = state.courseById(exam.courseId);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: course?.colorValue ?? KtuColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${course?.name ?? 'Ders'} • ${exam.examType.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            fmt.format(exam.examDate),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    CountdownBadge(exam: exam),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
