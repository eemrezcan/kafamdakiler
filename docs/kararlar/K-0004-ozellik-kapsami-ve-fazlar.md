---
kimlik: K-0004
baslik: "Üç faz ve Faz 1 kapsamı"
tur: karar
soru: "Kapsam kaç fazdır ve Faz 1 hangi özellikleri kapsar?"
sonuc: kabul
kavramlar: [kapsam, fazlar, faz-1, ödev, web, mobil]
tags: [karar]
---

# K-0004 - Üç faz ve Faz 1 kapsamı

Kapsamı bölündü, devamı K-0027, K-0028. Bu kayıtta kalan maddeler yerinde durur; taşınan maddelerin metni yeni kayıtlardadır (2026-11-27).

### Yeniden açma koşulu

Faz 1 teslimden önce yetişmeyecek gibi görünürse kapsam yeniden kırpılır.

## m01 - Kapsam üç fazdır, maddeler gereksinimler.md içindedir
```yaml
tur: m
durum: guncel
tarih: 2026-10-15
dayanak: kullanici
kavramlar: [gereksinimler]
karar-veren: kullanici
```
2026-10-15, kullanıcı. Kapsam üç fazdır; maddeler `docs/rehber/gereksinimler.md` içinde.

## m02 - Faz 1 iki ödevi karşılar ve belirli özellikleri kapsar
```yaml
tur: m
durum: guncel
tarih: 2026-10-15
dayanak: kullanici
kavramlar: [faz-1, ödev, spor-kaydı, kilo, hızlı-not]
karar-veren: kullanici
```
Faz 1 iki ödevi karşılar: spor kaydı (geçen hafta, dinlenme sayacı, rekor, 1RM; antrenman girişi çevrimdışı), görev ve söz, tekrarlayan hatırlatıcı (tek seferlik, aylık, yıllık), kitap ve okuma serisi, haftalık kilo ve trend, hızlı not (yazı, fotoğraf, ekran görüntüsü), giriş (tek insan kullanıcı; Sahip ve Asistan rolleri, K-0009), deploy.

## m03 - Web yönetim ve analiz içindir, mobil günlük giriş içindir
```yaml
tur: m
durum: guncel
tarih: 2026-10-15
dayanak: kullanici
kavramlar: [web, mobil]
karar-veren: kullanici
```
Web yönetim ve analiz içindir, mobil günlük giriş içindir.

## m04 - Uygulama kullanıcının ikinci beyninin telefondaki yüzüdür
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [kişisel-bilgi-yönetimi, alışkanlık, spor, kilo]
karar-veren: kullanici
yerini-alan: K-0027/m01
```
Kapsamı bölündü: bu madde K-0027/m01 olarak taşındı.

## m05 - Yakala, Gelen kutusu, Projeler, Günler ve Arama modülleri eklenir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [gelen-kutusu, projeler, günler, arama, beynime-sor, paylaş-menüsü]
karar-veren: kullanici
yerini-alan: K-0027/m02
```
Kapsamı bölündü: bu madde K-0027/m02 olarak taşındı.

## m06 - Haftalık sıra yazılır ve yetişmeyen kısım ders sonrasında sürer
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [haftalık-sıra, gösterim, widget]
karar-veren: kullanici
yerini-alan: K-0027/m03
```
Kapsamı bölündü: bu madde K-0027/m03 olarak taşındı.

## m07 - Yakalama ders için de tam CRUD varlığıdır
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [crud, ders]
karar-veren: kullanici
yerini-alan: K-0027/m04
```
Kapsamı bölündü: bu madde K-0027/m04 olarak taşındı.

## m08 - Haftalık bölme kalkar, sıra bağımlılığa göredir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-04
dayanak: kullanici
kavramlar: [bağımlılık-sırası]
karar-veren: kullanici
yerini-alan: K-0027/m05
```
Kapsamı bölündü: bu madde K-0027/m05 olarak taşındı.

## m09 - Modüller dört kata ayrılır
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-04
dayanak: kullanici
kavramlar: [kat-1, kat-2, kat-3, kat-4]
karar-veren: kullanici
yerini-alan: K-0027/m06
```
Kapsamı bölündü: bu madde K-0027/m06 olarak taşındı.

## m10 - Kendiliğinden gelen veri, gerçek kullanım, bütçe sınırı ve gizli notlar ilkeleri geçerlidir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-04
dayanak: kullanici
kavramlar: [gizli-not, bütçe-sınırı, öğrenme-kipi]
karar-veren: kullanici
yerini-alan: K-0027/m07
```
Kapsamı bölündü: bu madde K-0027/m07 olarak taşındı.

## m11 - Kat 1'e paylaşımdan yakalama, kısayol, widget ve sürüm uyumu eklenir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-06
dayanak: kullanici
kavramlar: [paylaşımdan-yakalama, uygulama-kısayolu, widget, sürüm-uyumu]
karar-veren: kullanici
yerini-alan: K-0027/m08
```
Kapsamı bölündü: bu madde K-0027/m08 olarak taşındı.

## d01 - Konum, ilgili notlar, kaydırarak ayıklama ve cihaz oturumları havuzda kalır
```yaml
tur: d
durum: yerini-aldi
tarih: 2026-11-06
kavramlar: [özellik-havuzu]
yerini-alan: K-0027/d01
```
Kapsamı bölündü: bu madde K-0027/d01 olarak taşındı.

## m12 - Ölçü sekreter çekirdeğine kayar: uygulama kullanılacak ikinci beyin ve sekreterdir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [sekreter-çekirdeği, ölçü-değişikliği]
karar-veren: kullanici
yerini-alan: K-0028/m01
```
Kapsamı bölündü: bu madde K-0028/m01 olarak taşındı.

## m13 - Kat 1'e veri gösteren ana ekran widget'ı eklenir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [widget]
karar-veren: kullanici
yerini-alan: K-0028/m02
```
Kapsamı bölündü: bu madde K-0028/m02 olarak taşındı.

## m14 - Kat 2'ye onay kuyruğu, izin kipi, sabah brifingi, sesten iş çıkarma, ısrarlı hatırlatma, tek zaman çizelgesi ve Google Takvim eklenir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [izin-kipi, sabah-brifingi, sesten-iş-çıkarma, ısrarlı-hatırlatma, zaman-çizelgesi, google-takvim]
karar-veren: kullanici
yerini-alan: K-0028/m03
```
Kapsamı bölündü: bu madde K-0028/m03 olarak taşındı.

## m15 - Kat 3'e Gmail salt okunur bağlantısı ve kredi kartı ekstresinden finans takibi eklenir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [gmail, finans, ekstre, abonelik, taksit]
karar-veren: kullanici
yerini-alan: K-0028/m04
```
Kapsamı bölündü: bu madde K-0028/m04 olarak taşındı.

## m16 - Kat 4'e Google Drive ve mail yanıtı taslağı eklenir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [google-drive, mail-taslağı]
karar-veren: kullanici
yerini-alan: K-0028/m05
```
Kapsamı bölündü: bu madde K-0028/m05 olarak taşındı.

## d02 - Türkçe doğal dille tarih, Geçmişten bugün kartı ve hızlı ayar kutucuğu havuzda kalır
```yaml
tur: d
durum: yerini-aldi
tarih: 2026-11-07
kavramlar: [özellik-havuzu]
yerini-alan: K-0028/d01
```
Kapsamı bölündü: bu madde K-0028/d01 olarak taşındı.

## m17 - Dış kaynaklı içerik Claude'a veri olarak gider, bu çağrıya araç verilmez, öneriler Sor kipine düşer
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [güvenlik, dış-içerik, kişisel-veri]
karar-veren: kullanici
yerini-alan: K-0028/m06
```
Kapsamı bölündü: bu madde K-0028/m06 olarak taşındı.

## g01 - Kapsam bir dönemlik ödevden büyüktür, çalışan çekirdek teslime yetişmelidir
```yaml
tur: g
durum: guncel
tarih: 2026-10-15
dayanak: cikarim
```
Kapsam bir dönemlik ödevden büyük; teslime çalışan bir çekirdek yetişmeli.

## g02 - Yapılı veri uygulamada durur, Claude ona MCP kapısından özetle bağlanır
```yaml
tur: g
durum: guncel
tarih: 2026-10-15
dayanak: kaynak
kavramlar: [mcp]
```
Yapılı veri uygulamada durur, Claude ona Faz 2'deki MCP kapısından özetle bağlanır (benzer uygulamaların taraması, 2026-10-15).

## r01 - RPE, süperset, plaka ve ısınma hesaplayıcı
```yaml
tur: r
durum: guncel
tarih: 2026-10-15
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
Kullanıcı kullanmıyor.

## r02 - Banka entegrasyonu
```yaml
tur: r
durum: yerini-aldi
tarih: 2026-10-15
dayanak: kullanici
yeniden-ac: "belgede yazılmamış"
karar-veren: kullanici
yerini-alan: K-0028/r01
```
Kapsamı bölündü: bu madde K-0028/r01 olarak taşındı.

## r03 - Mobilite geçişlerinde hazırlık süresi
```yaml
tur: r
durum: guncel
tarih: 2026-10-15
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
Geçişi kullanıcı kendisi yapıyor.

## b01 - Seçilenin bedeli belgede yazılmamış
```yaml
tur: b
durum: guncel
tarih: 2026-10-15
dayanak: bilinmiyor
```
bilinmiyor (arandı, 2026-12-02)

## k01 - Kapsamın üç faza bölünmesi sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
testlenemez: faz bölümü ve maddelerin belgede durması planlama kararıdır; çalışma zamanı davranışı yok

## k02 - Faz 1 kapsam listesi sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m02
```
testlenemez: Faz 1 listesi ürün planıdır; her özelliğin davranışı kendi kararlarının hükümlerinde sınanır, bu hüküm kapsamı seçer

## k03 - Web ile mobil iş bölümü sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m03
```
testlenemez: web yönetim ve analiz, mobil günlük giriş için olsun ilkesi kullanım amacıdır; tek bir davranışa dönüşmez
