# DueDay

Abonelikleri (Netflix, Spotify vb.) ve varlıkları (ürünler, garanti bitiş tarihleri) takip eden, yaklaşan ödeme ve son tarihler için bildirim gönderen bir uygulama.

Proje iki parçadan oluşur:

| Parça | Konum | Teknoloji |
|---|---|---|
| Mobil / masaüstü uygulama | `lib/` | Flutter, Riverpod, Isar (yerel veritabanı), Dio |
| Backend API | `backend/` | Python, FastAPI, SQLAlchemy, PostgreSQL, JWT |

Uygulama verileri önce cihazda (Isar) tutar; giriş yapıldığında backend ile senkronize eder.

---

## Gereksinimler

| Araç | Sürüm | Ne için |
|---|---|---|
| [Flutter SDK](https://docs.flutter.dev/get-started/install) | 3.44+ (Dart 3.10.7+) | Uygulamayı derlemek ve çalıştırmak |
| [Python](https://www.python.org/downloads/) | 3.11+ (3.14 ile test edildi) | Backend |
| [PostgreSQL](https://www.postgresql.org/download/) | 14+ | Backend veritabanı |
| [Git](https://git-scm.com/downloads) | herhangi | Projeyi indirmek |
| Android Studio | güncel | Android SDK, emülatör ve JDK 17 |
| Xcode (yalnızca macOS) | güncel | iOS ve macOS derlemeleri |
| Visual Studio 2022 "Desktop development with C++" (yalnızca Windows) | güncel | Windows masaüstü derlemesi |

> Tüm araçların doğru kurulduğunu `flutter doctor` komutuyla kontrol edebilirsiniz.

---

## 1. Projeyi indirin

```bash
git clone https://github.com/yasinulky/DueDay.git
cd DueDay
```

---

## 2. Araçları kurun

### macOS

[Homebrew](https://brew.sh) kullanarak:

```bash
# Flutter, Python ve PostgreSQL
brew install --cask flutter
brew install python@3.12 postgresql@16

# PostgreSQL'i arka planda başlat
brew services start postgresql@16

# iOS için CocoaPods
brew install cocoapods
```

Ardından:

1. App Store'dan **Xcode**'u kurun, sonra:
   ```bash
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch
   ```
2. Android için **Android Studio**'yu kurun ve içinden *SDK Manager* ile Android SDK + Command-line Tools'u yükleyin.
3. Lisansları kabul edin: `flutter doctor --android-licenses`
4. Kontrol: `flutter doctor`

### Windows

1. **Flutter:** [Flutter Windows kurulum rehberindeki](https://docs.flutter.dev/get-started/install/windows) zip'i indirin, örneğin `C:\src\flutter` klasörüne çıkarın ve `C:\src\flutter\bin` yolunu **PATH** ortam değişkenine ekleyin.
2. **Python:** [python.org](https://www.python.org/downloads/windows/) üzerinden kurun. Kurulumda **"Add python.exe to PATH"** kutusunu işaretleyin.
3. **PostgreSQL:** [EDB yükleyicisi](https://www.postgresql.org/download/windows/) ile kurun. Kurulumda `postgres` kullanıcısı için belirlediğiniz şifreyi not edin; `.env` dosyasında gerekecek. Servis otomatik başlar.
4. **Android Studio:** kurun ve *SDK Manager* ile Android SDK + Command-line Tools'u yükleyin.
5. **Windows masaüstü için (isteğe bağlı):** Visual Studio 2022'yi **"Desktop development with C++"** iş yüküyle kurun.
6. Lisansları kabul edin: `flutter doctor --android-licenses`
7. Kontrol: `flutter doctor`

> Alternatif olarak paket yöneticisiyle: `winget install Python.Python.3.12 PostgreSQL.PostgreSQL.16 Git.Git Google.AndroidStudio`

---

## 3. Veritabanını oluşturun

PostgreSQL'de `dueday_db` adında boş bir veritabanı oluşturun. Tablolar backend ilk çalıştığında otomatik oluşturulur.

**macOS:**

```bash
createdb dueday_db
```

> Homebrew kurulumunda varsayılan kullanıcı, macOS kullanıcı adınızdır ve şifresi yoktur. Bu durumda `DATABASE_URL` şöyle olur: `postgresql://KULLANICI_ADINIZ@localhost:5432/dueday_db`

**Windows** (PowerShell):

```powershell
& "C:\Program Files\PostgreSQL\16\bin\createdb.exe" -U postgres dueday_db
```

> Sürüm numarası (`16`) kurduğunuz sürüme göre farklı olabilir. Alternatif olarak pgAdmin üzerinden *Databases → Create → Database* ile de oluşturabilirsiniz.

---

## 4. Backend'i kurun ve çalıştırın

### macOS

```bash
cd backend

# Sanal ortam oluştur ve etkinleştir
python3 -m venv venv
source venv/bin/activate

# Bağımlılıkları kur
pip install -r requirements.txt

# Ortam değişkenleri dosyasını oluştur
cp .env.example .env
```

### Windows (PowerShell)

```powershell
cd backend

# Sanal ortam oluştur ve etkinleştir
python -m venv venv
.\venv\Scripts\Activate.ps1

# Bağımlılıkları kur
pip install -r requirements.txt

# Ortam değişkenleri dosyasını oluştur
Copy-Item .env.example .env
```

> PowerShell `Activate.ps1` çalıştırmayı engellerse bir kez şunu çalıştırın:
> `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`

### `.env` dosyasını düzenleyin

`backend/.env` dosyasını açıp kendi değerlerinizi girin:

```env
DATABASE_URL=postgresql://postgres:POSTGRES_SIFRENIZ@localhost:5432/dueday_db
APP_ENV=development
APP_TITLE=DueDay API
APP_VERSION=1.0.0
SECRET_KEY=uzun_rastgele_bir_deger
ACCESS_TOKEN_EXPIRE_MINUTES=60
```

`SECRET_KEY` için rastgele bir değer üretmek:

```bash
python -c "import secrets; print(secrets.token_hex(32))"
```

> `.env` dosyası `.gitignore`'dadır ve GitHub'a gönderilmez. Gerçek şifreleri sadece bu dosyaya yazın.

### Sunucuyu başlatın

`backend` klasöründe ve sanal ortam etkinken (her iki sistemde aynı):

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Çalıştığını kontrol etmek için tarayıcıda açın:

- Swagger arayüzü: http://localhost:8000/docs
- ReDoc: http://localhost:8000/redoc

### (Var olan bir veritabanı için) Migration

Daha önce oluşturulmuş bir veritabanını güncelliyorsanız, senkronizasyonun ihtiyaç duyduğu unique constraint'leri eklemek için bir kez çalıştırın:

```bash
python -m app.migrations.add_unique_constraints
```

Yeni kurulumda bu adım gerekmez.

---

## 5. Flutter uygulamasını kurun ve çalıştırın

Proje kök klasöründe (`DueDay/`):

```bash
# Paketleri indir
flutter pub get

# Isar / Riverpod için üretilen kodu oluştur
# (.g.dart dosyaları repoda var; model dosyalarını değiştirdiyseniz tekrar çalıştırın)
dart run build_runner build --delete-conflicting-outputs
```

Bağlı cihazları / emülatörleri listeleyin ve çalıştırın:

```bash
flutter devices
flutter run                 # tek cihaz varsa
flutter run -d <cihaz_id>   # belirli bir cihazda
```

### Hangi sistemde hangi hedef çalışır

| Hedef | macOS | Windows | Örnek komut |
|---|:---:|:---:|---|
| Android emülatör / telefon | ✅ | ✅ | `flutter run -d emulator-5554` |
| iOS simülatör / iPhone | ✅ | ❌ | `flutter run -d iPhone` |
| macOS masaüstü | ✅ | ❌ | `flutter run -d macos` |
| Windows masaüstü | ❌ | ✅ | `flutter run -d windows` |

**macOS'ta iOS için:** İlk `flutter run` komutu `ios/Podfile` dosyasını oluşturur ve pod'ları otomatik kurar. Pod hatası alırsanız: `cd ios && pod install --repo-update && cd ..`

Fiziksel iPhone'da çalıştırmak için Xcode'da `ios/Runner.xcworkspace` dosyasını açıp *Signing & Capabilities* altından kendi Apple hesabınızı (Team) seçin.

---

## 6. Uygulamayı backend'e bağlama

API adresi [lib/core/network/api_client.dart](lib/core/network/api_client.dart) içindeki `_resolveBaseUrl()` fonksiyonunda platforma göre seçilir:

| Çalıştığı yer | Kullanılan adres | Ek ayar gerekir mi |
|---|---|---|
| Android emülatör | `http://10.0.2.2:8000/api/v1` | Hayır |
| iOS simülatör, macOS, Windows | `http://127.0.0.1:8000/api/v1` | Hayır |
| **Fiziksel** Android telefon veya iPhone | — | **Evet**, aşağıya bakın |

**Fiziksel cihazda test etmek için:**

1. Telefon ve bilgisayar aynı Wi-Fi ağında olmalı.
2. Bilgisayarınızın yerel IP adresini bulun:
   - macOS: `ipconfig getifaddr en0`
   - Windows: `ipconfig` → "IPv4 Address" satırı
3. `_resolveBaseUrl()` içinde ilgili satırı bu IP ile değiştirin, örn. `http://192.168.1.25:8000/api/v1`
4. Backend'i `--host 0.0.0.0` ile başlattığınızdan emin olun (yukarıdaki komut zaten öyle).
5. Windows'ta güvenlik duvarı sorarsa Python'a özel ağ erişimi izni verin.

---

## Sık karşılaşılan sorunlar

| Sorun | Çözüm |
|---|---|
| `connection refused` / uygulama giriş yapamıyor | Backend çalışıyor mu? http://localhost:8000/docs açılıyor mu kontrol edin. Fiziksel cihazdaysanız 6. adıma bakın. |
| Backend başlarken `password authentication failed` | `.env` içindeki `DATABASE_URL` kullanıcı adı / şifresi yanlış. |
| Backend başlarken `database "dueday_db" does not exist` | 3. adımdaki veritabanı oluşturma komutunu çalıştırın. |
| `*.g.dart` ile ilgili derleme hataları | `dart run build_runner build --delete-conflicting-outputs` |
| iOS'ta `CocoaPods not installed` / pod hataları | `brew install cocoapods`, ardından `cd ios && pod install --repo-update` |
| Android derlemesinde Java sürüm hatası | Proje JDK 17 kullanır. Android Studio'nun gömülü JDK'sını kullanın: `flutter config --jdk-dir "<Android Studio>/jbr"` |
| Windows'ta `Activate.ps1 cannot be loaded` | `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| Genel bir tuhaflık | `flutter clean && flutter pub get` |

---

## Proje yapısı

```
DueDay/
├── lib/                      # Flutter uygulaması
│   ├── core/                 # Ağ (Dio), tema, servisler (bildirim, PDF fatura okuma, dışa aktarma)
│   ├── data/repositories/    # Auth, kullanıcı ve senkronizasyon repository'leri
│   ├── features/             # assets ve subscriptions modülleri (Isar modelleri + sayfalar)
│   ├── presentation/         # Ekranlar, widget'lar, Riverpod provider'ları
│   └── main.dart
├── backend/                  # FastAPI backend
│   ├── app/
│   │   ├── core/             # Ayarlar, güvenlik (bcrypt, JWT), bağımlılıklar
│   │   ├── db/               # SQLAlchemy modelleri ve bağlantı
│   │   ├── crud/             # Veritabanı işlemleri
│   │   ├── routers/          # auth, users, assets, subscriptions endpoint'leri
│   │   ├── schemas/          # Pydantic şemaları
│   │   ├── migrations/       # Elle çalıştırılan migration script'leri
│   │   └── main.py
│   ├── requirements.txt
│   └── .env.example
├── android/  ios/  macos/  windows/  linux/  web/   # Platform klasörleri
└── pubspec.yaml
```
