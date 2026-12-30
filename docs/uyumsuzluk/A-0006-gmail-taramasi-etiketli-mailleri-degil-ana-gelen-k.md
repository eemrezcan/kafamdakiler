---
kimlik: A-0006
baslik: "Gmail taraması etiketli mailleri değil, ana gelen kutusunun tüm maillerini işliyor"
tur: uyumsuzluk
ihlal: K-0028/m04
ihlal-turu: yanlis-yazildi
durum: kapandi
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [gmail, gizlilik]
kapanis-sonucu: kapandı → K-0044
kapanis-tarihi: 2026-12-23
---

# A-0006 - Gmail taraması etiketli mailleri değil, ana gelen kutusunun tüm maillerini işliyor

## Kanıt
K-0028/m04 sunucunun yalnız kullanıcının Gmail filtresiyle etiketlediği mailleri işlemesini ister. `backend/Gmail/GmailTarayici.cs:77` taramanın sorgusunu `in:inbox category:primary newer_than:{IlkBakisGunu}d -from:me` kurar: etiket ya da filtre koşulu yok, ana gelen kutusunun son günlerdeki bütün gelen maili okunur ve Claude'a veri olarak gider. Testi de bunu sabitler: `backend.Tests/GmailTarayiciTests.cs` içinde `TheListQuery_AsksForThePrimaryInbox_OfTheLastDays_WithoutTheMailThePersonSent` (sorgu `in:inbox category:primary newer_than:3d -from:me`). Engellenen etiketler ve gönderenler yalnız çıkarma listesidir (`backend/Gmail/GmailAyari.cs:24-27`), seçme listesi değildir.

Etki: kapsam kararın izin verdiğinden geniş; taramayı `GMAIL_ACIK` kapalı tutar (varsayılan kapalı, `deploy/compose.yaml`). Karara ve koda dokunulmadı; karar sahibi hükmü koda göre mi gevşetir, kod etiket koşulu mu alır, kararı verir.

## Kapanış
2026-12-23: kapandı → K-0044. K-0044/m04 ana gelen kutusunu kabul etti; kod yeni hükme uyuyor
