---
kimlik: K-0024
baslik: "Arayüzün yeniden yapısı (mobil ve web)"
tur: karar
soru: "Uygulamanın bilgi mimarisi ve gezinmesi nasıl olsun?"
sonuc: kabul
kavramlar: [arayüz, bilgi-mimarisi, gezinme, bugün, takvim, asistan, alışkanlık]
tags: [karar]
---

# K-0024 - Arayüzün yeniden yapısı (mobil ve web)

Kapsamı bölündü, devamı K-0037, K-0038. Bu kayıtta kalan maddeler yerinde durur; taşınan maddelerin metni yeni kayıtlardadır (2026-11-27).

Kullanıcı, 2026-11-10. Maket: `docs-yerel/planlar/maket/index.html`, gerekçeli taslak: `docs-yerel/planlar/ui-vizyon.md` (iş bitince silinir; özü bu karardadır).

## m01 - Uygulama dört fiil üzerine kurulur, her biri tek yerde
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [söyle, yap, planla, izle, beyin-okuma]
karar-veren: kullanici
yerini-alan: K-0043/m01
```
**Dört fiil, her biri tek yerde.** Söyle (Asistan), Yap (Bugün), Planla (Takvim), İzle (Alışkanlıklar). Beyin okuma ikincil.

## m02 - Mobilde alt menü Bugün, Takvim, Asistan, Alışkanlıklar, Beyin olur
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [alt-menü, bildirim-merkezi, arama, web, mobil]
karar-veren: kullanici
yerini-alan: K-0043/m01
```
**Gezinme.** Mobilde alt menü: Bugün · Takvim · ortada belirgin Asistan · Alışkanlıklar · Beyin. Üst sağda 🔔 Bildirimler ve profil. Arama yalnız Beyin'de. Hatırlatıcılar, Gelen ve "Daha fazla" sekmeleri kalkar; içerikleri Takvim'e, Asistan'a ve profil sayfasına dağılır. Web aynı yapıyı kendi düzeninde izler.

## m03 - Hatırlatıcı görevin özelliğidir, yaptım ikisini birlikte kapatır
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [yaptım, veri-sahipliği, birleşik-liste]
karar-veren: kullanici
yerini-alan: K-0037/m01
```
Kapsamı bölündü: bu madde K-0037/m01 olarak taşındı.

## m04 - Bugün asistan özeti, gün yükü ve birleşik yapılacaklar listesini taşır
```yaml
tur: m
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [gün-yükü, devret, alışkanlık-şeridi]
karar-veren: kullanici
```
**Bugün.** Üstte asistanın kısa özeti ve gün yükü (açık işlerin tahmini ile günlük kapasite; aşınca devret, azsa boşluk). Dünden kalanlar, alışkanlık şeridi, birleşik yapılacaklar listesi. Yaklaşanlar ve zaman çizelgesi kartları kalkar.

## m05 - Asistan tek akıştır, kullanıcının girdisinden doğan geri alınabilir işleri sormadan yapar
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [geri-al, onay-kuyruğu, yakala, gelen, brifing, izin-kipi, dış-kaynak]
karar-veren: kullanici
yerini-alan: K-0038/m01
```
Kapsamı bölündü: bu madde K-0038/m01 olarak taşındı.

## m06 - Raflı alışkanlığın detayı rafı içerir, okudum kaydı tek alt sayfadadır
```yaml
tur: m
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [alışkanlık, raf, okudum]
karar-veren: kullanici
```
**Alışkanlıklar.** Raflı alışkanlığın detayı rafı içerir. "Okudum" kaydı tek alt sayfada: kitap, sayfa, süre.

## m07 - Projeler şimdilik Beyin sekmesinde yalnız okunur
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [projeler]
karar-veren: kullanici
yerini-alan: K-0043/m03
```
**Projeler** şimdilik Beyin sekmesinde yalnız okunur; işlevli hali ayrı iş.

## m08 - Tema korunur, değişen deneyim ve yapıdır
```yaml
tur: m
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [tema, k-0022]
karar-veren: kullanici
```
**Tema korunur.** Renkler, yazı tipi ve genel görünüş (K-0022) değişmez; değişen deneyim ve yapıdır.

## m09 - Dört faz birlikte yazılır, main'e birleştirme kullanıcının telefondaki denemesinden sonra olur
```yaml
tur: m
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
kavramlar: [uygulama-planı, sonnet-işçileri, ui-yeniden, merge]
karar-veren: kullanici
```
**Uygulama.** Dört faz (arayüz, görev-hatırlatıcı verisi, asistan akışı, web) birlikte yazılır; `h/ui-yeniden` dalında, Sonnet işçileri yazar, Opus denetler ve arayüzü son elden geçirir. Main'e birleştirme kullanıcı telefonda denedikten sonra, onayıyla.

## k01 - Görev ile hatırlatıcı zincirinin testleri
```yaml
tur: k
durum: yerini-aldi
tarih: 2026-11-10
yerini-alan: K-0037/k01
```
Kapsamı bölündü: bu madde K-0037/k01 olarak taşındı.

## k02 - Bugün ve Takvim görünümlerinin testleri
```yaml
tur: k
durum: guncel
tarih: 2026-11-10
```
m02 ve m04: `backend.Tests/GunGorunumuApiTests.cs` (gün görünümü ve dünden kalanlar), `backend.Tests/TakvimAraligiApiTests.cs` (takvimin aralık görünümü), `backend.Tests/BugunSayfasiTests.cs` (web menüsü ve Bugün sayfası), `backend.Tests/GunSayfalariTests.cs` (Bugün'ün tek listesi, Takvim, gün kapasitesi).

## k03 - Asistan akışının testleri
```yaml
tur: k
durum: yerini-aldi
tarih: 2026-11-10
yerini-alan: K-0038/k01
```
Kapsamı bölündü: bu madde K-0038/k01 olarak taşındı.

## k04 - Dört fiil ve beş sekmenin sırası test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
test: mobile/test/routing/gezinme_test.dart::five tabs in the agreed order; the Asistan is the round button in the middle
test: backend.Tests/BugunSayfasiTests.cs::TheTopMenu_HasTheFiveEntriesInOrder_AndTheProfileMenuTheRest
test: backend.Tests/BugunSayfasiTests.cs::TheApprovalPointer_IsOnTheInboxOnlyWhileSomethingWaits_AndNoLongerOnBugun
test: backend.Tests/BugunSayfasiTests.cs::TheHabitsPage_IsOnlyHabits_TheBriefingAndTheTimelineAreGone
kısmen: sınanmayan kısım 'her biri tek yerde' ilkesinin geneli; yalnız onay işaretçisinin Bugün'de, brifing ve zaman çizelgesinin Alışkanlıklar sayfasında olmaması sınanır

## k05 - Mobil alt menü ve üst bar test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m02
```
test: mobile/test/routing/gezinme_test.dart::five tabs in the agreed order; the Asistan is the round button in the middle
test: mobile/test/routing/gezinme_test.dart::tabs are switched in the order of the bar
test: mobile/test/routing/gezinme_test.dart::every tab has the bell and the profile button; search is in the top bar of none (it is on the Beyin tab itself)
test: backend.Tests/BugunSayfasiTests.cs::TheTopMenu_HasTheFiveEntriesInOrder_AndTheProfileMenuTheRest
kısmen: sınanmayan kısım kaldırılan sekmelerin (Gelen, Daha fazla) içeriklerinin Asistan ve profil sayfasına dağılışının tamamı

## k06 - Bugün özeti, gün yükü ve birleşik liste test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m04
```
test: backend.Tests/GunSayfalariYapilacakTests.cs::Bugun_Opens_WithTheSummaryCard_TheDaysWeight_AndTheNewItemFormsFields
test: backend.Tests/GunSayfalariYapilacakTests.cs::Bugun_TheWeightWord_FollowsTheCapacity_AndAFullDayOffersToCarrySomeOver
test: backend.Tests/GunSayfalariYapilacakTests.cs::Bugun_WhatYesterdayLeft_CanBeTakenToday_OrLetGo
test: backend.Tests/BugunSayfasiTests.cs::Home_IsTodaysPage_WithTheDaysSummaryCard_AndNeedsNoBrainForItsOwnToDos
test: backend.Tests/BugunSayfasiTests.cs::Home_ListsALateReminderInTheOneList_AndTodaysHabits_ButAnotherDayDoesNot
kısmen: sınanmayan kısım 'Yaklaşanlar' ve 'zaman çizelgesi' kartlarının Bugün'de olmaması; yalnız 'Yaklaşan hatırlatıcılar' başlığının olmaması sınanır

## k07 - Raflı alışkanlığın detayı ve okuma kaydı test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m06
```
test: backend.Tests/GunSayfalariTests.cs::ShelfHabit_ShowsItsShelfOnItsOwnPage_AndTheOldShelfAddressRedirectsThere
test: backend.Tests/GunSayfalariTests.cs::ReadingLog_FromTheModal_AddsASession_AndComesBackToTheShelf
test: mobile/test/ui/okuma_kaydi_test.dart::saving queues the session with the start position and the minutes, closes the sheet and says so
test: mobile/test/ui/aliskanlik_liste_test.dart::a shelf habit: stats, the shelf with its items and year, the days and the latest sessions, in order

## k08 - Projelerin Beyin sekmesinde listelenmesi test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m07
```
test: mobile/test/routing/gezinme_test.dart::the projects are listed on the tab itself: a row opens the project, back returns to the tab
test: backend.Tests/GunSayfalariTests.cs::Beyin_HasTheSearchOnTop_AndTheProjectsBelow
kısmen: sınanmayan kısım 'yalnız okunur' (proje üzerinde yazma yolunun olmaması); testler yalnız listelemeyi ve açmayı sınar

## k09 - Temanın korunması ayrı bir davranış değildir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m08
```
testlenemez: değişmezlik kısıtıdır (renk, yazı tipi ve görünüş bu işte değişmez); kendi başına sınanacak davranış yok, ayrıntısı K-0022 hükümleridir

## k10 - Dört fazın yazılması ve birleştirme sırası sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m09
```
testlenemez: süreç hükmü (dal, kimin yazdığı ve kullanıcının telefonda denedikten sonra onayıyla birleştirme); kodda sınanacak davranış yok

## g01 - Kullanıcı uygulamayı kullanması zor buldu
```yaml
tur: g
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
```
Kullanıcı uygulamayı kullanması zor buldu: her şey her yerde, Bugün bir çorba, görevler ile hatırlatıcılar birbirinden habersiz, yapay zekâ özellikleri beş ayrı ekrana dağılmış ve her biri seçim istiyor.

## g02 - Kök nedenler: modül modül büyüme, veri sahipliğinin arayüze sızması, ekran ekran yapay zekâ
```yaml
tur: g
durum: guncel
tarih: 2026-11-10
dayanak: cikarim
kavramlar: [veri-sahipliği, k-0023]
```
Kök nedenler: modül modül büyüyüp ekran tasarımı yapılmaması, kafamdakiler:K-0023'teki veri sahipliği ayrımının arayüze sızması, yapay zekânın ekran ekran eklenmesi. Veri sahipliği kararı doğru kalır; arayüz onu gizler.

## r01 - Görev ile hatırlatıcının yalnız görünümde birleşmesi
```yaml
tur: r
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
yerini-alan: K-0037/r01
```
Kapsamı bölündü: bu madde K-0037/r01 olarak taşındı.

## r02 - Hatırlatıcıyı beyne taşımak
```yaml
tur: r
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
yerini-alan: K-0037/r02
```
Kapsamı bölündü: bu madde K-0037/r02 olarak taşındı.

## r03 - Hepsini uygulamanın veritabanına taşımak
```yaml
tur: r
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
yerini-alan: K-0037/r03
```
Kapsamı bölündü: bu madde K-0037/r03 olarak taşındı.

## r04 - Sol üstte hamburger çekmeceyle ana gezinme
```yaml
tur: r
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "Kullanıcı yeni yapıyı telefonda bir hafta kullandıktan sonra bir fiilin yerini yanlış bulursa ya da asistanın sormadan yaptığı işlerde geri alma sık gerekiyorsa (yetki sınırı yeniden konuşulur)."
karar-veren: kullanici
```
Her iş bir dokunuş uzar, ne nerede görünmez.

## r05 - Her şeyin yalnız asistandan yapıldığı tek ekran
```yaml
tur: r
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "Kullanıcı yeni yapıyı telefonda bir hafta kullandıktan sonra bir fiilin yerini yanlış bulursa ya da asistanın sormadan yaptığı işlerde geri alma sık gerekiyorsa (yetki sınırı yeniden konuşulur)."
karar-veren: kullanici
```
M04 (mobilden CRUD) ve M08 (ekranlar arası gezinme) gösterilemez, asistan hata yapınca kaçış yolu kalmaz.

## r06 - Asistanın her şeyi onaya sorması
```yaml
tur: r
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "Kullanıcı yeni yapıyı telefonda bir hafta kullandıktan sonra bir fiilin yerini yanlış bulursa ya da asistanın sormadan yaptığı işlerde geri alma sık gerekiyorsa (yetki sınırı yeniden konuşulur)."
karar-veren: kullanici
yerini-alan: K-0038/r01
```
Kapsamı bölündü: bu madde K-0038/r01 olarak taşındı.

## r07 - Asistanın dış kaynak dahil tam özerk olması
```yaml
tur: r
durum: yerini-aldi
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
yerini-alan: K-0038/r02
```
Kapsamı bölündü: bu madde K-0038/r02 olarak taşındı.

## r08 - Projeleri şimdi işlevli yapmak ya da tamamen kaldırmak
```yaml
tur: r
durum: guncel
tarih: 2026-11-10
dayanak: kullanici
yeniden-ac: "Arayüz revizyonu bittikten sonra projelerin gerçek işlevi (proje panosu, ilerleme, asistana proje işi verme) ayrı iş olarak tasarlanır. Seçenek açıklaması çıkarımdır, seçim kullanıcıdan (kullanıcı, sohbet, 2026-11-10)."
karar-veren: kullanici
```
Revizyonu uzatır ya da web ile mobil ayrışır.

## b01 - Seçilenin bedeli belgede yazılmamış
```yaml
tur: b
durum: guncel
tarih: 2026-11-10
dayanak: cikarim
```
Projelerin gerçek işlevi (proje panosu, ilerleme, asistana proje işi verme) bu revizyondan sonra ayrı iş olarak tasarlanır; şimdilik yalnız okunur. Seçenek açıklaması çıkarımdır, seçim kullanıcıdan (kullanıcı, sohbet, 2026-11-10).
