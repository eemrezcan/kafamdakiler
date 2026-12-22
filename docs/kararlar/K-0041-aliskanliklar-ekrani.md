---
kimlik: K-0041
baslik: "Alışkanlıklar ekranı: web ve mobilde ortak düzen"
tur: karar
soru: "Alışkanlıklar ekranında web ve mobilde ne gösterilir, ne nerede durur?"
sonuc: kabul
kavramlar: [alışkanlık, arayüz, web, mobil, kronometre, sıralama]
diger-sorular: []
---

# K-0041 - Alışkanlıklar ekranı: web ve mobilde ortak düzen

## m01 - Güç karttan kalkar, son 7 gün iki tarafta da kartta görünür
```yaml
tur: m
durum: guncel
tarih: 2026-12-22
dayanak: kullanici
karar-veren: kullanici
```
Kartta sıklık, seri, bugünkü ilerleme, hızlı giriş ve son 7 gün durur. Güç yalnız detaydadır.

## m02 - Detayda gün ızgarası ve günlük miktar grafiği iki tarafta da olur, süre ve güç grafikleri kalkar
```yaml
tur: m
durum: guncel
tarih: 2026-12-22
dayanak: kullanici
karar-veren: kullanici
```
Raflı alışkanlıkta son oturumlar da iki tarafta gösterilir. Rafın yeri K-0024/m06.

## m03 - Ekleme sağ alttaki mor + ile yapılır, arşiv listenin en altındadır, düzenle, arşivle ve sil detayın ⋮ menüsündedir
```yaml
tur: m
durum: guncel
tarih: 2026-12-22
dayanak: kullanici
karar-veren: kullanici
```
Üst çubuktaki ekleme ve arşiv düğmeleri ile karttaki kalem kalkar. Tür, formun içinde seçilir.

## m04 - Kartlar basılı tutup sürükleyerek sıralanır, yeni alışkanlık sona eklenir
```yaml
tur: m
durum: guncel
tarih: 2026-12-22
dayanak: kullanici
karar-veren: kullanici
```
Sıra iki tarafta ve Bugün'deki halkalarda aynıdır; sona eklemeyi sunucu yapar.

## m05 - Kronometre yalnız mobildedir, web'de dakika elle girilir
```yaml
tur: m
durum: guncel
tarih: 2026-12-22
dayanak: kullanici
karar-veren: kullanici
```
Web ile mobil arasında ekran genişliğinden doğmayan tek fark budur.

## g01 - Web ve mobil tek uygulama gibi görünmelidir
```yaml
tur: g
durum: guncel
tarih: 2026-12-22
dayanak: kullanici
```
Kullanıcının ölçütü: iki taraf "farklı bir uygulama" hissi vermeyecek, Bugün ve Takvim ile aynı dili konuşacak. 2026-12-22'de aynı veriyle yapılan yan yana kontrolde ekleme, arşiv, raf, son 7 gün, grafikler ve son oturumlar iki tarafta farklıydı.

## k01 - Kartın içeriği test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m01
```
test: backend.Tests/AliskanlikSayfalariTests.cs::Card_ShowsFrequencyStreakValueAndSevenDays_ButNoStrengthAndNoPencil
test: mobile/test/ui/aliskanlik_karti_test.dart::header "Her gün · Seri 3", bar, amount and the buttons; no strength, no pencil
test: mobile/test/ui/aliskanlik_karti_test.dart::the last seven days, today on the right, as dots
test: mobile/test/ui/aliskanlik_liste_test.dart::offline, the dot of today and the section count follow the queued write

## k02 - Detayın bölümleri test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m02
```
test: backend.Tests/AliskanlikSayfalariTests.cs::Detail_HasThreeNumbers_TheDayGrid_TheAmountChart_AndTheLastFiveSessions
test: backend.Tests/AliskanlikSayfalariTests.cs::Detail_WithoutRecordsSaysSo_AndAYesNoHabitHasNoAmountChart
test: mobile/test/ui/aliskanlik_liste_test.dart::a shelf habit: stats, the shelf with its items and year, the days and the latest sessions, in order
test: mobile/test/ui/aliskanlik_liste_test.dart::a counter: the day map of the last five weeks and the chart, no shelf and no sessions
test: mobile/test/ui/aliskanlik_liste_test.dart::a yes/no habit has no chart; without any record there is one sentence instead

## k03 - Eklemenin, arşivin ve menünün yeri test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m03
```
test: backend.Tests/AliskanlikSayfalariTests.cs::Adding_IsThePlusButton_TheArchiveIsAtTheBottom_AndTheHeaderHasNoButtons
test: backend.Tests/AliskanlikSayfalariTests.cs::TheHabitPage_EditsArchivesAndDeletesFromItsMenu
test: mobile/test/ui/aliskanlik_liste_test.dart::the + button opens the new habit form
test: mobile/test/ui/aliskanlik_liste_test.dart::the archived habits as cards, with no + and no archive row; the back button returns
test: mobile/test/ui/aliskanlik_liste_test.dart::the menu: edit, archive and delete (the Sahip only)
test: mobile/test/routing/gezinme_test.dart::the + of Alışkanlıklar opens the new habit form as a bottom sheet; the old shelf address opens the habit

## k04 - Sıralama ve sona ekleme test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m04
```
test: backend.Tests/AliskanlikSayfalariTests.cs::Order_ASectionsCardsTradePlaces_TheOthersStay_AndAWrongListChangesNothing
test: backend.Tests/AliskanlikApiTests.cs::Reorder_ShowsInTheList
test: backend.Tests/AliskanlikApiTests.cs::Reorder_WithAWrongList_Is400_AndChangesNothing
test: backend.Tests/AliskanlikApiTests.cs::Sira_LeftOut_AppendsOnPost_AndIsKeptOnPut_SentValueIsWritten
test: backend.Tests/AliskanlikApiTests.cs::WebForm_AppendsANewHabit_AndKeepsItsPlaceOnEdit
test: mobile/test/ui/aliskanlik_liste_test.dart::a card moves inside its section; the server gets every habit and the other section keeps its place
test: mobile/test/ui/aliskanlik_liste_test.dart::offline the cards go back and a message says why
test: mobile/test/ui/aliskanlik_liste_test.dart::a refused order goes back too

## k05 - Kronometrenin web'de olmaması ayrıca sınanmaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m05
```
testlenemez: olmayan bir özelliktir, sınanacak davranış yok

## e01 - Alışkanlığa hatırlatıcı, spor ve kilo sonraya kalır
```yaml
tur: e
durum: guncel
tarih: 2026-12-22
tetik: "Alışkanlıklar ekranı bitip kullanıcı bu özelliklerden birini sıraya alınca"
```
Bu ekranın işine alınmadı.
