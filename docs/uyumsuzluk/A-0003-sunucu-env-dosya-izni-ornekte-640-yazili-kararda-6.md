---
kimlik: A-0003
baslik: "Sunucu .env dosya izni örnekte 640 yazılı, kararda 600"
tur: uyumsuzluk
ihlal: K-0012/m03
ihlal-turu: yanlis-yazildi
durum: acik
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [env-dosyası, gizli-bilgiler]
---

# A-0003 - Sunucu .env dosya izni örnekte 640 yazılı, kararda 600

## Kanıt
K-0012/m03 sunucuda `.env` dosya izninin `600` olmasını söyler. `deploy/.env.example:1-2` ise dosyanın sunucuda depo klonunun dışında durduğunu ve izninin `640` (grup deploy) olduğunu yazar. İki yazı çelişir; hangisinin sunucuda uygulandığı depodan görülmez (kontrol: sunucuda dosyanın iznine `stat -c %a` ile bakmak).

Etki: 640 grup üyelerine okuma verir, 600 yalnız sahibe. Karara ve örnek dosyaya dokunulmadı.
