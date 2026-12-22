import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/ktu_theme.dart';
import '../../models/course.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  bool _showScheduleView = false;

  Future<void> _openCourseDialog({Course? existing}) async {
    final saved = await showDialog<Course>(
      context: context,
      builder: (_) => _CourseEditorDialog(existing: existing),
    );
    if (saved != null && mounted) {
      await context.read<AppState>().saveCourse(saved);
    }
  }

  Future<void> _confirmDelete(Course course) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dersi Sil'),
        content: Text(
          '"${course.name}" dersini silerseniz bu derse ait sınavlar, devamsızlık kayıtları ve notlar da silinecektir. Emin misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: KtuColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<AppState>().deleteCourse(course.id);
    }
  }

  Future<void> _syncFromKtu() async {
    final state = context.read<AppState>();
    final msg = await state.syncFromKtuBilgisayar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final courses = state.activeCourses;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('Derslerim'),
                        icon: Icon(Icons.list_alt_rounded, size: 17),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Haftalık'),
                        icon: Icon(Icons.calendar_view_week_rounded, size: 17),
                      ),
                    ],
                    selected: <bool>{_showScheduleView},
                    onSelectionChanged: (s) {
                      setState(() => _showScheduleView = s.first);
                    },
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: state.busy ? null : _syncFromKtu,
                      icon: const Icon(Icons.cloud_download_outlined, size: 18),
                      label: const Text('KTÜ\'den Çek'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _openCourseDialog(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Ders Ekle'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
            child: SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    label: const Text('Tüm Sınıflar'),
                    selected: state.selectedGrade == null,
                    onSelected: (_) => state.setSelectedGrade(null),
                  ),
                  const SizedBox(width: 8),
                  for (var g = 1; g <= 4; g++) ...[
                    ChoiceChip(
                      label: Text('$g. Sınıf'),
                      selected: state.selectedGrade == g,
                      onSelected: (_) => state.setSelectedGrade(g),
                    ),
                    if (g < 4) const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: courses.isEmpty
                ? EmptyStateView(
                    icon: Icons.menu_book_outlined,
                    title: 'Henüz ders eklenmemiş',
                    message:
                        'Aktif döneminize ait derslerinizi ekleyerek haftalık program, sınav geri sayımı ve devamsızlık takibine başlayın.',
                    actionLabel: 'İlk Dersi Ekle',
                    onAction: () => _openCourseDialog(),
                  )
                : _showScheduleView
                    ? _WeeklyScheduleView(courses: courses)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 80),
                        itemCount: courses.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final course = courses[index];
                          final used = state.usedAbsenceHours(course.id);
                          return _CourseCard(
                            course: course,
                            usedAbsence: used,
                            onEdit: () => _openCourseDialog(existing: course),
                            onDelete: () => _confirmDelete(course),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.usedAbsence,
    required this.onEdit,
    required this.onDelete,
  });

  final Course course;
  final int usedAbsence;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MinimalCard(
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 74,
            decoration: BoxDecoration(
              color: course.colorValue,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (course.code.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: course.colorValue.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          course.code,
                          style: TextStyle(
                            color: course.colorValue,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        course.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') onEdit();
                        if (value == 'delete') onDelete();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem<String>(
                          value: 'edit',
                          child: Text('Düzenle'),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text(
                            'Sil',
                            style: TextStyle(color: KtuColors.danger),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (course.instructor.isNotEmpty) course.instructor,
                    if (course.room.isNotEmpty) course.room,
                    '${course.credits} Kredi',
                    '${course.weeklyHours} sa/hf',
                    if (course.gradeLevel != null) '${course.gradeLevel}. Sınıf',
                  ].join(' • '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (course.schedules.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: course.schedules
                        .map(
                          (s) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withOpacity(0.6),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              s.summary,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AbsenceProgressBar(
                        usedHours: usedAbsence,
                        maxHours: course.maxAbsenceHours,
                        height: 6,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Devamsızlık: $usedAbsence/${course.maxAbsenceHours} sa',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyScheduleView extends StatelessWidget {
  const _WeeklyScheduleView({required this.courses});

  final List<Course> courses;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entriesByDay = <int, List<({Course course, CourseSchedule slot})>>{};
    for (var day = 1; day <= 7; day++) {
      entriesByDay[day] = [];
    }
    for (final c in courses) {
      for (final s in c.schedules) {
        entriesByDay[s.dayOfWeek]?.add((course: c, slot: s));
      }
    }
    for (final list in entriesByDay.values) {
      list.sort((a, b) => a.slot.startTime.compareTo(b.slot.startTime));
    }

    final activeDays = [1, 2, 3, 4, 5, 6, 7]
        .where((d) => d <= 5 || (entriesByDay[d]?.isNotEmpty ?? false))
        .toList();

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      itemCount: activeDays.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final day = activeDays[index];
        final items = entriesByDay[day] ?? const [];
        final isToday = DateTime.now().weekday == day;

        return MinimalCard(
          borderColor:
              isToday ? KtuColors.secondary.withOpacity(0.6) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    turkishDayNames[day - 1],
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (isToday) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: KtuColors.secondary.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'BUGÜN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: KtuColors.secondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              if (items.isEmpty)
                Text(
                  'Ders yok',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...items.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          height: 36,
                          decoration: BoxDecoration(
                            color: item.course.colorValue,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 10),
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
                                item.slot.room.isNotEmpty
                                    ? item.slot.room
                                    : item.course.room,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${item.slot.startTime}–${item.slot.endTime}',
                          style: const TextStyle(
                            fontSize: 12.5,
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
      },
    );
  }
}

class _CourseEditorDialog extends StatefulWidget {
  const _CourseEditorDialog({this.existing});

  final Course? existing;

  @override
  State<_CourseEditorDialog> createState() => _CourseEditorDialogState();
}

class _CourseEditorDialogState extends State<_CourseEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  static const _uuid = Uuid();

  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _instructorController;
  late final TextEditingController _roomController;
  late final TextEditingController _creditsController;
  late final TextEditingController _weeklyHoursController;
  late final TextEditingController _maxAbsenceController;

  late String _colorHex;
  int? _gradeLevel;
  late List<CourseSchedule> _schedules;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _codeController = TextEditingController(text: e?.code ?? '');
    _instructorController = TextEditingController(text: e?.instructor ?? '');
    _roomController = TextEditingController(text: e?.room ?? '');
    _creditsController = TextEditingController(text: '${e?.credits ?? 3}');
    _weeklyHoursController =
        TextEditingController(text: '${e?.weeklyHours ?? 3}');
    _maxAbsenceController =
        TextEditingController(text: '${e?.maxAbsenceHours ?? 12}');
    _colorHex = e?.colorHex ?? KtuColors.courseColorOptions.first;
    _gradeLevel = e?.gradeLevel;
    _schedules = List<CourseSchedule>.from(e?.schedules ?? const []);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _instructorController.dispose();
    _roomController.dispose();
    _creditsController.dispose();
    _weeklyHoursController.dispose();
    _maxAbsenceController.dispose();
    super.dispose();
  }

  void _applyKtuPreset({required bool isLab}) {
    final weekly = int.tryParse(_weeklyHoursController.text.trim()) ?? 3;
    final limit = Course.calculateAbsenceLimit(
      weeklyHours: weekly.clamp(1, 30),
      isLabOrApplied: isLab,
    );
    _maxAbsenceController.text = '$limit';
  }

  void _addScheduleSlot() {
    setState(() {
      _schedules.add(
        CourseSchedule(
          id: _uuid.v4(),
          courseId: widget.existing?.id ?? '',
          dayOfWeek: DateTime.monday,
          startTime: '09:00',
          endTime: '11:45',
          room: _roomController.text.trim(),
        ),
      );
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final activeSemId = context.read<AppState>().activeSemester?.id ?? '';
    final course = Course(
      id: widget.existing?.id ?? '',
      semesterId: widget.existing?.semesterId ?? activeSemId,
      code: _codeController.text.trim().toUpperCase(),
      name: _nameController.text.trim(),
      instructor: _instructorController.text.trim(),
      room: _roomController.text.trim(),
      credits: int.tryParse(_creditsController.text.trim()) ?? 3,
      weeklyHours: int.tryParse(_weeklyHoursController.text.trim()) ?? 3,
      maxAbsenceHours: int.tryParse(_maxAbsenceController.text.trim()) ?? 12,
      gradeLevel: _gradeLevel,
      colorHex: _colorHex,
      schedules: _schedules,
    );
    Navigator.of(context).pop(course);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Yeni Ders' : 'Dersi Düzenle'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Ders Adı *',
                    hintText: 'Örn. Osmanlı Türkçesi I',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ders adı gerekli'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _codeController,
                        decoration: const InputDecoration(
                          labelText: 'Ders Kodu',
                          hintText: 'TDE101',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _roomController,
                        decoration: const InputDecoration(
                          labelText: 'Derslik',
                          hintText: 'B-204',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _instructorController,
                  decoration: const InputDecoration(
                    labelText: 'Öğretim Üyesi',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: _gradeLevel,
                  decoration: const InputDecoration(
                    labelText: 'Sınıf Seviyesi',
                  ),
                  items: const [
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Genel / Tüm Sınıflar'),
                    ),
                    DropdownMenuItem<int?>(value: 1, child: Text('1. Sınıf')),
                    DropdownMenuItem<int?>(value: 2, child: Text('2. Sınıf')),
                    DropdownMenuItem<int?>(value: 3, child: Text('3. Sınıf')),
                    DropdownMenuItem<int?>(value: 4, child: Text('4. Sınıf')),
                  ],
                  onChanged: (val) => setState(() => _gradeLevel = val),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _creditsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Kredi'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _weeklyHoursController,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Haftalık Saat'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _maxAbsenceController,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Devam Sınırı'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('KTÜ %30 Teorik',
                          style: TextStyle(fontSize: 11.5)),
                      onPressed: () => _applyKtuPreset(isLab: false),
                    ),
                    ActionChip(
                      label: const Text('KTÜ %20 Uygulama',
                          style: TextStyle(fontSize: 11.5)),
                      onPressed: () => _applyKtuPreset(isLab: true),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Ders Rengi',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: KtuColors.courseColorOptions.map((hex) {
                    final selected = hex == _colorHex;
                    final color = parseHexColor(hex);
                    return InkWell(
                      onTap: () => setState(() => _colorHex = hex),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: selected
                              ? Border.all(color: Colors.white, width: 2)
                              : null,
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: color.withOpacity(0.6),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                        child: selected
                            ? const Icon(Icons.check,
                                size: 16, color: Colors.white)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Haftalık Ders Saatleri',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _addScheduleSlot,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Saat Ekle'),
                    ),
                  ],
                ),
                ..._schedules.asMap().entries.map((entry) {
                  final i = entry.key;
                  final s = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<int>(
                            value: s.dayOfWeek,
                            isDense: true,
                            decoration:
                                const InputDecoration(labelText: 'Gün'),
                            items: List.generate(
                              7,
                              (idx) => DropdownMenuItem<int>(
                                value: idx + 1,
                                child: Text(turkishDayShortNames[idx]),
                              ),
                            ),
                            onChanged: (day) {
                              if (day == null) return;
                              setState(() {
                                _schedules[i] = s.copyWith(dayOfWeek: day);
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            initialValue: s.startTime,
                            decoration:
                                const InputDecoration(labelText: 'Baş.'),
                            onChanged: (val) {
                              _schedules[i] = s.copyWith(startTime: val.trim());
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            initialValue: s.endTime,
                            decoration:
                                const InputDecoration(labelText: 'Bitiş'),
                            onChanged: (val) {
                              _schedules[i] = s.copyWith(endTime: val.trim());
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: 'Kaldır',
                          onPressed: () {
                            setState(() => _schedules.removeAt(i));
                          },
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
