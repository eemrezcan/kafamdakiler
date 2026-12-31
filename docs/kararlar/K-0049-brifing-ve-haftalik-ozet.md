---
kimlik: K-0049
baslik: "Brifing ve haftalık özet"
tur: karar
soru: "Sabah brifingi ve haftalık özet uygulamada nerede ve nasıl görünür?"
sonuc: kabul
kavramlar: [brifing, haftalık-özet]
diger-sorular: []
---

# K-0049 - Brifing ve haftalık özet

## m01 - Brifing Bugün'ün en üstünde tek karttır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [brifing]
karar-veren: kullanici
```
Kapalıyken "Sabah brifingi · saat" ve tek cümle görünür; söyleyecek şey yoksa (yalnız boş gün kartı) hiç görünmez. Dokununca aynı yerde açılır: her brifing kartı bir satırdır ve yanında tek iş vardır (kapasite: Taşı, kalan: Bak, hatırlatıcı: Aç, onay: Öneriler, takvim: Aç).

## m02 - Haftalık özet önce yapılmayanı, sonra yapılanı gösterir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [haftalık-özet]
karar-veren: kullanici
```
Sıra: hafta seçici (gelecek hafta yok), dört sayı (biten iş / toplam, kitap günü, antrenman, ortalama kilo değişimi), Yapılmayanlar (kapanmamış yapılacak ve kaç kez ertelendiği ile "Bugüne al", tutmayan alışkanlık, kaçan hatırlatıcı), Yapılanlar (satırlar kendi sayfasına gider, biten işler açılır liste). Kaydı olmayan bölüm ve sayı görünmez.

## m03 - "Bugünlük kapat" brifingi ertesi günün brifingine kadar web ve telefonda birlikte gizler
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [brifing]
karar-veren: claude
```
Kapatma sunucuda durur. Yenile var olan günlük sınıra uyar ve kapatmayı kaldırır. Kapatma, yenileme ve ayarlar yalnız Sahip'indir.

## m04 - Brifing cümlesi sunucuda kartlardan kurulur
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [brifing]
karar-veren: claude
```
API'de alan olarak döner, Claude yoksa da çıkar. Brifingin açık olup olmadığı ve saati Ayarlar'dadır (05:00 ve sonrası); kapalıyken brifing üretilmez.

## m05 - Özet Pazar 21:00'de hazır olur ve "Hafta bitti" diye haber verilir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [haftalık-özet]
karar-veren: claude
```
Bugün'deki kart o haftanın özeti açılınca ya da pazartesi bitince (salı 05:00) kalkar; özet profil menüsünden her zaman açılır. Bildirim Sahip'e haftada bir gider ve Ayarlar'dan kapanır. Kaydı olmayan haftada kart ve bildirim çıkmaz.

## m06 - Özetin sayıları veritabanından hesaplanır; ekran, beyin notu ve API aynı hesabı kullanır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [haftalık-özet]
karar-veren: claude
```
Claude'a yorum yazdırılmaz. Gün 05:00'te döner. Sonradan yapılan iş kendi gününün haftasında biten sayılır. "Bırak"lanan yapılacak ne sayılır ne listelenir. "Haftada N" alışkanlığı hafta bitmeden tutmamış sayılmaz. Gizlenen projenin işi görünmez (K-0046/m04).

## m07 - "Bugüne al" işi kopyalamaz, taşır ve erteleme sayılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [haftalık-özet]
karar-veren: claude
```
Bir yapılacak daha ileri bir güne her taşındığında sayacı artar (hangi ekrandan taşınırsa taşınsın). İkinci basış bir şey değiştirmez.

## g01 - Kullanıcı tek karar yeri ve az seçenek istedi
```yaml
tur: g
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
```
K-0044/g01 ile aynı gerekçe: brifing Bugün'de ayrı bir ekran değil tek karttır. Yerleşim (m01, m02) kullanıcıya gösterilip onaylandı (2026-12-31).

## b01 - Erteleme sayısı geçmiş için bilinmiyor
```yaml
tur: b
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
```
Sayaç bu kararla eklendi; önceden taşınmış işler 0 görünür. Özeti web'de açmak o haftayı "açıldı" sayar ve telefondaki kartı da kaldırır.

## r01 - Haftalık özete Claude'un yorum yazması
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
yeniden-ac: "Kullanıcı sayıların yanında yorum isterse"
karar-veren: claude
```
Sayılar tek başına okunur; yorum model çağrısı harcar ve yanlış çıkabilir.

## k01 - Brifing kartı
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m01
```
test: backend.Tests/BrifingKartiTests.cs::Bugun_ShowsTheCard_OnlyWhenThereIsSomethingToSay_AndClosesAndComesBack
test: mobile/test/ui/brifing_karti_test.dart::closed: the hour and one sentence; a tap opens a row per card with its one action
test: mobile/test/ui/brifing_karti_test.dart::nothing to say, turned off or not made yet: no card
test: mobile/test/routing/gezinme_test.dart::the morning notification lands on Bugün with the briefing open

## k02 - Özetin yerleşimi
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m02
```
test: backend.Tests/HaftalikOzetEkraniTests.cs::TheNumbersAndRows_ComeFromHabitsBooksWorkoutsWeightAndReminders
test: backend.Tests/HaftalikOzetEkraniTests.cs::AnEmptyWeek_OfANewAccount_ShowsNoNumberNoRowAndNoCard
test: mobile/test/ui/ozet_test.dart::what was left comes first, then what was done, with the four numbers; opening it is told
test: mobile/test/ui/ozet_test.dart::a week without a record shows no number and no section

## k03 - Bugünlük kapat
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m03
```
test: backend.Tests/BrifingKartiTests.cs::TheApi_CarriesTheSentence_AndClosingForTheDay_HoldsUntilTheNextDaysBriefing
test: backend.Tests/BrifingKartiTests.cs::ClosingWithoutABriefing_Is404_AndOnlyTheSahipMayCloseOrChangeTheSettings
test: mobile/test/ui/brifing_karti_test.dart::"Bugünlük kapat" hides it; "Yenile" shows the new one
test: mobile/test/ui/brifing_karti_test.dart::who may not manage it has no "Yenile" and no "Bugünlük kapat"

## k04 - Cümle ve ayarlar
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m04
```
test: backend.Tests/BrifingKartiTests.cs::EveryKindOfCard_IsCountedIntoOneSentence
test: backend.Tests/BrifingKartiTests.cs::OneKindAlone_MakesItsOwnSentence
test: backend.Tests/BrifingKartiTests.cs::TheSettings_ChooseTheHour_AndTurnTheBriefingOff
test: mobile/test/data/brifing_test.dart::an hour changed on the web arrives with the next sync

## k05 - Hazır olma, kart ve bildirim
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m05
```
test: backend.Tests/HaftalikOzetEkraniTests.cs::TheWeek_IsReadyOnSundayAt21_AndItsCardLastsUntilTheMondayAfterEndsAtFive
test: backend.Tests/HaftalikOzetEkraniTests.cs::Bugun_ShowsTheWeekIsOverCard_UntilTheSummaryIsOpened
test: backend.Tests/HaftalikOzetEkraniTests.cs::TheNotification_GoesOnceToTheSahip_WhenTheWeekIsReady
test: backend.Tests/HaftalikOzetEkraniTests.cs::TheNotification_IsNotSent_WhenTurnedOffOrAlreadyOpened
test: mobile/test/ui/ozet_test.dart::opens its week; it goes once that week was opened, also without a connection
test: mobile/test/ui/ozet_test.dart::offline the kept card stays until the Monday after its week ends
test: mobile/test/ui/ozet_test.dart::the Asistan has none and asks for none

## k06 - Hesap
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m06
```
test: backend.Tests/HaftalikOzetEkraniTests.cs::WorkDoneAfterItsWeek_CountsForTheWeek_AndADroppedOneIsLeftOut
test: backend.Tests/HaftalikOzetEkraniTests.cs::TheWeekThatSpansTheNewYear_IsOneWeek_AndItsNeighboursAreFound
test: backend.Tests/HaftalikOzetEkraniTests.cs::AWeeklyHabit_IsNotMissedBeforeItsWeekEnds
test: backend.Tests/HaftalikOzetEkraniTests.cs::AHiddenProjectsWork_IsNeitherListedNorCounted
test: backend.Tests/HaftalikOzetEkraniTests.cs::TheApi_GivesTheSameSummary_AndOnlyToTheSahip

## k07 - Bugüne al
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m07
```
test: backend.Tests/HaftalikOzetEkraniTests.cs::BuguneAl_MovesTheToDoOnce_HoweverOftenItIsPressed
test: mobile/test/ui/ozet_test.dart::"Bugüne al" moves the to-do through the queue, once
