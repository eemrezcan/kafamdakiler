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
kodla gelecek

## k02 - Detayın bölümleri test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m02
```
kodla gelecek

## k03 - Eklemenin, arşivin ve menünün yeri test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m03
```
kodla gelecek

## k04 - Sıralama ve sona ekleme test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-22
ilgili: m04
```
kodla gelecek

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
