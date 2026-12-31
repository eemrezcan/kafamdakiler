---
kimlik: K-0045
baslik: "Beyin bağı: görevler ve proje adları"
tur: karar
soru: "Uygulama beyinden ne okur, beyne ne yazar?"
sonuc: kabul
kavramlar: [beyin-bağlantısı, kapsam, arama, işler]
diger-sorular: []
---

# K-0045 - Beyin bağı: görevler ve proje adları

## m01 - Uygulama beyinden yalnız görevleri ve proje adlarını okur
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [beyin-bağlantısı]
karar-veren: kullanici
```
Okuma: `gorev liste --json` ve `proje liste --json`. Yazma değişmez: göreve bağlı yapılacak bitince `gorev bitir` (kanıt `onay:uygulama-<tarih>`), onaylanan öneri ya da İşler'den `gorev ekle`, haftalık ölçüm özeti (`aliskanliklar/haftalik/`). Bilgisayardaki Claude uygulamaya REST API ile Asistan rolüyle bağlanır. Beyin bu iş için değiştirilmez.

## m02 - Beyinde arama, not açma ve proje ayrıntısı uygulamadan kalkar
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [arama, kapsam]
karar-veren: kullanici
```
Ekranları, API uçları ve kodu silinir; eski adresleri İşler'e yönlenir. Bu sorular bilgisayarda Claude'a sorulur.

## m03 - İşler'de projeler ve görevler durur, arama durmaz
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
kavramlar: [işler]
karar-veren: kullanici
```
Görev beyinde kalır, uygulama gösterir ve bugüne çeker. İçeriğin ayrıntısı ekran yapılırken kararlaştırılır.

## m04 - Vakti gelen görev yalnız hatırlatılır, bittiğine kanıt aranmaz
```yaml
tur: m
durum: guncel
tarih: 2026-12-30
dayanak: cikarim
kavramlar: [beyin-bağlantısı]
karar-veren: claude
```
Kanıt arama devir kartını, proje günlüğünü ve repo commit'lerini okuyordu; ilk ikisi m02 ile, repo bağlantısı K-0042/m05 ile kapsam dışıdır. Görevi kendiliğinden kapatmak K-0044/m01'e de aykırıdır.

## g01 - Yeni beyin eski okuma komutlarını vermiyor ve kullanıcı bağı dar istiyor
```yaml
tur: g
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
```
Yeni beyinde `not oku` komutu yok, `proje goster` görev ve günlük döndürmüyor (ölçüm, 2026-12-30). Kullanıcı beyinde değişiklik yapılmasını istemedi; günlük işleyişini bozabilir (sohbet, 2026-12-30).

## r01 - Eksik okuma komutlarını beyne eklemek
```yaml
tur: r
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
yeniden-ac: "Uygulamada not okuma ya da beyinde arama yeniden istenirse"
karar-veren: kullanici
```
Her gün kullanılan araca, uygulamada kullanılmayan bir özellik için dokunulurdu.

## r02 - Beyin bağını tamamen koparmak
```yaml
tur: r
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
yeniden-ac: "Görevlerin asıl yeri uygulama olursa"
karar-veren: kullanici
```
Aynı görev hem beyinde hem uygulamada tutulurdu.

## b01 - Gizli projenin adı ve görevleri ayırt edilemiyor
```yaml
tur: b
durum: yerini-aldi
tarih: 2026-12-30
dayanak: olcum
yerini-alan: K-0046/m04
```
`proje liste` gizli işaretini vermiyor, `gorev liste` yalnız kendisi gizli olan görevi eliyor. Çözümü sunucu kurulumundan önce, İşler konuşulurken kararlaştırılır.

## b02 - Not okumak ve beyinde aramak için bilgisayar gerekir
```yaml
tur: b
durum: guncel
tarih: 2026-12-30
dayanak: kullanici
```
Telefonda bu soruların karşılığı yoktur.

## k01 - Dar bağın sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m01
```
test: backend.Tests/BeyinOkumaTests.cs::TheReads_AskTheBrainOnlyForTasksAndProjectNames
test: backend.Tests/GercekBeyinOkumaTests.cs::Tasks_NeverIncludeTheHiddenOne

## k02 - Kalkan ekranların ve uçların sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m02
```
test: backend.Tests/YonetimApiTests.cs::RemovedEndpoints_AreGone
test: backend.Tests/MenuSayfalariTests.cs::AnOldAddress_LeadsToWhatTookItsPlace
test: mobile/test/routing/gezinme_test.dart::$eski leads to $yeni

## k03 - İşler ekranı
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m03
```
test: backend.Tests/IslerSayfasiTests.cs::ThePage_ListsTheProjectsClosed_LateFirst_WithTheirTasksInside
test: backend.Tests/IslerSayfasiTests.cs::BugunAl_PutsTheTaskOnToday_AndTheSameButtonTakesItOff
kısmen: sınanmayan kısım mobil ekrandır

## k04 - Yalnız hatırlatmanın sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-30
ilgili: m04
```
test: backend.Tests/TekBildirimHattiTests.cs::AHighPriorityTask_IsOnlyRemindedOnce_AndNotAgainTheSameDay
test: backend.Tests/TekBildirimHattiTests.cs::AGorevKapatSuggestionLeftFromBefore_DoesNotSilenceTheTask
