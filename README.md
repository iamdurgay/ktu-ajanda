# KTÜ Ajanda

Karadeniz Teknik Üniversitesi (KTÜ) öğrencileri için minimalist **KTÜ Mavisi** tasarımlı, telefon ve bilgisayarda ayrı derlenen (Flutter) kişisel akademik ajanda uygulaması.

## Özellikler
- **Ders Takibi ve Haftalık Program:** Ders kodu, öğretim üyesi, derslik, kredi, haftalık ders saatleri ve renk etiketleri.
- **Vize / Final / Bütünleme Geri Sayımı:** Her derse manuel sınav, quiz ve ödev ekleme; ağırlık (%) ve alınan not girişi; canlı gün geri sayımı.
- **Devamsızlık Takibi:** KTÜ standart **%30 teorik / %20 uygulama** sınır hesaplayıcı, hızlı `+1 / +2 saat` ekleme, tarihli kayıt geçmişi ve uyarı rozetleri.
- **Sınav Hatırlatıcı Bildirimleri:** Sınavlardan **7, 3, 1 gün önce ve sınav günü** yerel bildirim (Android/iOS/macOS/Linux).
- **Ders Notları + PDF & Fotoğraf Desteği:** Ders bazlı notlar, sabitleme, arama, **PDF slayt** ve **kamera/galeri fotoğrafı** yükleme (Supabase Storage ile tüm cihazlarda senkronize).
- **KTÜ Katalog ve Akademik Takvim Entegrasyonu:** Ayarlar bölümünden `https://katalog.ktu.edu.tr/program/9?sekme=genel-bilgi` adresinden dönem tarihlerini çekme ve güncelleme. (Sunucuya erişilemediğinde KTÜ **2026-2027** Güz/Bahar varsayılan tarihleri otomatik yüklenir.)
- **Hesap Girişi ve Bulut Senkronizasyonu:** Supabase Auth + PostgreSQL + RLS + özel Storage bucket. Anahtar girilmeden önce **Yerel Demo Modu** ile hemen denenebilir.

> **Not:** `https://katalog.ktu.edu.tr/program/9?sekme=genel-bilgi` bağlantısı geliştirme ortamında sunucu protokol hatası (`ERR_HTTP2_PROTOCOL_ERROR`) nedeniyle açılamadığından, uygulama içine hem canlı katalog çekme servisi hem de düzenlenebilir KTÜ 2026-2027 Güz (21 Eylül 2026 – 22 Ocak 2027) ve Bahar (8 Şubat 2027 – 4 Haziran 2027) varsayılan tarihleri eklenmiştir.

---

## 1) Supabase Bulut Kurulumu (2 Dakika)

1. [supabase.com](https://supabase.com) üzerinden ücretsiz bir proje oluşturun.
2. Sol menüden **SQL Editor → New query** açın ve [`supabase/schema.sql`](supabase/schema.sql) dosyasının tamamını yapıştırıp **Run** deyin.
   - Tüm tablolar (`profiles`, `semesters`, `courses`, `course_schedules`, `exams`, `attendance_logs`, `course_notes`, `note_attachments`), kullanıcı bazlı **RLS güvenlik politikaları** ve `note-attachments` depolama kovası tek seferde oluşturulur.
3. **Project Settings → API** bölümünden iki değeri kopyalayın:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`

---

## 2) Bilgisayara Flutter Kurmadan Android APK + Windows EXE + Web Üretme (GitHub Actions)

Bu projede hazır derleme hattı bulunur: [`.github/workflows/build-release.yml`](.github/workflows/build-release.yml).

1. Projeyi GitHub'da yeni bir depoya yükleyin.
2. Depo ayarlarında **Settings → Secrets and variables → Actions** kısmına `SUPABASE_URL` ve `SUPABASE_ANON_KEY` gizli değişkenlerini ekleyin.
   *(Eklemeyi atlayıp doğrudan Demo Modu ile de derleyebilirsiniz.)*
3. **Actions → KTÜ Ajanda Derleme ve Yayın → Run workflow** butonuna basın.
4. İşlem bitince **Artifacts** bölümünden hazır paketleri indirin:
   - **`ktu-ajanda-android.apk`** → Telefonunuza indirip doğrudan kurun.
   - **`ktu-ajanda-windows.zip`** → Bilgisayarınızda klasöre çıkarıp `.exe` dosyasını çalıştırın.
   - **`ktu-ajanda-web.zip`** → Vercel / Netlify'a yükleyerek iPhone veya tarayıcıdan PWA olarak kullanın.

Sürüm etiketi (`git tag v1.0.0 && git push origin v1.0.0`) attığınızda üç dosya otomatik olarak **GitHub Releases** sayfasında yayınlanır.

---

## 3) Yerel Bilgisayarda Çalıştırma ve Derleme

Flutter SDK kuruluysa proje klasöründe şu komutları sırayla çalıştırın:

```powershell
# 1. Platform runner dosyalarını özel ayarları koruyarak oluştur
.\scripts\init_platforms.ps1

# 2. Android Release APK
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://PROJE-ID.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=ANAHTAR

# 3. Windows Masaüstü Uygulaması
flutter build windows --release `
  --dart-define=SUPABASE_URL=https://PROJE-ID.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=ANAHTAR

# 4. Web / PWA (Vercel için hazır vercel.json dahil)
flutter build web --release `
  --dart-define=SUPABASE_URL=https://PROJE-ID.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=ANAHTAR
```

## 4) Telefonunuzda Hızlı Kullanım (Web / PWA)
`flutter build web --release` çıktısını veya `ktu-ajanda-web.zip` içeriğini Vercel / Netlify'a yükledikten sonra telefonunuzun tarayıcısından açıp **"Ana Ekrana Ekle"** seçeneğiyle uygulama gibi kullanabilirsiniz.
