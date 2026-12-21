class SupabaseConfig {
  const SupabaseConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://qeuglzpvdeqlwiuqeefu.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFldWdsenB2ZGVxbHdpdXFlZWZ1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc4NzY0MTMsImV4cCI6MjExMzQ1MjQxM30.brelXxQdHf-jo9dLWBNGMvWK4Kla7P5XMOoP5YACMDk',
  );

  static bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static const String storageBucket = 'note-attachments';

  static const String defaultKtuCatalogUrl =
      'https://katalog.ktu.edu.tr/program/9?sekme=genel-bilgi';

  static const String defaultDepartment = 'Türk Dili ve Edebiyatı';
}
