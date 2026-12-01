---
kimlik: K-0029
baslik: "T07 iki rol şartının gösterimi"
tur: karar
soru: "T07 (iki rol) şartı derste nasıl gösterilir ve hocaya ne sorulur?"
sonuc: kabul
kavramlar: [gösterim, t07, hoca, roller, asistan]
tags: [karar]
---

# K-0029 - T07 iki rol şartının gösterimi

K-0009 kaydından bölündü (2026-11-27; 8'den fazla geçerli hükmü olan kayıt tek soruluk kayıtlara bölündü). Madde eşlemesi: K-0009/m08 → m01, K-0009/m09 → m02. Maddelerin metni ve tarihi değişmedi.

## m01 - T07 gösterimi izin açıp kapatarak yapılır
```yaml
tur: m
durum: guncel
tarih: 2026-10-30
dayanak: kullanici
kavramlar: [gösterim]
karar-veren: kullanici
```
Ek (2026-10-30): T07 gösterimi: Sahip panelden Asistan'ın bir iznini açar, Asistan (1. gösterimde Scalar'dan, 2. gösterimde MCP üzerinden Claude) veriye erişir; izni kapatınca aynı istek 403 alır.

## g01 - İzni açıp kapatmak yetkilendirmenin canlı gösterimidir
```yaml
tur: g
durum: guncel
tarih: 2026-10-30
dayanak: cikarim
```
İzin açıkken çalışan, kapatılınca reddedilen aynı istek yetkilendirmenin canlı gösterimidir: izin varken istek çalışır, izin yokken reddedilir. Gösterim fikri kullanıcıdan (kullanıcı, sohbet, 2026-10-30), gerekçe çıkarımdır.

## m02 - Derste hocaya iki rol şartının karşılanıp karşılanmadığı sorulur
```yaml
tur: m
durum: guncel
tarih: 2026-10-30
dayanak: kullanici
kavramlar: [hoca]
karar-veren: kullanici
```
Ek (2026-10-30): Kullanıcıya öneri: derste hocaya "ikinci rol yapay zekâ asistanı, izinleri yönetici panelinden veriliyor; iki rol şartını karşılar mı?" diye sorulacak.

## k01 - İzin açıp kapatınca aynı isteğin 403'e dönmesi test edilir
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
test: backend.Tests/YonetimApiTests.cs::Permission_OpenedAndClosed_TakesEffectOnTheNextRequest_WithTheSameToken
kısmen: sınanmayan kısım gösterim yüzeyleri (Scalar ve MCP üzerinden Claude); test aynı belirteçle isteğin 403, 200, 403 dönmesini sınar

## k02 - Hocaya sorulacak soru sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m02
```
testlenemez: insan eylemidir (derste hocaya soru sorulur); kodda sınanacak davranış yok
