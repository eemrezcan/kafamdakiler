---
kimlik: K-0040
baslik: Uygulama ile yeni beyin arasında veri yerleşimi
tur: karar
soru: "Uygulamanın verisi nerede durur, yeni beyinle nasıl bağlanır?"
sonuc: kabul
kavramlar: [veri-sahipliği, beyin-bağlantısı, yapılacaklar, iki-yazan, yerel-geliştirme]
diger-sorular: []
---

# K-0040 - Uygulama ile yeni beyin arasında veri yerleşimi

## m01 - Her verinin tek sahibi var: telefonda yapılan ve ölçülen uygulamada, düşünme ve planlama beyinde
```yaml
tur: m
durum: guncel
tarih: 2026-12-08
dayanak: kullanici
kavramlar: [veri-sahipliği, yapılacaklar]
karar-veren: kullanici
```
**Uygulama veritabanı:** yapılacaklar (gün, saat, süre tahmini, gerçek süre, isteğe bağlı bağlı görev), hatırlatıcılar ve bildirimler, alışkanlık, kitap, kronometre, ham yakalamalar, ileride spor ve kilo. **Beyin:** projeler, görevler, notlar, kararlar, günlük, haftalık özet. **Google:** takvim; uygulamada önbellek. Bugün, Takvim, Alışkanlıklar ve Yakala beyne gitmeden çalışır; beyne yalnız İşler sekmesi ve arama gider. Uygulama sıfırdan tasarlanır (eski beyin ve uygulama yapısı geçersiz, uygulamadaki veri deneme amaçlı); teknoloji yığını ödev şartları gereği aynı kalır.

## m02 - Beyinle dar kapılar
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-12-08
dayanak: kullanici
kavramlar: [beyin-bağlantısı]
karar-veren: kullanici
yerini-alan: K-0045/m01
```
Okuma: `gorev liste --json`, `proje liste --json`, `ara`. Yazma: göreve bağlı yapılacak bitince `gorev bitir` (kanıt `onay:uygulama-<tarih>`), onaylanan öneri ya da İşler'den `gorev ekle`, haftalık ölçüm özeti (`aliskanliklar/haftalik/`). Bilgisayardaki Claude uygulamaya REST API ile Asistan rolüyle bağlanır (hatırlatıcı kurar, yakalamaları alır ve işler). Beyne gün planı ve gelen kutusu geri gelmez; gerekirse küçük eklemeler yapılır (liste çıktılarının sabit sözleşmesi, "uygulama" becerisi).

## m03 - Sunucudaki beyin yeni beynin klonudur, laptop ve sunucu ikisi de yazar
```yaml
tur: m
durum: guncel
tarih: 2026-12-08
dayanak: kullanici
kavramlar: [iki-yazan]
karar-veren: kullanici
```
Sunucudaki eski beyin kopyası kaldırılır, yerine yeni beynin klonu gelir. İki yazan: yeni beynin eşitlemesine fetch ve rebase eklenir (beyne eklemedir). Reddedilen seçenek: sunucu salt okur, yazmalar kuyrukta bekler (telefonda biten görev beyinde laptop açılınca kapanırdı).

## m04 - Önce yerelde: beyin kopyasıyla geliştirilir, sonra sunucuya yüklenir
```yaml
tur: m
durum: guncel
tarih: 2026-12-08
dayanak: kullanici
kavramlar: [yerel-geliştirme]
karar-veren: kullanici
```
Geliştirme backend'i proje içindeki `.yerel-beyin/` kopyasına bağlıdır (Git dışı, uzak bağı kesik, gerçek beyne yazmaz). Bütün ekranlar yerelde son haline gelir; sonra sunucuya yüklenir ve telefona son sürüm kurulur. Claude API'ye bağlı özellikler API'ye uygun yazılır, en sonda bağlanıp denenir.

## m05 - Reddedilmiş "gün işleyişi uygulamanın veritabanına" seçeneği yeniden açılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-08
dayanak: kullanici
kavramlar: [yapılacaklar, veri-sahipliği]
karar-veren: kullanici
```
Beynin evi kaydında (yerel kayıt, Git dışı; reddedilen seçenek r02, 2026-11-04) reddedilen "gün işleyişini uygulamanın veritabanına taşımak" seçeneği bu kararla yeniden açıldı. Resmi koşul (internetsiz gün paneli ya da sunucu darboğazı) gerçekleşmedi; reddin gerekçesi beyindeki `gun.py` mantığının C#'ta yeniden yazılmasıydı ve yeni beyinde `gun` komutu yok, gerekçe ortadan kalktı. Kullanıcıya çelişki söylendi, kullanıcı taşımayı seçti (2026-12-08). K-0037/m01'in "plan maddesi" kısmı bu kararla uygulamanın yapılacağı olur.

## g01 - Yeni beyinde gün planı yok, uygulama onu okumaya çalışıp boş gösteriyor
```yaml
tur: g
durum: guncel
tarih: 2026-12-08
dayanak: olcum
```
2026-12-08 ölçümü: yeni beyinde `gun`, `gelen`, `is` komutları yok; Bugün ekranı `gun goster` çağırıyor, beyin "`gun` diye komut yok" diyor, yapılacaklar 0 ve gün yükü 0 görünüyor. `gorev liste --json` artık `{"gorevler": [...]}` döndürüyor, uygulama düz liste bekliyor (`backend/Beyin/BeyinOkuma.cs`). Yeni beynin `esitle.py` betiği yalnız commit ve push yapıyor, tek yazan varsayıyor. Telefonda yapılan işin uygulamada durması vizyonla (düşünme bilgisayarda, yapma ve ölçme telefonda) uyuşur; bu bağ çıkarımdır. Kaynak: kullanıcı, sohbet, 2026-12-08.

## k01 - Veri yerleşiminin testleri
```yaml
tur: k
durum: guncel
tarih: 2026-12-08
ilgili: m01
```
test: backend.Tests/BugunSayfasiTests.cs::Home_IsTodaysPage_WithTheDaysSummaryCard_AndNeedsNoBrainForItsOwnToDos

## k02 - Dar kapıların testleri
```yaml
tur: k
durum: guncel
tarih: 2026-12-08
ilgili: m02
```
test: backend.Tests/GunYaptimApiTests.cs::Chain_ATickedToDoClosesItsOneOffReminder_AndTheTaskItFinishedTakesTheTaskReminderToo

## k03 - İki yazanlı eşitlemenin testleri
```yaml
tur: k
durum: guncel
tarih: 2026-12-08
ilgili: m03
```
testlenemez: sunucu kurulumu ve yeni beynin iki yazanlı eşitlemesi bu repoda değil; sunucuya geçişte beyin reposunda sınanır

## k04 - Yerel beyin kopyasının denetimi
```yaml
tur: k
durum: guncel
tarih: 2026-12-08
ilgili: m04
```
testlenemez: yerel geliştirme ortamının ayarı; beyin kopyası Git dışı ve makineye özgü

## k05 - Yapılacakların veritabanında durmasının testleri
```yaml
tur: k
durum: guncel
tarih: 2026-12-08
ilgili: m05
```
test: backend.Tests/YapilacakApiTests.cs::Ekle_WritesTheRowInTheDatabase_AnswersWithTheListItem_AndTouchesNoBrainCommand
