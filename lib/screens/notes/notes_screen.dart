import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/ktu_theme.dart';
import '../../models/course_note.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';
import 'note_editor_screen.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _searchController = TextEditingController();
  String? _selectedCourseId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openEditor({CourseNote? note}) async {
    final state = context.read<AppState>();
    if (state.activeCourses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not oluşturmak için önce en az bir ders eklemelisiniz.'),
        ),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorScreen(
          initialNote: note,
          defaultCourseId: _selectedCourseId ?? state.activeCourses.first.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final fmt = DateFormat('d MMM yyyy • HH:mm', 'tr_TR');

    final notes = state.activeNotes.where((n) {
      if (_selectedCourseId != null && n.courseId != _selectedCourseId) {
        return false;
      }
      if (query.isNotEmpty) {
        final inTitle = n.title.toLowerCase().contains(query);
        final inContent = n.content.toLowerCase().contains(query);
        final courseName =
            (state.courseById(n.courseId)?.name ?? '').toLowerCase();
        return inTitle || inContent || courseName.contains(query);
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Notlarda veya ders adında ara...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          isDense: true,
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: () => _openEditor(),
                      icon: const Icon(Icons.note_add_outlined, size: 18),
                      label: const Text('Yeni Not'),
                    ),
                  ],
                ),
                if (state.activeCourses.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        ChoiceChip(
                          label: const Text('Tüm Dersler'),
                          selected: _selectedCourseId == null,
                          onSelected: (_) =>
                              setState(() => _selectedCourseId = null),
                        ),
                        const SizedBox(width: 8),
                        ...state.activeCourses.map((c) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                c.code.isNotEmpty ? c.code : c.name,
                              ),
                              selected: _selectedCourseId == c.id,
                              onSelected: (_) =>
                                  setState(() => _selectedCourseId = c.id),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: notes.isEmpty
                ? EmptyStateView(
                    icon: Icons.description_outlined,
                    title: 'Ders notu bulunamadı',
                    message:
                        'Ders özetlerinizi yazın, PDF slaytları ve tahta fotoğraflarını tek not içinde bulutta saklayın.',
                    actionLabel: 'İlk Notu Oluştur',
                    onAction: () => _openEditor(),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 80),
                    itemCount: notes.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final note = notes[index];
                      final course = state.courseById(note.courseId);
                      return MinimalCard(
                        onTap: () => _openEditor(note: note),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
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
                                if (note.isPinned)
                                  const Icon(
                                    Icons.push_pin_rounded,
                                    size: 16,
                                    color: KtuColors.secondary,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              note.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (note.content.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                note.content,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  height: 1.45,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (note.pdfCount > 0) ...[
                                  _AttachmentCountBadge(
                                    icon: Icons.picture_as_pdf_outlined,
                                    label: '${note.pdfCount} PDF',
                                    color: KtuColors.danger,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (note.imageCount > 0) ...[
                                  _AttachmentCountBadge(
                                    icon: Icons.image_outlined,
                                    label: '${note.imageCount} Fotoğraf',
                                    color: KtuColors.secondary,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                const Spacer(),
                                Text(
                                  fmt.format(note.updatedAt),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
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

class _AttachmentCountBadge extends StatelessWidget {
  const _AttachmentCountBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
