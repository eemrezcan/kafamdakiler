---
kimlik: K-0048
baslik: "Spor ve kilo"
tur: karar
soru: "Antrenman ve kilo uygulamada nasıl tutulur, ne hazır gelir, neye sayılır?"
sonuc: kabul
kavramlar: [spor-kaydı, kilo, alışkanlık]
diger-sorular: []
---

# K-0048 - Spor ve kilo

## m01 - Spor ve kilo Alışkanlıklar altında "Ölçüm" bölümünde iki karttır
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı, kilo, alışkanlık]
karar-veren: claude
yerini-alan: K-0048/m15
```
Ana menü beş sekme kalır (K-0043). Kartlardan `/Spor` ve `/Kilo` ekranlarına gidilir; son kilo ve sıradaki gün karttan girilip başlatılabilir.

## m02 - Antrenman günleri tanımlanır, yeni antrenman setleriyle hazır gelir ve kullanıcı ağırlığı onaylayıp ilerler
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [spor-kaydı]
karar-veren: kullanici
```
Günün adı, sırası ve hareketleri (set sayısı, hedef tekrar alt-üst, ısınma seti) vardır. Set tek dokunuşla onaylanır; kilo değişince aynı hareketin onaylanmamış sonraki setlerine geçer. Aynı anda tek açık antrenman olur. Geçmiş bir antrenman "Gün olarak kaydet" ile güne çevrilir.

## m03 - Sıradaki gün sırayla döner, haftanın gününe bağlı değildir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
En son bitirilen günlü antrenmandan sonraki arşivsiz gün önerilir, sondan başa dönülür. Boş antrenman sırayı ilerletmez. Kullanıcı başka günü ya da boş antrenmanı da başlatabilir.

## m04 - Hazır gelen set yapılmış sayılmaz; geçmiş yalnız bitmiş antrenmanın onaylı setidir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
"Geçen sefer", grafik, kas grubu sayıları ve haftalık özet yalnız onaylı çalışma setlerini sayar; ısınma ve açık antrenman sayılmaz. Hacim kilo × tekrardır; kilo girilmeyen set (yalnız vücut ağırlığı, yalnız süre) hacme katılmaz.

## m05 - Doldurma ve "geçen sefer" aynı kaynaktan gelir ve tarihiyle yazılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Kaynak, bu antrenmandan önceki antrenmanlardan hareketi içeren aynı günün en sonuncusudur; yoksa hareketin herhangi en son antrenmanıdır. Aynı günde o sıradaki set yoksa hareketin son seti alınır; hiç yapılmamışsa kilo boş, tekrar hedefin altıdır. Geçmiş tarihli antrenman eklemek, düzeltmek ya da silmek bu değeri değiştirir.

## m06 - Ağırlık önerisi dokununca uygulanır, değer kendiliğinden değişmez
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Artır: son seferde planlanan bütün setler tek ağırlıkta hedefin üstüne ulaştıysa bir artış adımı yukarısı. Azalt: aynı günün son üç antrenmanı aynı en ağır kiloda ve her birinde alt hedefin altında set varsa bir adım aşağısı; "aynı kilo" şartı indirdikten sonra sayacı sıfırlar. Süre türünde öneri yoktur.

## m07 - Atlamak planı değiştirmez; gün yalnız istenince güncellenir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Antrenmanda hareket atlanır, bugünlük değiştirilir, sıraya alınır, eklenip çıkarılır. Hareket ya da set sayısı günden farklıysa bitirirken "Günü de güncelle" / "Yalnız bugün" sorulur; varsayılan yalnız bugündür. Atlanan ve arşivli hareket güncellenen günde eski set, tekrar ve sırasıyla kalır.

## m08 - Bitirirken onaysız set atılır; unutulan antrenman son setinde biter
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Onaylanmamış setlerin sayısı bitirmeden söylenir. Hiç onaylı set yoksa antrenman kaydedilmez. Son onaylı setten 60 dakikadan fazla geçtiyse bitiş o setin anıdır; saatler sonradan düzeltilebilir. Gün 05:00'te döner.

## m09 - Bağlantısız yapılıp biten antrenman tek istekte yazılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
İstemci kimlikleri kendisi üretir; bitmiş antrenmanı setleriyle gönderir. Bu yol açık antrenmana takılmaz ve ona dokunmaz; aynı kimlik açık duruyorsa yerine geçer; ikinci gönderim bir şey değiştirmez (K-0013).

## m10 - Hareketin türü, tek dambıl işareti, artış adımı ve kalıcı notu vardır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Tür: ağırlık + tekrar, vücut ağırlığı (istenirse ek kilo), süre (saniye, istenirse kilo). "Tek dambıl" hareketinde hacim iki katı sayılır. Süre hareketinde hedef saniyedir (1-3600), ötekilerde tekrar (1-100). Not her antrenmanda hareketin altında görünür.

## m11 - Kullanılmış hareket ve gün silinmez, arşivlenir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Antrenmanda ya da bir günde geçen hareket silinmez; seti olan hareketin türü değişmez. Antrenman yapılmış gün silinmez. Gün adı antrenmanda da saklanır, sonradan adı değişen gün geçmişi değiştirmez.

## m12 - Kilo günde bir ölçümdür; ana çizgi 7 günlük ortalamadır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [kilo]
karar-veren: claude
```
Aynı güne ikinci giriş üstüne yazar ve bunu söyler. Günlük ve haftalık tartı eşit desteklenir: başlıkta 7 günlük ortalama ve haftalık hız, K-0042/m06'daki trend dört haftanın haftalık ortalamalarıdır (iki haftadan az doluysa "yetersiz kayıt"). Hedef kilo isteğe bağlıdır. Öncekinden %5'ten çok sapan giriş web'de sorulur, engellenmez; API yazar ve önceki değeri döner.

## m13 - Spor ve kilo grafikleri web'de ve mobilde olur; dönem 1 ay, 3 ay, 6 ay, 1 yıl
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [spor-kaydı, kilo]
karar-veren: kullanici
```
1 ay ile açılır. Dört haftalık trend 1 ay görünümünün yanında özet olarak durur. Hesap sunucudadır; web ve mobil aynı cevabı çizer.

## m14 - Kas grubu başına haftalık set yalnız sayı olarak gösterilir
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Seçilen dönemin haftalık ortalaması ve bu hafta yazılır; "az" ya da "çok" hükmü ve hedef yoktur.

## m15 - Spor ve kilo, kullanıcının seçimiyle Alışkanlıklar altındaki "Ölçüm" bölümünde iki karttır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [spor-kaydı, kilo, alışkanlık]
karar-veren: kullanici
```
Ana menü beş sekme kalır (K-0043). Kartlardan `/Spor` ve `/Kilo` ekranlarına gidilir; son kilo ve sıradaki gün karttan girilip başlatılabilir.

## g01 - Salonda telefona en az dokunmak gerekir
```yaml
tur: g
durum: yerini-aldi
tarih: 2026-12-31
dayanak: kullanici
yerini-alan: K-0048/g02
```
Kullanıcının isteği: "günler tanımlayıp yeni antrenmanda hazır alanlar gelmeli, setleri tanımlı olmalı, ben sadece ağırlık kaydet ilerle demeliyim" (2026-12-31).

## g02 - Kullanıcı günleri bir kez tanımlamak, setleri hazır bulmak ve yalnız ağırlığı yazıp ilerlemek istedi
```yaml
tur: g
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
```
Sohbet, 2026-12-31. Salonda telefona en az dokunmak gerekir.

## b01 - Önce gün kurmak gerekir ve hazır değerler yanlışlıkla onaylanabilir
```yaml
tur: b
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
```
Gün kurulmadan hazır alan gelmez (boş antrenman yine başlatılabilir). Dolu gelen değer okunmadan onaylanırsa geçmiş yanlış olur; onay geri alınabilir ve geçmiş antrenman düzeltilebilir.

## r01 - Ağırlığın kendiliğinden artması
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
yeniden-ac: "Öneri her seferinde elle uygulanıyorsa"
karar-veren: claude
```
Yorgun ya da farklı aletle çalışılan günde yanlış değer hazır gelir; neden değiştiği görülmez.

## r02 - Haftanın gününe bağlı program
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
yeniden-ac: "Antrenmanlar sabit günlerde yapılmaya başlarsa"
karar-veren: claude
```
Kaçırılan gün programı kaydırır; sırayla dönmek bunu gerektirmez.

## r03 - "Bu antrenmanı tekrarla" düğmesi
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
yeniden-ac: "Gün tanımlamadan çalışmak olağan hale gelirse"
karar-veren: claude
```
Günler aynı işi yapıyor; iki yol aynı yere çıkardı. Yerine "Gün olarak kaydet" var.

## r04 - Setler arasında dinlenme sayacı
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
yeniden-ac: "Kullanıcı isterse"
karar-veren: kullanici
```
Tasarım sayaçsız hâliyle kaldı.

## k01 - Günler ve sıra
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m03
```
test: backend.Tests/SporHesapTests.cs::TheDaysTakeTurns
test: backend.Tests/SporApiTests.cs::TheDaysTakeTurns_InTheStateOfTheDay
test: backend.Tests/SporApiTests.cs::Days_AreAddedChangedOrderedAndArchived_AUsedOneStays

## k02 - Hazır antrenman ve onay
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m02
```
test: backend.Tests/SporApiTests.cs::StartingADay_BringsItsSetsReady_AndNothingCountsUntilConfirmed
test: backend.Tests/SporApiTests.cs::OnlyOneWorkoutIsOpen_AndTheSameClientIdReturnsIt
test: backend.Tests/SporSayfalariTests.cs::AWorkout_FromTheDayToTheHistory_WithoutJavaScript

## k03 - Sayılan setler
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m04
```
test: backend.Tests/SporApiTests.cs::TheChart_CountsConfirmedWorkingSetsOfFinishedWorkouts
test: backend.Tests/SporHesapTests.cs::Volume_IsWeightTimesReps_TwiceForOneDumbbell
test: backend.Tests/SporHesapTests.cs::Warmups_AreNotJudged

## k04 - Geçen sefer
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m05
```
test: backend.Tests/SporHesapTests.cs::TheSameDaysLastWorkout_ComesFirst_SetBySet
test: backend.Tests/SporHesapTests.cs::TwoWorkoutsOfOneDay_TheLaterOneWins
test: backend.Tests/SporHesapTests.cs::ADeletedWorkout_HandsItsPlaceToTheOneBefore
test: backend.Tests/SporApiTests.cs::APastWorkout_ChangesWhatLastTimeSays_AndMovingItAwayChangesItBack

## k05 - Öneri
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m06
```
test: backend.Tests/SporHesapTests.cs::AllSetsAtTheUpperTarget_WithOneWeight_SuggestsOneStepUp
test: backend.Tests/SporHesapTests.cs::ThreeWorkoutsInARowUnderTheLowerTarget_SuggestOneStepDown
test: backend.Tests/SporApiTests.cs::LastTime_FillsTheNextWorkout_AndACompleteOneSuggestsMore

## k06 - Gün güncelleme
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m07
```
test: backend.Tests/SporApiTests.cs::ChangesDuringAWorkout_ReachTheDayOnlyWhenAsked
test: backend.Tests/SporApiTests.cs::ASkippedExercise_DoesNotChangeTheDay_AndKeepsItsPlaceWhenTheDayIsUpdated

## k07 - Kilo
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m12
```
test: backend.Tests/KiloApiTests.cs::ASecondEntryOfADay_ReplacesTheNumber_AndSaysSo
test: backend.Tests/OlcumHesapTests.cs::Trend_OfAWeeklyWeighing_IsTheMeanOfTheFourWeeks_AndTheirDifference
test: backend.Tests/OlcumHesapTests.cs::Trend_WithLessThanTwoWeeks_IsNotEnough
test: backend.Tests/OlcumHesapTests.cs::ANumberMoreThanFivePercentAway_IsAskedAbout

## k08 - Grafikler
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m13
```
test: backend.Tests/OlcumHesapTests.cs::Period_StartsTheDayAfterTheSameDayMonthsAgo
test: backend.Tests/OlcumHesapTests.cs::Weeks_AndMonths_AreCutToThePeriodAtBothEnds
test: backend.Tests/SporHesapTests.cs::MuscleGroups_GetTheirWeeklyAverage_AndThisWeek
kısmen: mobil grafik ayrı iştir

## k09 - Bitirme
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m08
```
test: backend.Tests/SporApiTests.cs::Finishing_DropsUnconfirmedSets_AndAWorkoutWithoutAnyIsNotKept
test: backend.Tests/SporApiTests.cs::AForgottenWorkout_EndsAtItsLastSet_AndTheTimesCanBeCorrected

## k10 - Bağlantısız gönderim
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m09
```
test: backend.Tests/SporApiTests.cs::AWorkoutFinishedOffline_IsWrittenInOneRequest_BesideTheOpenOne
test: backend.Tests/SporApiTests.cs::AFinishedSend_TakesThePlaceOfTheSameOpenWorkout_AndNeedsAConfirmedSet
test: backend.Tests/SporApiTests.cs::TheSameIdTwiceInOneBody_IsRefused_NotAServerError

## k11 - Ölçüm bölümü
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m15
```
test: backend.Tests/SporSayfalariTests.cs::AWorkout_FromTheDayToTheHistory_WithoutJavaScript

## k12 - Hareket ayarları
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m10
```
test: backend.Tests/SporApiTests.cs::AnotherExerciseForToday_BringsItsOwnNumbers_UntilASetIsDone
test: backend.Tests/SporHesapTests.cs::ATimedSet_HoldsSeconds_AndTheTargetIsSeconds

## k13 - Silinmeyen kayıtlar
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m11
```
test: backend.Tests/SporApiTests.cs::AnExerciseInUse_IsNotDeletedAndKeepsItsType
test: backend.Tests/SporApiTests.cs::Days_AreAddedChangedOrderedAndArchived_AUsedOneStays

## k14 - Kas grubu sayıları
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m14
```
test: backend.Tests/SporHesapTests.cs::MuscleGroups_GetTheirWeeklyAverage_AndThisWeek

## m16 - Bir günde iki kez geçen hareketin her satırı kendi geçmişini okur
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [spor-kaydı]
karar-veren: claude
```
Hazır setler, "geçen sefer", öneri ve günü güncelleme satırın sırasıyla eşleşir: birinci satır birinciyi, ikinci satır ikinciyi okur. Geçmişte karşılığı olmayan satır birinciden başlar.

## k15 - Aynı hareket iki kez
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m16
```
test: backend.Tests/SporHesapTests.cs::AnExerciseDoneTwiceInOneWorkout_KeepsItsTwoRowsApart
test: backend.Tests/SporApiTests.cs::ADayWithTheSameExerciseTwice_StartsEachRowWithItsOwnSets_AndUpdatesEachRow
