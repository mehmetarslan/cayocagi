# ☕ Çay Ocağı

<img src="assets/icon/icon.png" width="96" align="right" alt="Çay Ocağı ikonu">

İş yerindeki çay ocağı için aylık ödeme takip uygulaması (Android / iOS, Flutter).
Kimin ödediğini, kimin ödemediğini, kasada ne kadar para olduğunu tek ekranda gösterir.

| Çizelge | Kişiler | Kişi detayı | Kasa | Rapor |
|---|---|---|---|---|
| ![](docs/screenshots/1-cizelge.png) | ![](docs/screenshots/2-kisiler.png) | ![](docs/screenshots/5-kisi-detay.png) | ![](docs/screenshots/3-kasa.png) | ![](docs/screenshots/4-rapor.png) |

| Ödeme grupları | Grup düzenleme | Harcama ekleme |
|---|---|---|
| ![](docs/screenshots/6-gruplar.png) | ![](docs/screenshots/7-grup-duzenle.png) | ![](docs/screenshots/8-harcama-ekle.png) |

## Özellikler

**Kişiler**
- Kişi ekleme, düzenleme, silme (ad, telefon, not, başlangıç ayı)
- **Ödeme grupları**: ör. Yazılımcılar 300 ₺, Analistler 340 ₺. Kişiler gruba formdan
  veya grup ekranından toplu seçilerek eklenir. Ücret sırası: kişiye özel › grup › genel ücret.
  Grup ücreti değişince seçilen aydan itibaren geçerli olur; önceden ödenmiş aylar bozulmaz.
- Kişiye özel aylık ücret (ör. yarım gün çalışan için daha düşük tutar)
- **Pasife alma**: işten ayrılan kişinin geçmişi silinmez, sonraki aylarda borç yazılmaz.
  Tekrar aktif edilirse pasif kaldığı aylar otomatik "muaf" sayılır.
- İsim/telefon ile arama, kişi bazlı gecikmiş borç gösterimi

**Aylık çizelge**
- Ay ay gezinme; beklenen / toplanan / kalan tutar ve ilerleme çubuğu
- Tek dokunuşla "ödendi" işaretleme, dokununca kısmi ödeme veya "bu ay muaf"
- Filtre: Hepsi / Ödemeyen / Ödeyen
- **Uyarılar**: son ödeme günü yaklaşınca bilgi, geçince kırmızı uyarı ve ödemeyenlerin listesi;
  önceki aylardan kalan toplam borç uyarısı; alt menüde ödemeyen/borçlu sayısı rozeti
- **Hatırlatma mesajı**: ödemeyenlerin listesini panoya kopyalar, WhatsApp grubuna yapıştırılabilir
- Kişi detayından kişiye özel borç dökümü mesajı

**Kasa**
- Harcama ekleme: kalem seçimi (Çay, Şeker, Ihlamur, Yeşil çay…), tutar, isteğe bağlı açıklama;
  düzenleme, kaydırarak silme
- **Harcama kalemleri**: yeni kalem ekleme (harcama eklerken "Yeni kalem" ile de olur),
  yeniden adlandırma, silme, sürükleyerek sıralama
- Bu ayın harcamalarının kalemlere göre dağılımı
- Kasadaki para = devir + toplanan − harcanan

**Rapor**
- Son 12 ayın toplanan/beklenen grafiği, 12 aylık toplam tahsilat ve harcama
- Son 12 ayın harcamalarının kalemlere göre dağılımı
- Gecikmiş borcu olanların listesi (hangi aylar)

**Ayarlar**
- Aylık ücret (değişiklik seçilen aydan itibaren geçerli; geçmiş ayların tutarı bozulmaz)
- Son ödeme günü (ayın 1–28'i)
- Kasa devri (uygulamadan önce kasada olan para)
- Yedek alma / geri yükleme (metin olarak panoya kopyalanır), tüm verileri silme

Veriler telefonda saklanır; internet veya sunucu gerekmez. Telefon değiştirirken
**Ayarlar › Yedeği kopyala** ile alınan metni yeni telefonda **Yedekten geri yükle** ile yükleyin.

## Kurulum (kullanıcı için)

1. GitHub'da **Releases** sayfasından son sürümdeki `cayocagi-X.Y.Z.apk` dosyasını telefona indirin.
2. Dosyayı açın, "bilinmeyen kaynaklardan yüklemeye izin ver" sorulursa onaylayın.

## Geliştirme

Gerekenler: [Flutter](https://docs.flutter.dev/get-started/install) 3.50.1 (sürüm `pubspec.yaml` içinde sabitli).

```bash
flutter pub get
flutter run          # bağlı telefon / emülatörde çalıştırır
flutter test         # testler
flutter analyze      # statik analiz
```

Kod yapısı:

```
lib/
  main.dart            uygulama, tema, alt menü
  models.dart          Kişi, Ödeme, Harcama, Ücret geçmişi
  store.dart           tüm iş kuralları + kalıcı kayıt (SharedPreferences)
  format.dart          para / ay biçimlendirme (Türkçe)
  widgets.dart         ortak bileşenler
  screens/             ekranlar
assets/icon/           uygulama ikonu (değiştirince: dart run flutter_launcher_icons)
test/                  iş kuralı ve arayüz testleri
```

## Sürüm çıkarma (release)

Her `main` push'unda **CI** iş akışı çalışır: format kontrolü, analiz, testler ve deneme APK'sı
(Actions sekmesinde artifact olarak 7 gün durur).

Yeni sürüm yayınlamak için iki yol var:

**1) Komut satırından**

```bash
./scripts/release.sh 1.1.0
```

Bu komut `pubspec.yaml` sürümünü günceller, commit atar, `v1.1.0` etiketini oluşturup push'lar.

> Not: Etiket push'u yetkisi olmayan ortamlarda (ör. bulut oturumları) 2. yolu kullanın.

**2) GitHub arayüzünden**

Actions › **Release** › *Run workflow* › sürüm numarasını girin (ör. `1.1.0`).

Her iki durumda da **Release** iş akışı testleri çalıştırır, sonra şunları derleyip
GitHub Releases sayfasına koyar:

| Dosya | Ne için |
|---|---|
| `cayocagi-X.Y.Z.apk` | Tüm telefonlar (önerilen) |
| `cayocagi-X.Y.Z-arm64-v8a.apk` | Yeni telefonlar için küçük dosya |
| `cayocagi-X.Y.Z-armeabi-v7a.apk` | Eski 32-bit telefonlar |
| `cayocagi-X.Y.Z-x86_64.apk` | Emülatör |
| `cayocagi-X.Y.Z.aab` | Google Play'e yüklemek için |
| `SHA256SUMS.txt` | Dosya doğrulama |

Android `versionCode` sürümden otomatik hesaplanır (`1.2.3` → `10203`), böylece her yeni
sürüm eskisinin üzerine kurulabilir.

### İmza anahtarı (önemli, bir kez yapılır)

Android, bir uygulamanın güncellemesini ancak **aynı anahtarla** imzalanmışsa kabul eder.
Bu yüzden secret'lar tanımlı değilse Release iş akışı bilerek hata verir ve sürüm yayınlamaz.
İlk sürümden önce:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

```bash
base64 -w0 upload-keystore.jks > keystore.b64
```

GitHub › repo › **Settings › Secrets and variables › Actions** › *New repository secret*:

| Secret | Değer |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `keystore.b64` dosyasının içeriği |
| `ANDROID_KEYSTORE_PASSWORD` | keystore şifresi |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | anahtar şifresi (aynıysa keystore şifresi) |

`upload-keystore.jks` dosyasını ve şifreleri güvenli bir yerde saklayın; **repoya eklemeyin**
(`.gitignore` zaten engelliyor). Kaybolursa uygulama güncellenemez, yeniden kurulması gerekir.

Yerelde imzalı derlemek için `android/key.properties` dosyası oluşturun:

```properties
storeFile=/tam/yol/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

### iOS

Kod iOS'ta da çalışır (`flutter run` ile Mac + Xcode üzerinden). iOS dağıtımı Apple Developer
hesabı ve imzalama gerektirdiğinden otomatik release akışına eklenmedi.
