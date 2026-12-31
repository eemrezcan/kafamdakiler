---
kimlik: K-0047
baslik: "Yakala ekranı"
tur: karar
soru: "Yakalanan yazı ve fotoğraf ne zaman okunur, önerisi kurulunca ne olur?"
sonuc: kabul
kavramlar: [yakalama, öneri, fotoğraf]
diger-sorular: []
---

# K-0047 - Yakala ekranı

## m01 - Yakalama kaydedilince Claude kendiliğinden okur
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [yakalama, öneri]
karar-veren: kullanici
```
Bulduğu iş Öneriler bölümüne düşer (K-0044/m02); kendisi bir şey kurmaz. Günlük sınır vardır. Sınır dolunca ya da Claude'a ulaşılamayınca yakalama kaybolmaz, listede durur.

## m02 - Önerisi kurulan yakalama "İşlenenler" bölümüne geçer
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [yakalama]
karar-veren: kullanici
```
Oradan geri alınır. Önerisi yoksayılan ya da içinden iş çıkmayan yakalama listede kalır ve bilgisayardaki Claude'u bekler (K-0042/m03).

## m03 - Claude fotoğrafı da okur, istenirse kapatılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [fotoğraf, öneri]
karar-veren: kullanici
```
Kaydetmeden önce "Claude baksın" anahtarı kapatılabilir; açık başlar. Kapalı kaydedilen yakalamanın yazısı da fotoğrafı da Claude'a gitmez.

## m04 - Ses telefonda yazıya çevrilir, ses kaydı saklanmaz
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
kavramlar: [yakalama, ses]
karar-veren: claude
```
Kat 2 planındaki karar sürer; sunucuya ses gitmez.

## m05 - Yazma kutusu üstte, liste altında; web ve mobil aynı düzen
```yaml
tur: m
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
kavramlar: [yakalama]
karar-veren: kullanici
```

## g01 - Yakala'nın amacı aklındakini üç saniyede bırakıp devam etmektir
```yaml
tur: g
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
```
Düğmeye basmak ya da fotoğraftaki tarihi elle yazmak bu amacı bozar. İşlenen yakalama listede kalırsa liste hallolmuş işlerle dolar.

## g02 - Kaydedilen hemen kutunun altında görünür
```yaml
tur: g
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
```
Öbür ekranlarla aynı dil: girilen şey aynı ekranda, girildiği yerin altında listelenir.

## r01 - Önerinin yalnız düğmeyle çıkarılması
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
yeniden-ac: "Günlük sınır sık dolarsa ya da ilgisiz öneriler çoğalırsa"
karar-veren: kullanici
```
Daha az harcar, ama basılmayan yakalamanın içindeki iş orada kalır.

## r02 - Fotoğrafın Claude'a hiç gitmemesi
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
yeniden-ac: "Kullanıcı fotoğrafların Claude'a gitmesini istemezse"
karar-veren: kullanici
```
Duyuru ve fiş gibi fotoğraflarda tarih elle yazılır.

## r03 - Ekranda yalnız büyük bir yazma kutusu
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
yeniden-ac: "Liste yazmayı zorlaştırırsa"
karar-veren: kullanici
```
Liste ayrı sayfada kalır.

## r04 - Liste üstte, yazma kutusu altta
```yaml
tur: r
durum: guncel
tarih: 2026-12-31
dayanak: kullanici
yeniden-ac: "Telefonda kutuya üstte ulaşmak zor gelirse"
karar-veren: kullanici
```
En yeni kayıt altta kalır.

## b01 - Anahtarı kapatılmayan her yakalama Claude'a gider ve kredi harcar
```yaml
tur: b
durum: guncel
tarih: 2026-12-31
dayanak: cikarim
```
İşin yanında bir fikir de taşıyan yakalama, önerisi kurulunca "İşlenenler"e geçtiği için bilgisayardaki Claude'a kendiliğinden kalmaz.

## k01 - Kendiliğinden okuma ve günlük sınır
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m01
```
test: backend.Tests/YakalamaOkumaApiTests.cs::Saving_DoesNotCallClaude_AndTheReadingOpensSuggestions_FromAnOutsideSource
test: backend.Tests/YakalamaOkumaApiTests.cs::TheBackgroundReader_PicksUpWhatWaitsAtStart_AndSavingDoesNotWaitForClaude
test: backend.Tests/YakalamaOkumaApiTests.cs::TheDailyCap_LeavesTheRestWaiting_UntilTheNextDay
test: backend.Tests/YakalamaOkumaApiTests.cs::WithoutClaude_TheCaptureJustWaits
test: backend.Tests/YakalamaOkumaApiTests.cs::AFailedReading_IsTriedAgainLaterEachTime_AndEndsAsOkunamadi
test: backend.Tests/YakalaSayfasiTests.cs::AnUnreadableOne_CanBeTriedAgain
test: backend.Tests/YakalaSayfasiTests.cs::TheListAlone_IsWhatTheRefreshGets_AndNothingIsMarkedOnceAllIsRead
test: mobile/test/ui/yakala_screen_test.dart::while Claude reads the list is read again, and not once the screen is left
test: mobile/test/ui/yakala_screen_test.dart::"Yeniden dene" asks for another reading

## k02 - İşlenenler ve geri alma
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m02
```
test: backend.Tests/YakalamaOkumaApiTests.cs::Kur_TheCaptureIsDone_OnlyWhenNothingOfItWaits
test: backend.Tests/YakalamaOkumaApiTests.cs::Yoksay_KeepsTheCaptureInTheList_UnlessSomethingElseOfItWasSetUp
test: backend.Tests/YakalamaOkumaApiTests.cs::Undo_BringsTheCaptureBack_AndItIsNotReadAgain
test: backend.Tests/YakalamaOkumaApiTests.cs::IslendiAndGeriKoy_SayTheSameTwice_AndAPutBackCaptureIsNotReadAgain
test: backend.Tests/YakalaSayfasiTests.cs::Kur_OnTheRow_MovesTheCaptureToIslenenler_AndItComesBack
test: mobile/test/ui/yakala_screen_test.dart::a finished one comes back with "Geri koy"
test: mobile/test/data/yakalama_gonderim_test.dart::work offline, show at once and are sent in order

## k03 - Fotoğraf ve "Claude baksın" anahtarı
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m03
```
test: backend.Tests/YakalamaOkumaApiTests.cs::APhotoAlone_GoesToClaudeAsAPicture
test: backend.Tests/YakalamaOkumaApiTests.cs::APhotoThatCannotBeOpened_LeavesTheTextAlone_AndWithoutTextItIsOkunamadi
test: backend.Tests/YakalamaOkumaApiTests.cs::TheSwitchOff_NothingEverGoesToClaude
test: backend.Tests/YakalaSayfasiTests.cs::Save_PutsItAtTheTop_AndSaysWhetherClaudeGetsIt
test: backend.Tests/YakalaSayfasiTests.cs::APhoto_ShowsSmallAndBig_AndCanBeTakenOff
test: mobile/test/ui/yakala_screen_test.dart::a photo from the gallery is shown, kept offline and uploaded once
test: mobile/test/ui/yakala_screen_test.dart::with "Claude baksın" off it is sent so, and the switch is on again afterwards
test: mobile/test/data/yakalama_gonderim_test.dart::is queued with the capture and sent with it, on and off
kısmen: sınanmayan kısım telefonun gerçek kamerası ve galerisidir (platform eklentisi; testte seçici taklit edilir)

## k04 - Sesin telefonda yazıya dönmesi
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m04
```
test: mobile/test/ui/yakala_screen_test.dart::the words are added to what is written; typing stops the listening
test: mobile/test/ui/yakala_screen_test.dart::a refused microphone is said and the text can still be saved
kısmen: sınanmayan kısım gerçek mikrofon ve telefonun konuşma tanımasıdır (platform eklentisi; testte taklit dikte kullanılır)

## k05 - Kutunun üstte, listenin altta olması
```yaml
tur: k
durum: guncel
tarih: 2026-12-31
ilgili: m05
```
test: backend.Tests/YakalaSayfasiTests.cs::TheScreen_HasTheBoxFirst_WithTheCursorInIt_AndSaysWhenThereIsNothing
test: mobile/test/ui/yakala_screen_test.dart::the box is on top and the list under it, newest first
test: mobile/test/routing/gezinme_test.dart::tapping the tab leaves the box ready for writing
