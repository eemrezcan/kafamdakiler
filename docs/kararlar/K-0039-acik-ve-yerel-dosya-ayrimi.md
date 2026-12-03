---
kimlik: K-0039
baslik: "Yeni raflar, raflar.yaml ve araç açık depodadır, eski yerel dosyalar yerel kalır"
tur: karar
soru: "Belge yapısının hangi parçası herkese açık depoya girer, hangisi yerel kalır?"
sonuc: kabul
kavramlar: [açık-depo, yerel-dosya, raf, tam-set]
diger-sorular: []
---

# K-0039 - Yeni raflar, raflar.yaml ve araç açık depodadır, eski yerel dosyalar yerel kalır

## m01 - Yeni raflar, raflar.yaml ve belge aracı açık depoda durur, eski yerel dosyalar yerel kalır
```yaml
tur: m
durum: guncel
tarih: 2026-12-01
dayanak: kullanici
kavramlar: [açık-depo, yerel-dosya, raf]
karar-veren: kullanici
```
2026-12-01, kullanıcı. Yeni raflar (`docs/kararlar/`, `docs/gundem/`, `docs/uyumsuzluk/`, `docs/dersler/`, `docs/rehber/`, `docs/planlar/`), `docs/raflar.yaml`, `docs/muaf.yaml`, üretilen `docs/giris.md` ve belge aracı (`tools/beyin/`) herkese açık depoda durur. Bugünkü yerel dosyalar (özel çalışma dosyaları, öğrenme dosyaları, eski planlar, yerel kalan on karar kaydı) yerel kalır; eski yerel dosyaların taşınacağı tek klasör Git dışı `docs-yerel/`dir ve yerel satırlar `.gitignore`da durur. İşe yarayan yerel içerik temizlenip yeni raflara yeniden yazılır. Bu hüküm `kafamdakiler:K-0026/m01` (2026-10-15) hükmünü değiştirir; o kayıt yerel olduğu için yerini-alma işareti orada konur.

## g01 - Yerel dosyalar kişisel ve yerel çalışma bilgisi içerir
```yaml
tur: g
durum: guncel
tarih: 2026-12-01
dayanak: olcum
```
Seçimden sonra yerel dosyalarda kişisel ve yerel çalışma bilgisi kalıpları ölçüldü (2026-12-01, içerik okunmadan kalıp sayımı). Yerel dosyaları olduğu gibi açmak geri alınamaz, temizleyip açmak ise bir kalıbı kaçırma riski taşır; yalnız yeni raflar ve araç açıldığı için herkese açık depoya yerel bir şey sızmaz.

## k01 - Yerel dosyalar Git'e girmez
```yaml
tur: k
durum: guncel
tarih: 2026-12-01
ilgili: m01
```
kırma denemesi: 2026-12-01 git check-ignore -v docs-yerel/deneme.md docs/seviye.md docs/gundem.md docs/yz-kayitlari.md CLAUDE.md docs/kararlar/K-0026-acik-ve-ozel-dosyalar.md

## r01 - Yerel dosyaları olduğu gibi açmak
```yaml
tur: r
durum: guncel
tarih: 2026-12-01
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-01)"
karar-veren: kullanici
```
Seçenek B2. Yerel dosyalardaki kişisel ve yerel çalışma bilgisi herkese açık depoda kalıcı olur ve push sonrası geri alınamaz.

## r02 - Yerel dosyaları temizleyip açmak
```yaml
tur: r
durum: guncel
tarih: 2026-12-01
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-01)"
karar-veren: kullanici
```
Seçenek B3. Temizleme elle ya da kalıpla yapılır ve bir kalıbı kaçırma riski taşır; kaçan şey açık depoda kalıcı olur.

## k02 - Yerel dosyaların Git dışı, yeni rafların ve aracın açık olması test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
test: backend.Tests/GizliBilgilerTests.cs::TheOldLocalFiles_AreIgnoredByGit
test: backend.Tests/GizliBilgilerTests.cs::TheNewShelvesAndTheTool_AreNotIgnoredByGit
kısmen: sınanmayan kısım yerel dosyaların taşınacağı klasörün içeriği ve açık depoya girmeyen yerel kararların eksiksiz listesi (test örnek yollarla .gitignore kurallarını sınar)

## b01 - Eski yerel içerik yalnız yerelde ve aramada kalır
```yaml
tur: b
durum: guncel
tarih: 2026-12-01
dayanak: cikarim
```
Eski yerel dosyalar (planlar, gündem, öğrenme dosyaları, yerel kararlar) herkese açık depoda görünmez; temizlenip yeni raflara yeniden yazılana kadar bilgi yalnız yerelde durur.
