---
kimlik: K-0046
baslik: "İşler ekranı"
tur: karar
soru: "Projeler ve görevler uygulamada nasıl gösterilir, görev nasıl bugüne alınır ve kapanır?"
sonuc: kabul
kavramlar: [işler, görev, bugün, gizli-proje]
diger-sorular: []
---

# K-0046 - İşler ekranı

## m01 - Projeler tek ekranda açılır, geciken üstte durur
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [işler]
karar-veren: kullanici
```
Projeye dokununca görevleri altında açılır. Gecikmiş görevi olan proje en üsttedir ve kapalıyken de "1 gecikti" yazar. Projesi olmayan görevler "Diğer" altındadır.

## m02 - Her projede yapılmayanlar üstte, bekleyenler ve yapılanlar altta kapalı durur
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [işler, görev]
karar-veren: kullanici
```
Koşul ya da başka bir görev bekleyen görev "Bekleyenler", biten görev "Yapılanlar" bölümündedir. İptal edilen görev gösterilmez.

## m03 - Göreve bağlı işe tik atınca her seferinde "Tamamen mi, bugünlük mü?" diye sorulur
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [görev, bugün]
karar-veren: kullanici
```
"Tamamen" görevi beyinde bitirir. "Bugünlük" yalnız o günün işini kapatır, görev açık kalır. Göreve bağlı olmayan iş sorulmadan kapanır.

## m04 - Proje uygulamada gizlenir ve geri açılabilir
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [gizli-proje]
karar-veren: kullanici
```
Gizlenen projenin adı, görevleri ve o projeye bağlı işler hiçbir ekranda, API cevabında ve bildirimde çıkmaz; veri silinmez. "Gizlenenler" bölümünden geri açılır. Gizleyene kadar proje görünür. Beyindeki `gizli` işareti değişmez.

## m05 - "Bugüne al" görevi Bugün listesine ekler, görev beyinde kalır
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [bugün, görev]
karar-veren: kullanici
```
Bugün'de olan görevin düğmesi bunu gösterir; yeniden dokununca iş Bugün'den çıkar.

## m06 - Bildirimdeki "Yaptım" bugünkü gibi kalır
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: cikarim
kavramlar: [bildirim]
karar-veren: claude
```
Bildirimde soru sorulamaz; tek seferlik hatırlatıcının "Yaptım"ı bağlı görevi bitirir (K-0037/m01). Uygulama içindeki her tik m03'e uyar.

## g01 - Kullanıcı her başlığın altında yapılanı ve yapılmayanı birlikte görmek ister
```yaml
tur: g
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
```
İstek 2026-12-07 sohbetinden; düzen üç çizim arasından seçildi (2026-12-30). Beyinde 14 proje, 50 açık görev var, 21'i koşul bekliyor.

## b01 - Her tik bir dokunuş fazla ister, gizleme iki yerde yapılır
```yaml
tur: b
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
```
Beyinde gizli işaretlenen proje, uygulamada da gizlenene kadar görünür.

## r01 - Proje kartları ve ayrı proje sayfası
```yaml
tur: r
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
yeniden-ac: "Bir projede görev sayısı tek ekranda okunmayacak kadar artarsa"
karar-veren: kullanici
```
Göreve ulaşmak için bir adım fazla ister.

## r02 - Aciliyete göre tek görev listesi
```yaml
tur: r
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
yeniden-ac: "Görevlerin çoğu tarihli olursa"
karar-veren: kullanici
```
Proje bütünlüğü kaybolur; görevlerin çoğunda tarih yok (50 açık görevin 6'sında bitiş var, 2026-12-30).

## r03 - Tikte görevi hep bitirmek ya da hep açık bırakmak
```yaml
tur: r
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
yeniden-ac: "Sorunun her tikte çıkması rahatsız ederse"
karar-veren: kullanici
```
İlki günlere yayılan işi yanlışlıkla kapatır, ikincisi biten görevi ayrıca kapattırır.

## r04 - Yalnız seçilen projeleri göstermek
```yaml
tur: r
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
yeniden-ac: "Uygulamaya kullanıcı dışında biri girerse"
karar-veren: kullanici
```
Yeni projenin açılması unutulursa görevleri kaçar.

## k01 - Ekranın düzeni
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m01
```
test: backend.Tests/IslerApiTests.cs::Projects_LateOnesFirst_ThenByWhatIsOpen_WithUnassignedTasksUnderDiger
test: backend.Tests/IslerSayfasiTests.cs::ThePage_ListsTheProjectsClosed_LateFirst_WithTheirTasksInside
kısmen: sınanmayan kısım mobil ekrandır

## k02 - Bölümler
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m02
```
test: backend.Tests/IslerApiTests.cs::AProject_HasOpenWaitingAndDoneApart_AndNoCancelledTask
kısmen: sınanmayan kısım mobil ekrandır

## k03 - Tikteki soru
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m03
```
test: backend.Tests/TikSecimiApiTests.cs::Bugunluk_OnATaskRow_ClosesOnlyToday_AndCanBeTakenBack
test: backend.Tests/TikSecimiApiTests.cs::Tamamen_OrNoChoice_FinishesTheTaskInTheBrain
test: backend.Tests/TikSecimiApiTests.cs::Bugunluk_OnATaskToDo_QuietsTodaysReminders_AndTakingItBackPutsThemWhereTheyWere
test: backend.Tests/TikSecimiApiTests.cs::Bugunluk_AfterTheTaskWasTakenOnAgain_ClosesTheNewToDo
test: backend.Tests/IslerSayfasiTests.cs::Bugun_AsksOnlyOnWhatHangsOnATask_AndTheAnswerGoesThrough
test: backend.Tests/IslerSayfasiTests.cs::Hatirlaticilar_AsksOnAOneOffTaskReminder
test: backend.Tests/IslerSayfasiTests.cs::Bildirimler_AsksOnAOneOffTaskReminder
kısmen: sınanmayan kısım mobil ekrandaki sorudur

## k04 - Gizleme
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m04
```
test: backend.Tests/GizliProjeApiTests.cs::Gizle_NoApiOrPageShowsTheProject_AndBringingItBackRestoresEverything
test: backend.Tests/GizliProjeApiTests.cs::Gizle_ClaudeInputsNotificationsAndTheWeeklySummary_NeverCarryTheProject
test: backend.Tests/GizliProjeApiTests.cs::Gizle_WhenTheHiddenListCannotBeRead_NothingComesOut
test: backend.Tests/GizliAdTests.cs::TheBrainsAnswer_MasksTheName
test: backend.Tests/GizliAdTests.cs::AStoredTextWithTheName_IsNotReadBack
test: backend.Tests/IslerSayfasiTests.cs::Gizle_TakesTheProjectOffThePage_AndGizlenenlerBringsItBack
test: backend.Tests/GercekBeyinOkumaTests.cs::AProjectHiddenInTheApp_LeavesEveryReadOfTheRealBrain_AndComesBack
kısmen: sınanmayan kısım mobil ekranlar ve telefonda önceden kurulmuş bildirimlerdir

## k05 - Bugüne alma
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m05
```
test: backend.Tests/IslerApiTests.cs::ATaskPutOnTodaysList_SaysSo_UntilItIsTakenOff
test: backend.Tests/TikSecimiApiTests.cs::BugundenCikar_TakesTheOpenToDosOfTheTaskOffTheDay_AndLeavesTheDoneOnes
test: backend.Tests/TikSecimiApiTests.cs::BugundenCikar_KeepsTheRemindersOfTheToDo_OnTheTask_AndTheyStillRing
test: backend.Tests/IslerApiTests.cs::ATaskWhoseDayHasCome_IsOnTodayWithoutAToDo_UnlessAToDoStandsForIt
test: backend.Tests/IslerSayfasiTests.cs::ATaskOnTodayByItsDay_SaysBugunde_WithoutAButton
test: backend.Tests/IslerSayfasiTests.cs::BugunAl_PutsTheTaskOnToday_AndTheSameButtonTakesItOff
kısmen: sınanmayan kısım mobil ekrandır

## k06 - Bildirimdeki tik
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m06
```
test: backend.Tests/GunYaptimApiTests.cs::Chain_AReminderDoneTicksItsToDo_AndFinishesItsTaskWhenTheToDoIsTiedToOne
