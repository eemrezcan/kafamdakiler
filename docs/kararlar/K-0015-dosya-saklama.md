---
kimlik: K-0015
baslik: "Yüklenen dosyalar wwwroot dışında, girişli uçtan"
tur: karar
soru: "Yüklenen dosyalar (vücut fotoğrafı vb.) nerede saklanır ve nasıl verilir?"
sonuc: kabul
kavramlar: [dosya-saklama, yükleme, wwwroot, policy, volume, fotoğraf]
tags: [karar]
---

# K-0015 - Yüklenen dosyalar wwwroot dışında, girişli uçtan

## m01 - Yüklenen dosyalar sunucu diskinde wwwroot dışında durur
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
karar-veren: kullanici
```
2026-10-29, kullanıcı. Dosyalar sunucu diskinde, `wwwroot` dışındaki bir klasörde durur.

## m02 - Klasörün yolu yapılandırmadan okunur, Docker'da volume olarak bağlanır
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [docker, yapılandırma]
karar-veren: kullanici
```
Klasörün yolu yapılandırmadan okunur (`Dosyalar:Klasor`); Docker'da bu klasör volume olarak bağlanır.

## m03 - Dosyalar yalnız girişli ve policy'li bir uçtan verilir
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [giriş, results-physicalfile]
karar-veren: kullanici
```
Dosyalar yalnız girişli ve policy'li bir uç noktadan verilir (`Results.PhysicalFile`).

## m04 - Veritabanında dosyanın kendisi değil bilgisi tutulur
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [veritabanı, guid-v7, timestamptz]
karar-veren: kullanici
```
Veritabanında dosyanın kendisi değil, bilgisi tutulur: Id (Guid v7, K-0013), disk yolu, içerik türü, boyut ve yükleme anı (`timestamptz`, K-0014).

## m05 - Diskteki adı sunucu Guid olarak üretir, kullanıcının gönderdiği ad diske yazılmaz
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [yol-aşımı]
karar-veren: kullanici
```
Diskteki adı sunucu Guid olarak üretir; kullanıcının gönderdiği ad diske yazılmaz.

## m06 - Yalnız jpg, png ve webp kabul edilir, dosya başına en çok 10 MB
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [dosya-türü, boyut-sınırı]
karar-veren: kullanici
```
Yalnız jpg, png ve webp kabul edilir, dosya başına en çok 10 MB.

## k01 - Dosyanın wwwroot dışında, yapılandırılan klasörde durması test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
test: backend.Tests/DosyaApiTests.cs::Upload_PutsTheFileInTheConfiguredFolderOutsideWwwroot_AndTheDatabaseKeepsOnlyItsInfo

## k02 - Klasörün yapılandırmadan okunması test edilir; Docker volume bağı sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m02
```
test: backend.Tests/DosyaApiTests.cs::Upload_PutsTheFileInTheConfiguredFolderOutsideWwwroot_AndTheDatabaseKeepsOnlyItsInfo
kısmen: sınanmayan kısım Docker'da klasörün volume olarak bağlanmasıdır; bu dağıtım dosyasının (deploy/compose.yaml) içeriğidir, testlenemez: sunucuda koşan kapsayıcı olmadan denenemez

## k03 - Dosyanın yalnız girişli uçtan verilmesi test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m03
```
test: backend.Tests/DosyaApiTests.cs::TheFile_IsServedOnlyToASignedInUser
kısmen: sınanmayan kısım policy'nin hangi izinleri istediğidir (alışkanlık ya da yakalama okuma izni); oturumsuz istek 401 alır, girişli Sahip dosyayı alır

## k04 - Veritabanında dosyanın yalnız bilgisinin tutulması test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m04
```
test: backend.Tests/DosyaApiTests.cs::Upload_PutsTheFileInTheConfiguredFolderOutsideWwwroot_AndTheDatabaseKeepsOnlyItsInfo

## k05 - Disk adının sunucu Guid'i olması test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m05
```
test: backend.Tests/DosyaApiTests.cs::Upload_PutsTheFileInTheConfiguredFolderOutsideWwwroot_AndTheDatabaseKeepsOnlyItsInfo

## k06 - Dosya türü ve boyut sınırı test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m06
```
test: backend.Tests/DosyaApiTests.cs::Jpg_Png_AndWebp_AreAccepted
test: backend.Tests/DosyaApiTests.cs::OtherTypes_AreRefused_WhateverTheNameAndContentTypeSay
test: backend.Tests/DosyaApiTests.cs::TheSizeLimit_Is10MB_ExactlyThatIsAccepted_OneByteMoreIsRefused

## g01 - wwwroot içindeki dosya girişsiz verilir, izin matrisi devreye girmez
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
kavramlar: [izin]
```
Q10: `wwwroot` içindeki dosyayı `UseStaticFiles` giriş istemeden verir; adresi bilen herkes görür ve K-0009'daki izin matrisi hiç devreye girmez. Adı gizlemek koruma değildir.

## g02 - Girişli uç her istekte izni kontrol eder, sunucu adı yol aşımını önler
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
```
Girişli uç, her istekte izni kontrol eder. Sunucunun ürettiği ad, yol aşımını (`../`) ve ad çakışmasını önler.

## r01 - wwwroot altında saklamak
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
Policy atlanır.

## r02 - Veritabanında bytea
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
Yedeği şişirir, sorguları yavaşlatır.

## r03 - Nesne depolama (S3 vb.)
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "Diskteki dosyalar için ayrı yedek gerekirse ya da tek sunucu yetmezse nesne depolama yeniden düşünülür."
karar-veren: kullanici
```
Bugünkü ölçekte gereksiz.

## b01 - Seçilenin bedeli belgede yazılmamış
```yaml
tur: b
durum: guncel
tarih: 2026-10-29
dayanak: bilinmiyor
```
bilinmiyor (arandı, 2026-12-02)
