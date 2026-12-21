import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/ktu_theme.dart';
import '../../models/course.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key});

  Future<void> _openAddDialog(BuildContext context, Course course) async {
    var date = DateTime.now();
    final hoursController = TextEditingController(text: '1');
    final reasonController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final fmt = DateFormat('d MMMM yyyy', 'tr_TR');
            return AlertDialog(
              title: Text('Devamsızlık Ekle • ${course.name}'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: date,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2032),
                          locale: const Locale('tr', 'TR'),
                        );
                        if (picked != null) {
                          setLocal(() => date = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(fmt.format(date)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: hoursController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Devamsızlık Saati',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonController,
                      decoration: const InputDecoration(
                        labelText: 'Açıklama (isteğe bağlı)',
                        hintText: 'Örn. Sağlık raporu, kişisel iş',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Vazgeç'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Ekle'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true && context.mounted) {
      final parsedHours =
          (int.tryParse(hoursController.text.trim()) ?? 1).clamp(1, 24);
      await context.read<AppState>().addAttendance(
            courseId: course.id,
            date: date,
            hours: parsedHours,
            reason: reasonController.text,
          );
    }

    hoursController.dispose();
    reasonController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final courses = state.activeCourses;

    if (courses.isEmpty) {
      return const EmptyStateView(
        icon: Icons.fact_check_outlined,
        title: 'Ders bulunamadı',
        message:
            'Devamsızlık takibi için önce Dersler sekmesinden dönem derslerinizi ekleyin.',
      );
    }

    final criticalCount =
        courses.where((c) => state.isAttendanceCritical(c.id)).length;
    final warningCount =
        courses.where((c) => state.isAttendanceWarning(c.id)).length;
    final fmt = DateFormat('d MMMM yyyy', 'tr_TR');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
      children: [
        MinimalCard(
          color: theme.brightness == Brightness.dark
              ? const Color(0xFF142A42)
              : KtuColors.iceBlue,
          borderColor: KtuColors.secondary.withOpacity(0.28),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, color: KtuColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  criticalCount > 0
                      ? '$criticalCount derste devamsızlık sınırı aşıldı veya doldu. $warningCount derste uyarı seviyesindesiniz.'
                      : warningCount > 0
                          ? '$warningCount derste devamsızlık sınırının %70 üzerindesiniz.'
                          : 'Tüm derslerinizde devamsızlık durumunuz güvenli görünüyor.',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...courses.map((course) {
          final used = state.usedAbsenceHours(course.id);
          final remaining = (course.maxAbsenceHours - used).clamp(0, 999);
          final critical = state.isAttendanceCritical(course.id);
          final warning = state.isAttendanceWarning(course.id);
          final logs = state.logsForCourse(course.id);
          final accentColor = critical
              ? KtuColors.danger
              : warning
                  ? KtuColors.warning
                  : course.colorValue;

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: MinimalCard(
              borderColor: (critical || warning)
                  ? accentColor.withOpacity(0.5)
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accentColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Kullanılan: $used / ${course.maxAbsenceHours} saat • Kalan: $remaining saat',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: (critical || warning)
                                    ? accentColor
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (critical)
                        const Chip(
                          label: Text(
                            'SINIR',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: KtuColors.danger,
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                          side: BorderSide(color: KtuColors.danger),
                        )
                      else if (warning)
                        const Chip(
                          label: Text(
                            'DİKKAT',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: KtuColors.warning,
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                          side: BorderSide(color: KtuColors.warning),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AbsenceProgressBar(
                    usedHours: used,
                    maxHours: course.maxAbsenceHours,
                    height: 8,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => state.addAttendance(
                          courseId: course.id,
                          date: DateTime.now(),
                          hours: 1,
                          reason: 'Hızlı ekleme',
                        ),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('+1 Saat'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => state.addAttendance(
                          courseId: course.id,
                          date: DateTime.now(),
                          hours: 2,
                          reason: 'Hızlı ekleme',
                        ),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('+2 Saat'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _openAddDialog(context, course),
                        icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                        label: const Text('Tarihli Ekle'),
                      ),
                    ],
                  ),
                  if (logs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(
                        'Devamsızlık Geçmişi (${logs.length} kayıt)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      children: logs.map((log) {
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: KtuColors.primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${log.hours} sa',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: KtuColors.primary,
                              ),
                            ),
                          ),
                          title: Text(fmt.format(log.date)),
                          subtitle: log.reason.isNotEmpty
                              ? Text(log.reason)
                              : null,
                          trailing: IconButton(
                            tooltip: 'Kaydı sil',
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => state.deleteAttendance(log.id),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
