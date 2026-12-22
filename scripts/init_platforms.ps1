# KTÜ Ajanda - Flutter Platform Dosyalarını Güvenli Hazırlama Betiği
# Kullanım: PowerShell içinde proje kök dizininden:
#   .\scripts\init_platforms.ps1

$ErrorActionPreference = "Stop"

Write-Host "==> Özelleştirilmiş dosyalar yedekleniyor..." -ForegroundColor Cyan
$backupDir = Join-Path $env:TEMP ("ktu_ajanda_backup_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$customFiles = @(
    "android\app\src\main\AndroidManifest.xml",
    "android\app\proguard-rules.pro",
    "ios\Runner\Info.plist",
    "web\manifest.json",
    "web\index.html"
)

foreach ($rel in $customFiles) {
    if (Test-Path $rel) {
        $dest = Join-Path $backupDir $rel
        New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
        Copy-Item $rel $dest -Force
    }
}

Write-Host "==> Flutter platform klasörleri oluşturuluyor (android, ios, windows, web)..." -ForegroundColor Cyan
flutter create --platforms=android,ios,windows,web --org com.universiteajandam --project-name universite_ajandam .
Remove-Item -Path "test\widget_test.dart" -ErrorAction SilentlyContinue

Write-Host "==> Özelleştirilmiş dosyalar geri yükleniyor..." -ForegroundColor Cyan
foreach ($rel in $customFiles) {
    $src = Join-Path $backupDir $rel
    if (Test-Path $src) {
        New-Item -ItemType Directory -Path (Split-Path $rel -Parent) -Force | Out-Null
        Copy-Item $src $rel -Force
    }
}
Remove-Item $backupDir -Recurse -Force -ErrorAction SilentlyContinue

# Android Gradle desugaring (flutter_local_notifications için zorunlu)
$gradleKts = "android\app\build.gradle.kts"
$gradleGroovy = "android\app\build.gradle"

if (Test-Path $gradleKts) {
    Write-Host "==> Android Gradle (Kotlin DSL) desugaring ve ProGuard ayarı ekleniyor..." -ForegroundColor Cyan
    $content = Get-Content $gradleKts -Raw
    if ($content -notmatch "isCoreLibraryDesugaringEnabled") {
        $content = $content -replace "compileOptions\s*\{", "compileOptions {`n        isCoreLibraryDesugaringEnabled = true"
        $content = $content + "`ndependencies {`n    coreLibraryDesugaring(`"com.android.tools:desugar_jdk_libs:2.1.4`")`n}`n"
        $content = $content -replace "minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23"
    }
    if ($content -notmatch "proguard-rules\.pro") {
        $content = [regex]::Replace($content, '(getByName\("release"\)|release)\s*\{', '$1 {' + "`n            proguardFiles(getDefaultProguardFile(`"proguard-android-optimize.txt`"), `"proguard-rules.pro`")", 1)
    }
    Set-Content -Path $gradleKts -Value $content -Encoding UTF8
} elseif (Test-Path $gradleGroovy) {
    Write-Host "==> Android Gradle (Groovy) desugaring ve ProGuard ayarı ekleniyor..." -ForegroundColor Cyan
    $content = Get-Content $gradleGroovy -Raw
    if ($content -notmatch "coreLibraryDesugaringEnabled") {
        $content = $content -replace "compileOptions\s*\{", "compileOptions {`n        coreLibraryDesugaringEnabled true"
        $content = $content + "`ndependencies {`n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'`n}`n"
        $content = $content -replace "minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23"
        $content = $content -replace "minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 23"
    }
    if ($content -notmatch "proguard-rules\.pro") {
        $content = [regex]::Replace($content, 'release\s*\{', "release {`n            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'", 1)
    }
    Set-Content -Path $gradleGroovy -Value $content -Encoding UTF8
}

Write-Host "==> Paketler indiriliyor ve uygulama simgeleri üretiliyor..." -ForegroundColor Cyan
flutter pub get
dart run flutter_launcher_icons

Write-Host "`nHazır! Artık şu komutlarla derleyebilirsiniz:" -ForegroundColor Green
Write-Host "  flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=..."
Write-Host "  flutter build windows --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=..."
Write-Host "  flutter build web --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=..."
