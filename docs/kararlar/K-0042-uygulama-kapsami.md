---
kimlik: K-0042
baslik: "Uygulamanın kapsamı: gün ve ölçüm"
tur: karar
soru: "Uygulama hangi işleri yapar, hangilerini yapmaz?"
sonuc: kabul
kavramlar: [kapsam, vizyon, yakalama, spor-kaydı, kilo, arama]
diger-sorular: []
---

# K-0042 - Uygulamanın kapsamı: gün ve ölçüm

## m01 - Uygulama günü yönetir ve ölçer, düşünme ve yorum bilgisayarda kalır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Yapma, ölçme ve hatırlatma telefonda (ve web'de); düşünme, yazma ve yorum bilgisayarda, beyin ve Claude ile yapılır. Yeni bir özellik üç soruyla sınanır: gün içinde telefondan mı kullanılıyor, bilgisayarda zaten daha iyi mi yapılıyor, puanlanan bir şarta dokunuyor mu?

## m02 - Kapsam gün, ölçüm, işler ve ham yakalamadır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
İçeride: Bugün, Takvim (Google'dan okuma), yapılacaklar, hatırlatıcı ve bildirim, alışkanlık, kitap, kronometre, projeler ile görevlerin takibi, yakalama (yazı, ses, fotoğraf), Gmail'den öneri, günlük brifing, haftalık özet. Dışarıda: sohbet asistanı, iş kartları ve pano, Gelen kutusu, beyin gezgini. Finans, yemek, ekran süresi, Google Drive ve mail taslağı bu sürümden sonraya kalır.

## m03 - Yakalamalar uygulamada durur, bilgisayardaki Claude API'den alıp işler
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Uygulama yakalamayı beyne kendisi yazmaz; Gelen kutusu kalkar. Verinin yeri K-0040/m01, bağlantı K-0040/m02.

## m04 - Beyinde arama kalır, not ve proje gezgini kalkar
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
yerini-alan: K-0045/m02
```
Arama "şu gün ne yaptık" gibi sorular içindir; sonuç notu yalnız okunur açar. Aramanın yeri K-0043/m03.

## m05 - GitHub repo bağlantısı kaldırılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Repo ve kod işi bilgisayardadır; projeye bağlı repo özeti, ayarı ve tablosu uygulamadan çıkar.

## m06 - Spor ve kilo en son, sade biçimde yapılır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Spor: hareket, set, kilo, tekrar ve geçen haftanın değeri. Kilo: haftalık tartı ve 4 haftalık trend. K-0004/m02'deki dinlenme sayacı, rekor işareti ve 1RM tahmini bu sürüme girmez.

## g01 - Uygulama eski beyne ve çok sayıda yarım ekrana göre büyümüştü
```yaml
tur: g
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
```
Yeni beyinde `gelen` ve `is` komutları yok (ölçüm: `beyin.py gelen --help`, `beyin.py is --help`, 2026-12-23: "diye komut yok"); Gelen kutusu, yakalamanın beyne gönderilmesi ve iş kartları bu yüzden çalışmıyor. Kullanıcı sadeleşmiş bir uygulama istedi (sohbet, 2026-12-07, 2026-12-08 ve 2026-12-23).

## r01 - Telegram bağlantısı
```yaml
tur: r
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
yeniden-ac: "Telefona uygulama kurulamayan bir ortamda yakalama ya da bildirim gerekirse"
karar-veren: kullanici
```
Uygulamanın kendi bildirim ve yakalama yolu var; ikinci kanal aynı işi iki yerde yaptırır.

## b01 - Bilgisayar açılana kadar yakalama işlenmez
```yaml
tur: b
durum: guncel
tarih: 2026-12-23
dayanak: cikarim
```
Yakalama uygulamada hemen görünür, ama kalıcı nota dönüşmesi bilgisayardaki Claude'un çalışmasını bekler.

## k01 - Vizyonun sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m01
```
testlenemez: ürün ilkesidir, tek bir davranışa dönüşmez


## k02 - Kapsamın sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m02
```
testlenemez: kapsam listesidir; her özelliğin davranışı kendi kaydında sınanır


## k03 - Yakalamanın uygulamada durması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m03
```
testlenemez: henüz yazılmamış özellik; ekran yapılırken testi bağlanır


## k04 - Aramanın sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m04
```
testlenemez: hüküm yerini K-0045/m02'ye bıraktı; arama uygulamadan kalktı, kalktığı K-0045/k02 ile sınanır


## k05 - GitHub bağlantısının kalkması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m05
```
testlenemez: olmayan bir özelliktir, sınanacak davranış yok


## k06 - Spor ve kilonun sınanması
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m06
```
testlenemez: henüz yazılmamış özellik; ekran yapılırken testi bağlanır
