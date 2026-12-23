---
kimlik: A-0004
baslik: "Bazı tabloların birincil anahtarı Guid değil, doğal anahtar"
tur: uyumsuzluk
ihlal: K-0013/m01
ihlal-turu: yanlis-yazildi
durum: acik
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [birincil-anahtar, guid-v7]
---

# A-0004 - Bazı tabloların birincil anahtarı Guid değil, doğal anahtar

## Kanıt
K-0013/m01 her tablonun birincil anahtarının Guid v7 olmasını ister. Kodda en az sekiz tablo doğal ya da bileşik anahtar kullanır: `backend/Data/AppDbContext.cs:138` (HaftalikOzetKaydi, anahtar Hafta: DateOnly), `:157` (EylemIzni, Tur), `:172` (BeyinIslemi, KullaniciId+Anahtar), `:181` (GunlukBrifing, Gun), `:188` (BrifingOyu, Gun+Sira), `:212` (GoogleYetkilendirmesi, StateOzeti), `:219` (TakvimEsitlemeDurumu, TakvimKimligi), `:279` (BirakilanMadde, Tarih+MaddeId+KullaniciId). Varlık tablolarının (Dosya, Yakalama, Hatirlatici, Bildirim vb.) anahtarı Guid v7'dir (örnek `backend/Dosyalar/Dosya.cs:5`).

Yorum: doğal anahtarlı tablolar günlük özet ve ayar türü tablolardır, çevrimdışı girilen kayıt değildir; kararın gerekçesi (çevrimdışı Id, kopya kayıt) onlara uymaz. Hüküm "her tablo" dediği için kod harfiyen uymuyor.

Risk: yok, veri ve yetki etkilenmez. Karar metnine ve koda dokunulmadı; karar sahibi hükmü "her varlık tablosu" diye daraltır mı, tablolar mı değişir, kararı verir.
