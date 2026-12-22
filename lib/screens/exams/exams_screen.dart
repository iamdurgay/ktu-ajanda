import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/ktu_theme.dart';
import '../../models/course.dart';
import '../../models/exam.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  String _filter = 'all';

  Future<void> _openExamDialog({Exam? existing}) async {
    final state = context.read<AppState>();
    if (state.activeCourses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sınav eklemek için önce en az bir ders eklemelisiniz.'),
        ),
      );
      return;
    }

    final saved = await showDialog<Exam>(
      context: context,
      builder: (_) => _ExamEditorDialog(
        courses: state.activeCourses,
        existing: existing,
      ),
    );
    if (saved != null && mounted) {
      await state.saveExam(saved);
    }
  }

  Future<void> _confirmDelete(Exam exam) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sınavı Sil'),
        content: Text('"${exam.title}" kaydını silmek istiyor musunuz?'),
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
      await context.read<AppState>().deleteExam(exam.id);
    }
  }

  Future<void> _syncExamsFromKtu() async {
    final msg = await context.read<AppState>().syncFromKtuBilgisayar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _importExamFile() async {
    final selectedType = await showDialog<ExamType>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('PDF / CSV Sınav Türü Seç'),
        children: [
          for (final t in const [
            ExamType.vize,
            ExamType.finalExam,
            ExamType.butunleme,
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Text(t.label),
            ),
        ],
      ),
    );
    if (selectedType == null || !mounted) return;

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['pdf', 'csv'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dosya okunamadı. Lütfen tekrar deneyin.')),
      );
      return;
    }

    final msg = await context.read<AppState>().importExamsFromFile(
          bytes: bytes,
          fileName: file.name,
          examType: selectedType,
        );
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
    final theme = Theme.of(context);
    final fmt = DateFormat('d MMMM yyyy, EEEE • HH:mm', 'tr_TR');

    final exams = state.activeExams.where((e) {
      if (_filter == 'all') return true;
      if (_filter == 'other') {
        return e.examType == ExamType.quiz || e.examType == ExamType.odev;
      }
      return e.examType.dbValue == _filter;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'Tümü',
                        selected: _filter == 'all',
                        onTap: () => setState(() => _filter = 'all'),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Vize',
                        selected: _filter == 'vize',
                        onTap: () => setState(() => _filter = 'vize'),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Final',
                        selected: _filter == 'final',
                        onTap: () => setState(() => _filter = 'final'),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Bütünleme',
                        selected: _filter == 'butunleme',
                        onTap: () => setState(() => _filter = 'butunleme'),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Quiz / Ödev',
                        selected: _filter == 'other',
                        onTap: () => setState(() => _filter = 'other'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (state.selectedGrade != null)
                      Chip(
                        avatar: const Icon(Icons.school_outlined, size: 15),
                        label: Text('${state.selectedGrade}. Sınıf'),
                        visualDensity: VisualDensity.compact,
                      ),
                    OutlinedButton.icon(
                      onPressed: state.busy ? null : _syncExamsFromKtu,
                      icon: const Icon(Icons.cloud_download_outlined, size: 18),
                      label: const Text('Takvimi Çek'),
                    ),
                    OutlinedButton.icon(
                      onPressed: state.busy ? null : _importExamFile,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('PDF / CSV'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _openExamDialog(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Sınav Ekle'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: exams.isEmpty
                ? EmptyStateView(
                    icon: Icons.event_note_outlined,
                    title: 'Sınav kaydı bulunamadı',
                    message:
                        'Derslerinize göre vize, final, bütünleme veya ödev tarihlerini manuel ekleyerek geri sayım ve hatırlatıcı bildirimleri kurabilirsiniz.',
                    actionLabel: 'Sınav Ekle',
                    onAction: () => _openExamDialog(),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 80),
                    itemCount: exams.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final exam = exams[index];
                      final course = state.courseById(exam.courseId);
                      return MinimalCard(
                        onTap: () => _openExamDialog(existing: exam),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color:
                                        course?.colorValue ?? KtuColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    course?.name ?? 'Ders',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: course?.colorValue ??
                                          KtuColors.primary,
                                    ),
                                  ),
                                ),
                                CountdownBadge(exam: exam),
                                PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'edit') {
                                      _openExamDialog(existing: exam);
                                    }
                                    if (v == 'delete') _confirmDelete(exam);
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
                                        style:
                                            TextStyle(color: KtuColors.danger),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${exam.examType.label} — ${exam.title}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    fmt.format(exam.examDate),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (exam.location.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Icon(
                                    Icons.location_on_outlined,
                                    size: 14,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    exam.location,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (exam.weight != null)
                                  _MetaPill(
                                    icon: Icons.percent_rounded,
                                    label: 'Ağırlık: %${exam.weight}',
                                  ),
                                if (exam.score != null)
                                  _MetaPill(
                                    icon: Icons.grade_outlined,
                                    label:
                                        'Not: ${exam.score!.toStringAsFixed(exam.score! % 1 == 0 ? 0 : 1)}',
                                    highlight: true,
                                  ),
                                if (exam.reminderDays.isNotEmpty)
                                  _MetaPill(
                                    icon: Icons.notifications_active_outlined,
                                    label: exam.reminderDays
                                        .map((d) => d == 0 ? 'Sınav günü' : '${d}g')
                                        .join(', '),
                                  ),
                              ],
                            ),
                            if (exam.notes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                exam.notes,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = highlight
        ? KtuColors.success.withOpacity(0.14)
        : (isDark ? KtuColors.surfaceDark : KtuColors.surfaceLight);
    final fg = highlight
        ? KtuColors.success
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamEditorDialog extends StatefulWidget {
  const _ExamEditorDialog({
    required this.courses,
    this.existing,
  });

  final List<Course> courses;
  final Exam? existing;

  @override
  State<_ExamEditorDialog> createState() => _ExamEditorDialogState();
}

class _ExamEditorDialogState extends State<_ExamEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _courseId;
  late ExamType _examType;
  late DateTime _date;
  late TimeOfDay _time;
  late Set<int> _reminders;

  late final TextEditingController _titleController;
  late final TextEditingController _locationController;
  late final TextEditingController _weightController;
  late final TextEditingController _scoreController;
  late final TextEditingController _notesController;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _courseId = e?.courseId ?? widget.courses.first.id;
    _examType = e?.examType ?? ExamType.vize;
    final initialDate = e?.examDate ??
        DateTime.now().add(const Duration(days: 7));
    _date = DateTime(initialDate.year, initialDate.month, initialDate.day);
    _time = e != null
        ? TimeOfDay(hour: e.examDate.hour, minute: e.examDate.minute)
        : const TimeOfDay(hour: 10, minute: 0);
    _reminders = Set<int>.from(e?.reminderDays ?? const <int>[7, 3, 1, 0]);

    _titleController = TextEditingController(
      text: e?.title ?? 'Ara Sınav (Vize)',
    );
    _locationController = TextEditingController(text: e?.location ?? '');
    _weightController = TextEditingController(
      text: e?.weight != null ? '${e!.weight}' : '',
    );
    _scoreController = TextEditingController(
      text: e?.score != null ? '${e!.score}' : '',
    );
    _notesController = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _weightController.dispose();
    _scoreController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2032),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final combined = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _time.hour,
      _time.minute,
    );
    final weight = int.tryParse(_weightController.text.trim());
    final score =
        double.tryParse(_scoreController.text.trim().replaceAll(',', '.'));
    final reminderList = _reminders.toList()..sort((a, b) => b.compareTo(a));

    final exam = Exam(
      id: widget.existing?.id ?? '',
      courseId: _courseId,
      examType: _examType,
      title: _titleController.text.trim(),
      examDate: combined,
      location: _locationController.text.trim(),
      weight: weight,
      score: score,
      notes: _notesController.text.trim(),
      reminderDays: reminderList,
    );
    Navigator.of(context).pop(exam);
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('d MMMM yyyy', 'tr_TR');
    return AlertDialog(
      title: Text(widget.existing == null ? 'Yeni Sınav' : 'Sınavı Düzenle'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: _courseId,
                  decoration: const InputDecoration(labelText: 'Ders *'),
                  items: widget.courses
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c.id,
                          child: Text(
                            c.code.isNotEmpty ? '${c.code} - ${c.name}' : c.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (id) {
                    if (id != null) setState(() => _courseId = id);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ExamType>(
                  value: _examType,
                  decoration: const InputDecoration(labelText: 'Sınav Türü'),
                  items: ExamType.values
                      .map(
                        (t) => DropdownMenuItem<ExamType>(
                          value: t,
                          child: Text(t.label),
                        ),
                      )
                      .toList(),
                  onChanged: (t) {
                    if (t == null) return;
                    setState(() {
                      _examType = t;
                      if (widget.existing == null) {
                        switch (t) {
                          case ExamType.vize:
                            _titleController.text = 'Ara Sınav (Vize)';
                            break;
                          case ExamType.finalExam:
                            _titleController.text = 'Yarıyıl Sonu (Final)';
                            break;
                          case ExamType.butunleme:
                            _titleController.text = 'Bütünleme Sınavı';
                            break;
                          case ExamType.quiz:
                            _titleController.text = 'Kısa Sınav (Quiz)';
                            break;
                          case ExamType.odev:
                            _titleController.text = 'Ödev Teslimi';
                            break;
                        }
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Başlık *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Başlık gerekli' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: Text(dateFmt.format(_date)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.access_time_rounded, size: 16),
                      label: Text(_time.format(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _locationController,
                  decoration: const InputDecoration(
                    labelText: 'Sınav Salonu / Konum',
                    hintText: 'Edebiyat Amfi 1',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _weightController,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Ağırlık (%)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _scoreController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration:
                            const InputDecoration(labelText: 'Alınan Not'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Hatırlatıcı Bildirimler',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    (7, '7 gün önce'),
                    (3, '3 gün önce'),
                    (1, '1 gün önce'),
                    (0, 'Sınav günü'),
                  ].map((item) {
                    final selected = _reminders.contains(item.$1);
                    return FilterChip(
                      label: Text(
                        item.$2,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: selected,
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _reminders.add(item.$1);
                          } else {
                            _reminders.remove(item.$1);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Kapsam / Sınav Notu',
                  ),
                ),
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
