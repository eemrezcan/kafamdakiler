---
kimlik: K-0043
baslik: Ana menü ve ekranların yeri
tur: karar
soru: "Web ve mobilde ana menüde hangi ekranlar var, ne nerede durur?"
sonuc: kabul
kavramlar: [gezinme, alt-menü, arayüz, web, mobil, işler, yakala]
diger-sorular: []
---

# K-0043 - Ana menü ve ekranların yeri

## m01 - Ana menü Bugün, Takvim, Yakala, İşler ve Alışkanlıklar'dır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Sıra web'de ve mobilde aynıdır; Yakala ortadadır ve mobilde yuvarlak mor düğmedir. Üst sağda bildirimler ve profil durur; yönetim ve ayarlar profildedir.

## m02 - Web telefon genişliğinde mobildeki alt menüyü gösterir
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
768 pikselin altında beş sekme mobildekiyle aynı sıra, ad ve simgelerle ekranın altındadır; daha geniş ekranda üst çubuktadır. Fark yalnız ekran genişliğinden gelir.

## m03 - İşler'de projeler, görevler ve üstte beyinde arama durur
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Görev beyinde kalır, uygulama gösterir ve bugüne çeker. İçeriğin ayrıntısı ekran yapılırken kararlaştırılır.

## m04 - İçeriği hazır olmayan sekme sade bir boş ekrandır
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Ne işe yarayacağını tek cümleyle söyler; çalışmayan düğme ya da eski ekrana bağlantı taşımaz.

## m05 - Eski ekranların adresleri yeni karşılıklarına yönlenir
```yaml
tur: m
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
karar-veren: kullanici
```
Eski bir bildirime ya da yer imine dokunan kullanıcı hata sayfası görmez.

## g01 - Web ve mobil tek uygulama gibi görünmelidir
```yaml
tur: g
durum: guncel
tarih: 2026-12-23
dayanak: kullanici
```
Kullanıcının ölçütü: iki taraf birbiriyle ve uygulamanın geri kalanıyla tam uyumlu ve kullanıcı dostu olacak (sohbet, 2026-12-23; aynı ölçüt K-0041/g01).

## k01 - Menünün sırası
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m01
```
kodla gelecek


## k02 - Webin alt menüsü
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m02
```
kodla gelecek


## k03 - İşler ekranı
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m03
```
testlenemez: henüz yazılmamış özellik; ekran yapılırken testi bağlanır


## k04 - Boş ekranlar
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m04
```
kodla gelecek


## k05 - Eski adresler
```yaml
tur: k
durum: guncel
tarih: 2026-12-23
ilgili: m05
```
kodla gelecek


## e01 - İşler'in ayrıntısı sonraya kalır
```yaml
tur: e
durum: guncel
tarih: 2026-12-23
tetik: "Menü ve söküm bitince"
```
Projelerin ve görevlerin nasıl gösterileceği kullanıcıyla ayrıca konuşulur.
