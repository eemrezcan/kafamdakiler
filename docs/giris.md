# docs - giriş

Bu dosya üretilir, elle düzenlenmez: `beyin karar giris --yaz`. Kayıtlar değişince yeniden üretilir; kapı (G1) eskimiş halini reddeder.

## Raflar

| raf | yol | tür | indeks | kayıt |
|---|---|---|---|---|
| dersler | dersler/ | ders | evet | 0 |
| gundem | gundem/ | gündem | evet | 0 (açık 0) |
| kararlar | kararlar/ | karar | evet | 29 |
| planlar | planlar/ | plan | hayır | 0 |
| rehber | rehber/ | rehber | evet | 5 |
| uyumsuzluk | uyumsuzluk/ | uyumsuzluk | evet | 7 (açık 7) |

## Açık işler

- A-0001 · [Panelde izin değişince security stamp güncellenmiyor](uyumsuzluk/A-0001-panelde-izin-degisince-security-stamp-guncellenmiy.md) · ihlal K-0009/m04 · tam set faz 9: hüküm kodla karşılaştırıldı
- A-0002 · [Sunucu veritabanı kullanıcısı süper kullanıcı olarak kuruluyor](uyumsuzluk/A-0002-sunucu-veritabani-kullanicisi-super-kullanici-olar.md) · ihlal K-0012/m06 · tam set faz 9: hüküm kodla karşılaştırıldı
- A-0003 · [Sunucu .env dosya izni örnekte 640 yazılı, kararda 600](uyumsuzluk/A-0003-sunucu-env-dosya-izni-ornekte-640-yazili-kararda-6.md) · ihlal K-0012/m03 · tam set faz 9: hüküm kodla karşılaştırıldı
- A-0004 · [Bazı tabloların birincil anahtarı Guid değil, doğal anahtar](uyumsuzluk/A-0004-bazi-tablolarin-birincil-anahtari-guid-degil-dogal.md) · ihlal K-0013/m01 · tam set faz 9: hüküm kodla karşılaştırıldı
- A-0005 · [Sayfalarda Bootstrap ızgara sınıfları kullanılmıyor](uyumsuzluk/A-0005-sayfalarda-bootstrap-izgara-siniflari-kullanilmiyo.md) · ihlal K-0018/m02 · tam set faz 9: hüküm kodla karşılaştırıldı
- A-0006 · [Gmail taraması etiketli mailleri değil, ana gelen kutusunun tüm maillerini işliyor](uyumsuzluk/A-0006-gmail-taramasi-etiketli-mailleri-degil-ana-gelen-k.md) · ihlal K-0028/m04 · tam set faz 9: hüküm kodla karşılaştırıldı
- A-0007 · [Asistan emin olamayınca soruya üç seçenek ekliyor, karar seçenek listesi sunmaz diyor](uyumsuzluk/A-0007-asistan-emin-olamayinca-soruya-uc-secenek-ekliyor.md) · ihlal K-0038/m01 · tam set faz 9: hüküm kodla karşılaştırıldı

## Rehber

- [Kafamdakiler: nasıl çalıştırılır](rehber/calistirma.md) · Uygulama yerelde nasıl kurulup çalıştırılır?
- [Kafamdakiler: ders kaynakları](rehber/ders-kaynaklari.md) · Hocaların slayt, kod ve kuralları nerede, nasıl kullanılır?
- [Kafamdakiler: gereksinimler](rehber/gereksinimler.md) · Teslim için hangi şartlar ve ürün maddeleri karşılanmalı, durumları ne?
- [Kafamdakiler: amaç ve kapsam](rehber/proje-amaci.md) · Kafamdakiler ne için yapıldı ve neyi kapsar?
- [Kafamdakiler: klasör yapısı](rehber/yapi.md) · Repoda hangi klasör ne işe yarar?

## Komutlar

| komut | ne yapar |
|---|---|
| `beyin karar yeni <raf> --baslik …` | yeni kayıt iskeleti yazar (numarayı araç verir) |
| `beyin karar kapi [--taban REV]` | belge kapısı: bütün kurallar (ilk satır: N dosya, M kural tarandı) |
| `beyin karar yerini-al <eski> <yeni>` | kararın bir maddesi başka maddeyle yer değiştirir |
| `beyin karar dusur <madde> --sebep …` | maddeyi sebebiyle düşürür |
| `beyin karar kapat <G-ya da A-NNNN> …` | açık gündemi ya da uyumsuzluğu kapatır |
| `beyin karar giris [--yaz]` | bu sayfayı üretir |
