---
kimlik: K-0016
baslik: "Testler xUnit ile, önce saf hesap kuralları"
tur: karar
soru: "Backend nasıl test edilir, Faz 1'de neyin testi yazılır?"
sonuc: kabul
kavramlar: [test, xunit, saf-hesap-kuralları, sınır-durumları, assert]
tags: [karar]
---

# K-0016 - Testler xUnit ile, önce saf hesap kuralları

### Yeniden açma koşulu

API uçlarının (policy, 401/403) testi gerektiğinde `WebApplicationFactory` ve gerçek Postgres için Testcontainers eklenir; bu yeni bir karar olur.

## m01 - Testler backend.Tests projesinde xUnit ile yazılır ve dotnet test ile koşar
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
karar-veren: kullanici
```
2026-10-29, kullanıcı. Testler `backend.Tests` projesinde xUnit ile yazılır ve `dotnet test` ile koşar.

## m02 - Faz 1'de saf hesap kuralları test edilir
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [faz-1]
karar-veren: kullanici
```
Faz 1'de saf hesap kuralları test edilir: 1RM, geçen haftanın seti, günlük sayfa, ayın son günü, alışkanlık gücü.

## m03 - Her kuralın sınır durumları Theory ve InlineData ile sınanır
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [theory]
karar-veren: kullanici
```
Her kural için sınır durumları da (30 çeken ay, artık yılın şubatı gibi) `[Theory]` + `[InlineData]` ile sınanır.

## m04 - Kontrol için xUnit'in kendi Assert'i kullanılır
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
karar-veren: kullanici
```
Kontrol için xUnit'in kendi `Assert`'i kullanılır.

## k01 - Test projesinin kendisi sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
testlenemez: hükmün konusu testlerin yazıldığı ve koşulduğu düzendir (backend.Tests, xUnit, dotnet test); düzen bozulursa hiçbir test koşmaz ve kapı kırmızı olur, ayrı bir sınanacak davranış yoktur

## k02 - Faz 1 saf hesap kurallarının testi kısmen vardır
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m02
```
test: backend.Tests/AliskanlikHesapTests.cs::Guc_AlwaysDone_ApproachesOneAndNeverExceedsIt
test: backend.Tests/HatirlaticiHesapTests.cs::Sonraki_Monthly_From30th_GivesFebruaryEnd
kısmen: sınanmayan kısım 1RM, geçen haftanın seti ve günlük sayfa kurallarıdır; bu kurallar kodda yok (spor kaydı özelliği yapılmamış), ayın son günü ve alışkanlık gücü kuralları var ve sınanıyor

## k03 - Sınır durumlarının Theory ve InlineData ile sınanması test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m03
```
test: backend.Tests/HatirlaticiHesapTests.cs::Sonraki_Monthly_From31st_UsesTheLastDayOfShortMonths
test: backend.Tests/HatirlaticiHesapTests.cs::Sonraki_Yearly_From29Feb_UsesTheLastDayOfFebruary
test: backend.Tests/AliskanlikHesapTests.cs::AliskanlikGunu_IsMovedBackBeforeFiveInIstanbul

## k04 - Assert kullanımı sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m04
```
testlenemez: xUnit'in kendi Assert'ini kullanmak yazım tercihidir; başka bir assertion kütüphanesi eklenmesi bağımlılık listesinde (Kafamdakiler.Tests.csproj) görünür, çalışma zamanı davranışı yoktur

## g01 - Saf fonksiyonlar veritabanı ve HTTP gerektirmeden hızlı koşar, hata sınırda çıkar
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
```
Saf fonksiyonların girdisi ve çıktısı bellidir; veritabanı ve HTTP gerektirmeden hızlı koşarlar. Hata en çok sınır durumlarında çıkar (Q11).

## g02 - xUnit yaygın ve hazır gelir, ek kontrol kütüphanesi gerekmez
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
```
xUnit, .NET şablonlarında yaygın ve hazır gelen seçenektir (K-0006). Ek kontrol kütüphanesine bugün ihtiyaç yoktur (K-0008).

## r01 - FluentAssertions
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
8. sürümden beri ticari lisans ister, `Assert` yeterlidir.

## r02 - NUnit, MSTest
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
İşlevleri denk; xUnit daha yaygın.

## b01 - Seçilenin bedeli belgede yazılmamış
```yaml
tur: b
durum: guncel
tarih: 2026-10-29
dayanak: bilinmiyor
```
bilinmiyor (arandı, 2026-12-02)
