---
kimlik: K-0030
baslik: "Sesi yazıya çeviren servis"
tur: karar
soru: "Ses kaydı yazıya hangi servisle çevrilir?"
sonuc: kabul
kavramlar: [ses, speech-to-text, transkripsiyon]
tags: [karar]
---

# K-0030 - Sesi yazıya çeviren servis

K-0020 kaydından bölündü (2026-11-27; 8'den fazla geçerli hükmü olan kayıt tek soruluk kayıtlara bölündü). Madde eşlemesi: K-0020/m09 → m01. Maddelerin metni ve tarihi değişmedi.

## m01 - Sesi yazıya çevirmede Google Speech-to-Text aday, kullanıcının sesiyle denenip seçilir
```yaml
tur: m
durum: guncel
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [ses, speech-to-text]
karar-veren: kullanici
```
Ek (2026-11-03): Sesi yazıya çevirmede Google Speech-to-Text (Chirp 3, `tr-TR`) aday; OpenAI gpt-4o-transcribe ile kullanıcının kendi sesiyle denenip seçilir.

## g01 - Google tek hesapta toplanır, OpenAI daha ucuzdur; ikisi kullanıcının sesiyle denenir
```yaml
tur: g
durum: guncel
tarih: 2026-11-03
dayanak: cikarim
```
Google Chirp 3 modeli Türkçeyi (`tr-TR`) destekliyor (belge özetinden görüldü, sayfanın tamamı okunmadı); sunucu, ses ve yedek tek hesapta ve tek kredide toplanır. OpenAI dakikada daha ucuz ama ayrı hesap, anahtar ve fatura demek. Bu yüzden Google aday olur, ikisi kullanıcının kendi sesiyle denenip seçilir. Gerekçe çıkarımdır.

## k01 - Ses yazıya çevirme sağlayıcısının seçimi sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
testlenemez: iki dış hizmetin kullanıcının kendi sesiyle denenip seçilmesi insan değerlendirmesidir; sınanacak davranış yok
