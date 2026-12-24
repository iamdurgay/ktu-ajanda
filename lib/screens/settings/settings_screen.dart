import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/ktu_theme.dart';
import '../../models/exam.dart';
import '../../models/semester.dart';
import '../../services/notification_service.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _catalogUrlController;
  late final TextEditingController _scheduleSheetController;
  late final TextEditingController _examPageController;
  bool _fetchingCatalog = false;
  bool _syncingKtu = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _catalogUrlController = TextEditingController(
      text: state.catalogUrl == SupabaseConfig.defaultKtuCatalogUrl
          ? ''
          : state.catalogUrl,
    );
    _scheduleSheetController = TextEditingController(
      text: state.scheduleSheetUrl == SupabaseConfig.defaultKtuScheduleSheetUrl
          ? ''
          : state.scheduleSheetUrl,
    );
    _examPageController = TextEditingController(
      text: state.examPageUrl == SupabaseConfig.defaultKtuExamPageUrl
          ? ''
          : state.examPageUrl,
    );
  }

  @override
  void dispose() {
    _catalogUrlController.dispose();
    _scheduleSheetController.dispose();
    _examPageController.dispose();
    super.dispose();
  }

  Future<void> _syncBilgisayarSchedule() async {
    setState(() => _syncingKtu = true);
    try {
      final msg = await context.read<AppState>().syncFromKtuBilgisayar(
            scheduleUrl: _scheduleSheetController.text,
            examPageUrl: _examPageController.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _syncingKtu = false);
    }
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
    if (bytes == null || bytes.isEmpty) return;

    final msg = await context.read<AppState>().importExamsFromFile(
          bytes: bytes,
          fileName: file.name,
          examType: selectedType,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 5)),
    );
  }

  Future<void> _fetchCatalog() async {
    setState(() => _fetchingCatalog = true);
    try {
      final result = await context
          .read<AppState>()
          .syncFromKtuCatalog(_catalogUrlController.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _fetchingCatalog = false);
    }
  }

  Future<void> _openSemesterDialog({Semester? existing}) async {
    final saved = await showDialog<Semester>(
      context: context,
      builder: (_) => _SemesterDialog(existing: existing),
    );
    if (saved != null && mounted) {
      await context.read<AppState>().saveSemester(saved);
    }
  }

  Future<void> _sendTestNotification() async {
    final ok = await context.read<AppState>().sendTestNotification();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Test bildirimi gönderildi!'
              : NotificationService.instance.isSupported
                  ? 'Bildirim izni verilmedi. Cihaz ayarlarından izin verin.'
                  : 'Yerel bildirimler Android/iOS/macOS/Linux cihazlarda desteklenir.',
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final passwordController = TextEditingController();
    String? dialogError;
    bool deleting = false;

    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: const Text('Hesabımı Kalıcı Olarak Sil'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Bu işlem geri alınamaz. Tüm derslerin, sınav tarihlerin, '
                    'devamsızlık kayıtların, notların ve yüklediğin PDF/fotoğraf '
                    'dosyaların kalıcı olarak silinecek.',
                    style: TextStyle(fontSize: 13, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Onaylamak için mevcut şifreni gir',
                      prefixIcon: Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      dialogError!,
                      style: const TextStyle(
                        color: KtuColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: deleting ? null : () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: KtuColors.danger,
                ),
                onPressed: deleting
                    ? null
                    : () async {
                        final pwd = passwordController.text;
                        if (pwd.isEmpty) {
                          setLocal(() {
                            dialogError = 'Lütfen şifreni gir.';
                          });
                          return;
                        }
                        setLocal(() {
                          deleting = true;
                          dialogError = null;
                        });
                        final err = await context
                            .read<AppState>()
                            .deleteAccount(password: pwd);
                        if (!ctx.mounted) return;
                        if (err != null) {
                          setLocal(() {
                            deleting = false;
                            dialogError = err;
                          });
                        } else {
                          Navigator.pop(ctx, true);
                        }
                      },
                child: deleting
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Kalıcı Olarak Sil'),
              ),
            ],
          );
        },
      ),
    );

    passwordController.dispose();
    if (deleted == true && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hesabın ve tüm verilerin kalıcı olarak silindi.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final dateFmt = DateFormat('d MMM yyyy', 'tr_TR');

    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Hesap ve Bulut
          const SectionHeader(title: 'Hesap ve Senkronizasyon'),
          const SizedBox(height: 10),
          MinimalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      state.isCloudActive
                          ? Icons.cloud_done_outlined
                          : Icons.phonelink_outlined,
                      color: state.isCloudActive
                          ? KtuColors.success
                          : KtuColors.secondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.isCloudActive
                                ? (state.currentUser?.email ??
                                    'Bulut Hesabı Aktif')
                                : 'Yerel Demo Modu',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            state.isCloudActive
                                ? 'Telefon ve bilgisayar arasında otomatik Supabase senkronizasyonu aktif.'
                                : 'Veriler şu anda yalnızca bu cihazda tutuluyor. Bulut için Supabase anahtarlarını yapılandırın.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: state.busy ? null : () => state.refreshData(),
                      icon: const Icon(Icons.sync_rounded, size: 17),
                      label: const Text('Şimdi Eşitle'),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: KtuColors.danger,
                      ),
                      onPressed: () async {
                        await state.signOut();
                        if (context.mounted) Navigator.pop(context);
                      },
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: Text(
                        state.isDemoMode ? 'Demo Modundan Çık' : 'Çıkış Yap',
                      ),
                    ),
                    if (state.isCloudActive)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: KtuColors.danger,
                          side: const BorderSide(color: KtuColors.danger),
                        ),
                        onPressed: state.busy ? null : _confirmDeleteAccount,
                        icon: const Icon(Icons.delete_forever_outlined, size: 18),
                        label: const Text('Hesabımı Sil'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Ders & Sınav Programı
          const SectionHeader(
            title: 'Ders & Sınav Programı',
            subtitle: 'Otomatik program çekme ve PDF / CSV aktarma',
          ),
          const SizedBox(height: 10),
          MinimalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int?>(
                  value: state.selectedGrade,
                  decoration: const InputDecoration(
                    labelText: 'Aktif Sınıf Filtresi',
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                  items: const [
                    DropdownMenuItem<int?>(value: 1, child: Text('1. Sınıf')),
                    DropdownMenuItem<int?>(value: 2, child: Text('2. Sınıf')),
                    DropdownMenuItem<int?>(value: 3, child: Text('3. Sınıf')),
                    DropdownMenuItem<int?>(value: 4, child: Text('4. Sınıf')),
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Tüm Sınıflar'),
                    ),
                  ],
                  onChanged: (val) => state.setSelectedGrade(val),
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 10),
                  title: const Text(
                    'Özel Kaynak Bağlantıları (İsteğe Bağlı)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  children: [
                    TextField(
                      controller: _scheduleSheetController,
                      decoration: const InputDecoration(
                        labelText: 'Özel Ders Programı Bağlantısı',
                        hintText: 'Varsayılan kaynak kullanılır',
                        prefixIcon: Icon(Icons.table_chart_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _examPageController,
                      decoration: const InputDecoration(
                        labelText: 'Özel Sınav Takvimi Bağlantısı',
                        hintText: 'Varsayılan kaynak kullanılır',
                        prefixIcon: Icon(Icons.event_note_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FilledButton.icon(
                  onPressed: _syncingKtu ? null : _syncBilgisayarSchedule,
                  icon: _syncingKtu
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.cloud_download_outlined, size: 18),
                  label: const Text('Ders & Sınav Programını Canlı Çek'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: state.busy ? null : _importExamFile,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('Yerel PDF / CSV Sınav Takvimi Aktar'),
                ),
                if (state.lastSyncMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: KtuColors.secondary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      state.lastSyncMessage!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Akademik Takvim ve Dönemler
          SectionHeader(
            title: 'Akademik Takvim ve Dönemler',
            subtitle: 'Güz ve Bahar yarıyıl tarihleri',
            trailing: TextButton.icon(
              onPressed: () => _openSemesterDialog(),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Dönem Ekle'),
            ),
          ),
          const SizedBox(height: 10),
          MinimalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 10),
                  title: const Text(
                    'Özel Kaynak Bağlantısı (İsteğe Bağlı)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  children: [
                    TextField(
                      controller: _catalogUrlController,
                      decoration: const InputDecoration(
                        labelText: 'Özel Akademik Takvim Bağlantısı',
                        hintText: 'Varsayılan kaynak kullanılır',
                        prefixIcon: Icon(Icons.link_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: _fetchingCatalog ? null : _fetchCatalog,
                  icon: _fetchingCatalog
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Akademik Takvimi Güncelle'),
                ),
                if (state.lastCatalogMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: KtuColors.secondary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      state.lastCatalogMessage!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                const Divider(),
                ...state.semesters.map((sem) {
                  final isActive = sem.id == state.activeSemester?.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Radio<String>(
                      value: sem.id,
                      groupValue: state.activeSemester?.id,
                      onChanged: (id) {
                        if (id != null) state.selectSemester(id);
                      },
                    ),
                    title: Text(
                      sem.name,
                      style: TextStyle(
                        fontWeight:
                            isActive ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      '${dateFmt.format(sem.startDate)} – ${dateFmt.format(sem.endDate)} (${sem.totalWeeks} hafta)',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Düzenle',
                          onPressed: () => _openSemesterDialog(existing: sem),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        if (state.semesters.length > 1)
                          IconButton(
                            tooltip: 'Sil',
                            onPressed: () => state.deleteSemester(sem.id),
                            icon: const Icon(Icons.delete_outline, size: 18),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Bildirimler
          const SectionHeader(title: 'Sınav Hatırlatıcı Bildirimleri'),
          const SizedBox(height: 10),
          MinimalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: state.notificationsEnabled,
                  onChanged: (val) => state.setNotificationsEnabled(val),
                  title: const Text('Yerel Sınav Hatırlatıcıları'),
                  subtitle: Text(
                    NotificationService.instance.isSupported
                        ? 'Sınavlardan 7, 3, 1 gün önce ve sınav günü bildirim gönderir.'
                        : 'Bildirimler telefon (Android/iOS) uygulamanızda otomatik çalışır.',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _sendTestNotification,
                  icon: const Icon(Icons.notifications_outlined, size: 18),
                  label: const Text('Test Bildirimi Gönder'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Görünüm
          const SectionHeader(title: 'Görünüm'),
          const SizedBox(height: 10),
          MinimalCard(
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text('Açık'),
                  icon: Icon(Icons.light_mode_outlined, size: 17),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text('Koyu'),
                  icon: Icon(Icons.dark_mode_outlined, size: 17),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text('Sistem'),
                  icon: Icon(Icons.brightness_auto_outlined, size: 17),
                ),
              ],
              selected: <ThemeMode>{state.themeMode},
              onSelectionChanged: (s) => state.setThemeMode(s.first),
            ),
          ),
        ],
      ),
    );
  }
}

class _SemesterDialog extends StatefulWidget {
  const _SemesterDialog({this.existing});

  final Semester? existing;

  @override
  State<_SemesterDialog> createState() => _SemesterDialogState();
}

class _SemesterDialogState extends State<_SemesterDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _yearController;
  late TermType _term;
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(
      text: e?.name ?? '2026-2027 Güz Yarıyılı',
    );
    _yearController = TextEditingController(
      text: e?.academicYear ?? '2026-2027',
    );
    _term = e?.term ?? TermType.guz;
    _start = e?.startDate ?? DateTime(2026, 9, 21);
    _end = e?.endDate ?? DateTime(2027, 1, 22);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end.isBefore(_start) ? _start : _end,
      firstDate: _start,
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) setState(() => _end = picked);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy', 'tr_TR');
    return AlertDialog(
      title: Text(widget.existing == null ? 'Dönem Ekle' : 'Dönemi Düzenle'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Dönem Adı *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Gerekli' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _yearController,
                      decoration:
                          const InputDecoration(labelText: 'Akademik Yıl'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<TermType>(
                      value: _term,
                      decoration: const InputDecoration(labelText: 'Yarıyıl'),
                      items: TermType.values
                          .map(
                            (t) => DropdownMenuItem<TermType>(
                              value: t,
                              child: Text(t.label),
                            ),
                          )
                          .toList(),
                      onChanged: (t) {
                        if (t != null) setState(() => _term = t);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _pickStart,
                      child: Text('Baş: ${fmt.format(_start)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _pickEnd,
                      child: Text('Bit: ${fmt.format(_end)}'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              Semester(
                id: widget.existing?.id ?? '',
                name: _nameController.text.trim(),
                academicYear: _yearController.text.trim(),
                term: _term,
                startDate: _start,
                endDate: _end,
                isActive: widget.existing?.isActive ?? false,
                sourceUrl: widget.existing?.sourceUrl,
              ),
            );
          },
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
