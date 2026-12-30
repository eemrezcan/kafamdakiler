---
kimlik: A-0007
baslik: "Asistan emin olamayınca soruya üç seçenek ekliyor, karar seçenek listesi sunmaz diyor"
tur: uyumsuzluk
ihlal: K-0038/m01
ihlal-turu: yanlis-yazildi
durum: kapandi
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [asistan, onay-kuyruğu]
kapanis-sonucu: kapandı → K-0044
kapanis-tarihi: 2026-12-23
---

# A-0007 - Asistan emin olamayınca soruya üç seçenek ekliyor, karar seçenek listesi sunmaz diyor

## Kanıt
K-0038/m01 asistanın emin olamadığında tek soru sorup seçenek listesi sunmamasını ister. `backend/Asistan/AsistanSiniflandirici.cs:61` en çok üç seçeneği (`EnCokSecenek = 3`) sabitler; `:297-305` soru temizlenirken seçeneksiz soruyu düşürür (`secenekler.Count == 0 ? null`), yani her soru en az bir seçenekle gelir; `:358-360` model yönergesi "TEK bir kısa soru ve en çok 3 kısa seçenek" der. Testler de bunu sabitler: `backend.Tests/AsistanGirdiApiTests.cs` içinde `Soru_WhenClaudeIsNotSure_NothingIsAppliedAndOneQuestionWithThreeOptionsComesBack_ThenTheAnswerAppliesIt` (soru üç seçenekle döner) ve `backend.Tests/AsistanSayfalariTests.cs` içinde `AQuestion_ShowsItsOptionsAndTheOwnAnswerField_AndAnOptionAppliesTheInput`.

Belirsizlik: hükümdeki "seçenek listesi" kısa yanıt düğmelerini de kapsıyorsa kod hükme uymuyor; yalnız "ne yapayım" türü uzun menüyü kastediyorsa uyuyor. Karara ve koda dokunulmadı; karar sahibi hükmü netleştirir ya da kodu değiştirir.

## Kapanış
2026-12-23: kapandı → K-0044. K-0038/m01 yerini K-0044/m01'e bıraktı; seçenek listesi yasağı kalktı
