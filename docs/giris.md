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
| uyumsuzluk | uyumsuzluk/ | uyumsuzluk | evet | 0 (açık 0) |

## Açık işler

Açık iş yok.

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
