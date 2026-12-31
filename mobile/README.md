# Kafamdakiler mobil (Flutter, yalnız Android)

Alışkanlık takibinin mobil uygulaması. Veriye yalnız kendi Web API'mizden erişir (`../backend`); çevrimdışıyken günlük girişleri telefona yazar, bağlantı gelince gönderir.

## Gerekenler

- Flutter 3.47 (stable), Dart 3.12; `flutter --version` ile bak
- Android SDK; emülatör ya da USB hata ayıklaması açık bir telefon
- Çalışan API (`../backend`, varsayılan `http://localhost:5051`)

## Çalıştırma

```bash
cd mobile
flutter pub get
dart run build_runner build      # *.g.dart dosyaları repoda hazır; model ya da drift şeması değişince yeniden üret
flutter run --dart-define=API_URL=http://localhost:5051
```

### API adresi

`API_URL` derleme zamanında `--dart-define` ile verilir; verilmezse `http://localhost:5051`.

| Cihaz | Yapılacak |
| --- | --- |
| USB'li telefon | `adb reverse tcp:5051 tcp:5051` (telefonun `localhost:5051`'i bilgisayara gider), sonra `flutter run` |
| Android emülatör | `flutter run --dart-define=API_URL=http://10.0.2.2:5051` (`10.0.2.2` emülatörde bilgisayarın adresidir) |
| Gerçek sunucu | `--dart-define=API_URL=https://...` |

Düz HTTP yalnız debug yapısında açıktır (`android/app/src/debug/AndroidManifest.xml`); release yapısında yalnız HTTPS çalışır.

## Giriş ve roller

Giriş `POST /api/hesap/login` ile yapılır, token'lar cihazın güvenli deposunda (Keystore) durur. İki rol vardır:

- **Sahip**: her şeyi yönetir (alışkanlık, öğe, oturum ekle/düzenle/sil). "+", düzenle ve sil düğmeleri ile form ekranları yalnız bu role görünür.
- **Asistan**: listeleri okur, günlük kayıt girer; yönetim ekranları gizlidir ve adresi elle açılsa bile engellenir.

Rol `GET /api/ben` ile okunur ve çevrimdışı açılış için saklanır. Seed hesaplarının şifreleri `../README.md` içinde anlatılan gizli bilgi ayarından gelir.

## Ekranlar

Alt gezinme: **Bugün / Takvim / Yakala / İşler / Alışkanlıklar** (K-0043). Her sekmenin üst çubuğunda bildirimler (zil) ve profil durur.

- Bugün: günün özeti ve yükü, dünden kalanlar, alışkanlık halkaları ve tek yapılacaklar listesi
- Takvim: hafta ya da ay görünümü, seçilen günün listesi, yaklaşanlar, yeni yapılacak formu
- Yakala (K-0047): yazma kutusu üstte, liste altta. Metin, fotoğraf (kamera ya da galeri), dikte (`speech_to_text`, `tr_TR`; ses saklanmaz), "Claude baksın" anahtarı. Yarım yazılan kalır; Paylaş menüsünden ve kısayoldan gelen metin ya da görsel kutuya eklenir. Satır altında öneriler, "Düzenle", "Sil", "Yeniden dene", "İşlenenler" ve "Geri koy"
- Bildirimler (zil): üstte "Öneriler" (Kur, Yoksay, Düzelt, Bir daha önerme, Geri al), altında bildirimler; zildeki sayı ikisini toplar
- İşler (K-0046): projeler sunucunun sırasıyla, dokununca görevleri; altında kapalı "Bekleyenler" ve "Yapılanlar". "Bugüne al" ve geri çıkarma (`plan.yaz`), "Görev ekle" (`gorev.yaz`), "Bu projeyi gizle" ve "Gizlenenler" (yalnız Sahip). Liste `beyin.oku` ister.
- Alışkanlıklar: liste, detay (güç, seri, son 30 gün), raf ve oturum geçmişi; form yalnız Sahip
- Profil (sayfanın altından açılır): yönetim ve günlük kapasite (Sahip), bildirim ayarları, şifre, gönderim kuyruğu, çıkış

Göreve bağlı bir işe tik atınca (Bugün, Takvim, bildirim listesi) "Tamamen mi, bugünlük mü?" sorulur. "Bugünlük" geri alınabilir, biten görev buradan yeniden açılamaz. Telefon bildirimindeki "Yaptım" sormaz.

Beyinden yalnız görevler ve proje adları okunur (K-0045); arama ve not okuma uygulamada yoktur, eski `/ara` ve `/not` adresleri İşler'e gider.

## Çevrimdışı çalışma

Yakalamalar (metin, fotoğraf, "Claude baksın"; ekleme, düzenleme, silme, geri koyma, yeniden okutma) ve öneri kararları (Kur, Yoksay, Geri al) da aynı kuyruktan geçer. Günlük girişler (tik, sayı, kronometre, "nereye kadar") önce telefondaki SQLite veritabanına (drift) yazılır, ekran hemen güncellenir. Tik sorusunun cevabı, bugüne alma, çıkarma ve görev ekleme de kuyruğa yazılır; İşler son okunan kopyayı bekleyen yazmalarla gösterir. Bekleyen kayıtlar bağlantı geri geldiğinde ve uygulama öne geldiğinde sunucuya gider. Sunucunun kalıcı olarak reddettiği kayıtlar Profil ekranında hatasıyla görünür. Alışkanlık/öğe oluşturma, düzenleme, silme, fotoğraf yükleme ve proje gizleme çevrimiçi yapılır.

Proje gizlenince (uygulamadan ya da web'den; web'den yapılan bir sonraki eşitlemede) telefondaki kopyalardan çıkar ve o projenin kurulu bildirimleri kalkar. Kuyrukta bekleyen yazmalar silinmez.

## Kontroller

```bash
flutter analyze
flutter test
flutter build apk --debug
```

## Yapı

`lib/` Flutter'ın resmi mimari rehberini izler (docs.flutter.dev/app-architecture):

```
lib/
  config/    API adresi, tema
  routing/   go_router, rol kapısı
  data/
    models/        API modelleri (json_serializable)
    services/      API istemcisi, token deposu, drift veritabanı
    repositories/  oturum, rol, alışkanlıklar, çevrimdışı kuyruk (eşitleyici)
  ui/<özellik>/    ekran + view model
  utils/     alışkanlık günü (05:00), doğrulama
```
