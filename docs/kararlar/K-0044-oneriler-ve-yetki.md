---
kimlik: K-0044
baslik: "Öneriler ve Claude'un yetkisi"
tur: karar
soru: "Claude uygulamada neyi kendi yapar, neyi önerir ve öneri nerede karara bağlanır?"
sonuc: kabul
kavramlar: [öneri, asistan, izin-kipi, gmail, ısrarlı-hatırlatma, geri-al]
diger-sorular: []
---

# K-0044 - Öneriler ve Claude'un yetkisi

## m01 - Claude yalnız önerir, karar kullanıcıda kalır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Claude kendi başına kurmaz, silmez, göndermez. Öneri tek dokunuşla gerçekleşir. Kullanıcının elle yaptığı işler onaya düşmez.

## m02 - Öneriler bildirim merkezindeki Öneriler bölümünde Kur ya da Yoksay ile karara bağlanır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Onay kuyruğu ekranı ve ayrı gerekçe ekranı kalkar.

## m03 - Kendin yap kipi kalkar, geri alma ve bir daha önerme kalır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Öneri çekirdeği (doğrula, uygula, geri al) kullanılmaya devam eder; öneri türü başına yalnız "bir daha önerme" seçilebilir.

## m04 - Gmail salt okunurdur, ana gelen kutusunu okur ve yalnız öneri üretir
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Tarama aralığı ayarlanır, "şimdi tara" düğmesi vardır. Ana gelen kutusundaki maillerin içeriği Claude'a veri olarak gider; güvenlik sınırı K-0028/m06'dadır. Ekstreden finans takibi K-0042/m02 gereği sonraya kalır.

## m05 - Israrlı hatırlatma yalnız kullanıcı işaretlerse çalışır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Varsayılan kapalıdır.

## m06 - Kurulamayan öneri Öneriler'de görünür, yoksayılabilir ve çift kayıt açmayacaksa yeniden denenir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
karar-veren: claude
```
Görev ekleme ve takvime ekleme yeniden denenmez. Kurulamayanı yoksaymak türün red sayısını artırmaz.

## g01 - Kullanıcı az seçenek ve tek karar yeri istedi
```yaml
tur: g
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
```
Öneriler beş ayrı yere dağılmıştı (Asistan, Gelen, onay kuyruğu, iş kartları, brifing). Kullanıcı tek yer ve tek dokunuş istedi (sohbet, 2026-12-07 ve 2026-12-23). K-0038/r01'in yeniden açma koşulu gerçekleşmedi; kullanıcı asistanı sohbetten öneriye çevirdiği için hüküm değişti.

## g02 - Yarım kalan deneme dışarıda kayıt bırakmış olabilir
```yaml
tur: g
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
```
Görev ikinci beyne, etkinlik Google'a yazılır; yazıldıktan sonra kopan bir deneme yinelenirse aynı kayıt iki kez açılır. Uygulamanın kendi veritabanına yazan türlerde kayıt ve durum birlikte saklandığı için bu olmaz.

## r01 - Yalnız Gmail filtresiyle etiketlenen maillerin işlenmesi
```yaml
tur: r
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
yeniden-ac: "Kullanıcı mail içeriğinin Claude'a gitmesini daraltmak isterse ya da ilgisiz öneriler çoğalırsa"
karar-veren: kullanici
```
Kullanıcının her gönderen için filtre kurması gerekir; filtresiz gelen önemli mail öneriye dönüşmez.

## b01 - Ana gelen kutusundaki bütün mailler Claude'a gider
```yaml
tur: b
durum: guncel
tarih: 2026-12-23
dayanak: cikarim
```
Kapsam etiketli yola göre geniştir. Kullanıcının sesle ya da yazıyla söylediği iş de bir dokunuş daha ister.

## k01 - Dış kaynaklı önerinin uygulanmaması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m01
```
test: backend.Tests/GmailTarayiciTests.cs::ASuggestionFromAMail_IsQueuedAsAnOutsideSource_AndNeverAppliedByItself
kısmen: kullanıcının kendi girdisinden çıkan öneriler Yakala ve Öneriler yapılırken bağlanır


## k02 - Öneriler bölümü
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m02
```
test: backend.Tests/BildirimOneriSayfasiTests.cs::TheSection_IsOnTop_WithWhereEachCameFrom_AndTheBellCountsThem
test: backend.Tests/BildirimOneriSayfasiTests.cs::Duzelt_ChangesTitleDayAndTime_BeforeKur
test: backend.Tests/BildirimOneriSayfasiTests.cs::KurTwice_FromTwoTabs_SetsItUpOnce_AndSaysSo
test: backend.Tests/BildirimOneriSayfasiTests.cs::AHiddenProject_HasNoSuggestionAnywhere_AndItsIdDecidesNothing
test: mobile/test/ui/oneriler_test.dart::counts the waiting ones and says where each came from
test: mobile/test/ui/oneriler_test.dart::what "Düzelt" holds goes with "Kur"; untouched it sends no payload
test: mobile/test/ui/oneriler_test.dart::offline "Kur" waits in the queue and is sent once
test: mobile/test/ui/oneriler_test.dart::counts the unread and the waiting suggestions, and follows a decision
test: mobile/test/data/isler_test.dart::with the connection, only the suggestions the server no longer answers go


## k03 - Bir daha önerme ve geri alma
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m03
```
test: backend.Tests/EylemApiTests.cs::Reject_WithNeverAgain_MakesTheKindYasak_ForGood
test: backend.Tests/EylemApiTests.cs::Undo_ArchivesTheReminder_AndOnlyAnAppliedActionCanBeUndone
test: backend.Tests/BildirimOneriSayfasiTests.cs::BirDahaOnerme_AsksFirst_AndForbidsTheKind
test: backend.Tests/BildirimOneriSayfasiTests.cs::TheLastSetUp_CanBeTakenBack_WhenTheKindAllows
test: mobile/test/ui/oneriler_test.dart::"Yoksay" rejects it; "Bir daha önerme" asks first
test: mobile/test/ui/oneriler_test.dart::"Kur" sets it up; it moves to "Son kurulanlar", where "Geri al" takes it back
test: backend.Tests/EylemApiTests.cs::Rejections_AreCounted_AndNeverChangeWhetherAKindIsSuggested
test: backend.Tests/KendinYapGocTests.cs::StoredKendinYapRows_AskFromNowOn_AndNothingElseChanges


## k04 - Gmail sorgusunun sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m04
```
test: backend.Tests/GmailTarayiciTests.cs::TheListQuery_AsksForThePrimaryInbox_OfTheLastDays_WithoutTheMailThePersonSent
test: backend.Tests/GmailTaramaAyariApiTests.cs::TheClock_FollowsTheChosenInterval_WithoutARestart
test: backend.Tests/GmailTaramaAyariApiTests.cs::ScanNow_RunsOneRound_AndPressingAgainStartsNoSecondOne
test: backend.Tests/GmailTaramaAyariApiTests.cs::ThePage_SavesTheInterval_AndStartsARound


## k05 - Israrın sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m05
```
test: backend.Tests/HatirlaticiIsrarTests.cs::ABodyWithoutTheNewFields_IsNotPersistent_WithTheDefaults


## k06 - Kurulamayan önerinin sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m06
```
test: backend.Tests/BildirimOneriSayfasiTests.cs::OneThatFailed_IsListed_AndYoksay_ClearsIt_WithoutCountingAgainstItsKind
test: backend.Tests/BildirimOneriSayfasiTests.cs::OneThatMayHaveLeftARecordOutside_IsNotTriedAgain
test: backend.Tests/YakalaSayfasiTests.cs::ASuggestionThatFailed_CanBeTriedAgain_AndTheCaptureIsThenDone
test: mobile/test/ui/oneriler_test.dart::one that could not be set up says why; "Yeniden dene" only where it is safe
test: mobile/test/ui/yakala_screen_test.dart::one that could not be set up says why, on its row
