import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/ktu_theme.dart';
import '../../models/course_note.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    this.initialNote,
    required this.defaultCourseId,
  });

  final CourseNote? initialNote;
  final String defaultCourseId;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _imagePicker = ImagePicker();
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;

  late String _courseId;
  late bool _isPinned;
  String? _savedNoteId;
  bool _saving = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    final n = widget.initialNote;
    _savedNoteId = n?.id;
    _courseId = n?.courseId ?? widget.defaultCourseId;
    _isPinned = n?.isPinned ?? false;
    _titleController = TextEditingController(text: n?.title ?? '');
    _contentController = TextEditingController(text: n?.content ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  CourseNote? _currentNoteFromState(AppState state) {
    if (_savedNoteId == null) return null;
    for (final n in state.notes) {
      if (n.id == _savedNoteId) return n;
    }
    return null;
  }

  Future<String?> _ensureSaved({bool silent = false}) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lütfen not başlığı girin.')),
        );
      }
      return null;
    }

    setState(() => _saving = true);
    try {
      final state = context.read<AppState>();
      final now = DateTime.now();
      final existing = _currentNoteFromState(state);
      final toSave = CourseNote(
        id: _savedNoteId ?? '',
        courseId: _courseId,
        title: title,
        content: _contentController.text.trim(),
        isPinned: _isPinned,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        attachments: existing?.attachments ?? const [],
      );
      final saved = await state.saveNote(toSave);
      _savedNoteId = saved.id;
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Not kaydedildi.')),
        );
      }
      return saved.id;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickPdf() async {
    if (_titleController.text.trim().isEmpty) {
      _titleController.text = 'Yeni PDF Notu';
    }
    final noteId = await _ensureSaved(silent: true);
    if (noteId == null || !mounted) return;

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['pdf'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF dosyası okunamadı. Lütfen tekrar deneyin.'),
          ),
        );
      }
      return;
    }

    await _uploadBytes(
      noteId: noteId,
      fileName: file.name,
      bytes: bytes,
      type: AttachmentType.pdf,
      mimeType: 'application/pdf',
    );
  }

  Future<void> _pickPhoto() async {
    if (_titleController.text.trim().isEmpty) {
      _titleController.text = 'Yeni Fotoğraflı Not';
    }
    final noteId = await _ensureSaved(silent: true);
    if (noteId == null || !mounted) return;

    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    if (isMobile) {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Kamera ile Çek'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Galeriden Seç'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null) return;

      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1920,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final name = picked.name.isNotEmpty
          ? picked.name
          : 'foto_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final mime = _guessImageMime(name);
      await _uploadBytes(
        noteId: noteId,
        fileName: name,
        bytes: bytes,
        type: AttachmentType.image,
        mimeType: mime,
      );
      return;
    }

    // Masaüstü ve Web için FilePicker ile görsel seçimi
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
    await _uploadBytes(
      noteId: noteId,
      fileName: file.name,
      bytes: bytes,
      type: AttachmentType.image,
      mimeType: _guessImageMime(file.name),
    );
  }

  Future<void> _uploadBytes({
    required String noteId,
    required String fileName,
    required Uint8List bytes,
    required AttachmentType type,
    required String mimeType,
  }) async {
    setState(() => _uploading = true);
    try {
      await context.read<AppState>().uploadAttachment(
            noteId: noteId,
            fileName: fileName,
            bytes: bytes,
            fileType: type,
            mimeType: mimeType,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$fileName eklendi.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dosya yüklenemedi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  String _guessImageMime(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  Future<void> _openAttachment(NoteAttachment attachment) async {
    if (attachment.fileType == AttachmentType.image) {
      Widget? imageWidget;
      if (attachment.signedUrl != null && attachment.signedUrl!.isNotEmpty) {
        imageWidget = Image.network(attachment.signedUrl!);
      } else if (attachment.localBytesBase64 != null &&
          attachment.localBytesBase64!.isNotEmpty) {
        imageWidget = Image.memory(base64Decode(attachment.localBytesBase64!));
      }

      if (imageWidget != null) {
        final previewWidget = imageWidget;
        await showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            insetPadding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  title: Text(
                    attachment.fileName,
                    overflow: TextOverflow.ellipsis,
                  ),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Flexible(
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: previewWidget,
                  ),
                ),
              ],
            ),
          ),
        );
        return;
      }
    }

    if (attachment.signedUrl != null && attachment.signedUrl!.isNotEmpty) {
      final uri = Uri.parse(attachment.signedUrl!);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Yerel demo modunda PDF dosyaları yalnızca kayıt bilgisi olarak saklanır. '
            'Tüm cihazlarda açmak için Supabase bulut bağlantısını etkinleştirin.',
          ),
        ),
      );
    }
  }

  Future<void> _deleteNote() async {
    if (_savedNoteId == null) {
      Navigator.pop(context);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Notu Sil'),
        content: const Text(
          'Bu notu ve bağlı tüm PDF/fotoğraf eklerini silmek istiyor musunuz?',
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
      await context.read<AppState>().deleteNote(_savedNoteId!);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final currentNote = _currentNoteFromState(state);
    final attachments = currentNote?.attachments ?? const <NoteAttachment>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_savedNoteId == null ? 'Yeni Ders Notu' : 'Notu Düzenle'),
        actions: [
          IconButton(
            tooltip: _isPinned ? 'Sabitlemeyi kaldır' : 'Üste sabitle',
            onPressed: () => setState(() => _isPinned = !_isPinned),
            icon: Icon(
              _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: _isPinned ? KtuColors.secondary : null,
            ),
          ),
          if (_savedNoteId != null)
            IconButton(
              tooltip: 'Notu Sil',
              onPressed: _deleteNote,
              icon: const Icon(Icons.delete_outline, color: KtuColors.danger),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : () => _ensureSaved(),
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Kaydet'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<String>(
            value: state.activeCourses.any((c) => c.id == _courseId)
                ? _courseId
                : (state.activeCourses.isNotEmpty
                    ? state.activeCourses.first.id
                    : null),
            decoration: const InputDecoration(labelText: 'Ders'),
            items: state.activeCourses
                .map(
                  (c) => DropdownMenuItem<String>(
                    value: c.id,
                    child: Text(
                      c.code.isNotEmpty ? '${c.code} - ${c.name}' : c.name,
                    ),
                  ),
                )
                .toList(),
            onChanged: (id) {
              if (id != null) setState(() => _courseId = id);
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _titleController,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            decoration: const InputDecoration(
              labelText: 'Not Başlığı',
              hintText: 'Örn. 4. Hafta – Ses Olayları Özeti',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _contentController,
            minLines: 8,
            maxLines: 20,
            decoration: const InputDecoration(
              labelText: 'Not İçeriği',
              hintText: 'Ders özetlerinizi, önemli noktaları buraya yazın...',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'PDF ve Fotoğraf Ekleri',
            subtitle: state.isCloudActive
                ? 'Supabase bulut depolamada tüm cihazlarınızla senkronize edilir.'
                : 'Yerel demo modu aktif; bulut senkronizasyonu için Supabase bağlayın.',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _uploading ? null : _pickPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('PDF Ekle'),
              ),
              OutlinedButton.icon(
                onPressed: _uploading ? null : _pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text('Fotoğraf Ekle'),
              ),
              if (_uploading)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Yükleniyor...'),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (attachments.isEmpty)
            MinimalCard(
              padding: const EdgeInsets.all(18),
              child: Text(
                'Henüz dosya eklenmemiş. PDF ders slaytı veya tahta fotoğrafı ekleyebilirsiniz.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...attachments.map((att) {
              final isImage = att.fileType == AttachmentType.image;
              Widget leading;
              if (isImage &&
                  att.signedUrl != null &&
                  att.signedUrl!.isNotEmpty) {
                leading = ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    att.signedUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.image_outlined, size: 28),
                  ),
                );
              } else if (isImage &&
                  att.localBytesBase64 != null &&
                  att.localBytesBase64!.isNotEmpty) {
                leading = ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    base64Decode(att.localBytesBase64!),
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                );
              } else {
                leading = Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: (isImage ? KtuColors.secondary : KtuColors.danger)
                        .withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isImage
                        ? Icons.image_outlined
                        : Icons.picture_as_pdf_outlined,
                    color: isImage ? KtuColors.secondary : KtuColors.danger,
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: MinimalCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  onTap: () => _openAttachment(att),
                  child: Row(
                    children: [
                      leading,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              att.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${isImage ? 'Fotoğraf' : 'PDF'} • ${att.formattedSize}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Eki sil',
                        onPressed: () =>
                            context.read<AppState>().deleteAttachment(att),
                        icon: const Icon(Icons.close, size: 19),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
