---
kimlik: A-0002
baslik: Sunucu veritabanı kullanıcısı süper kullanıcı olarak kuruluyor
tur: uyumsuzluk
ihlal: K-0012/m06
ihlal-turu: yazilmadi
durum: kapandi
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [veritabanı, en-az-ayrıcalık, postgresql]
kapanis-sonucu: kod düzeltildi
kapanis-tarihi: 2026-12-03
---

# A-0002 - Sunucu veritabanı kullanıcısı süper kullanıcı olarak kuruluyor

## Kanıt
K-0012/m06 uygulamanın veritabanı kullanıcısının süper kullanıcı olmamasını ister. `deploy/compose.yaml:15-18` (sunucu) ve `compose.yaml:6` (geliştirme) `postgres` imajını `POSTGRES_USER` ile kurar; resmî imaj bu değişkendeki kullanıcıyı süper kullanıcı olarak oluşturur. Uygulama bağlantı dizesi (`deploy/compose.yaml:44`) aynı kullanıcıyı kullanır. Depoda kullanıcıyı sıradan role indiren bir başlangıç betiği ya da başka rol tanımı yok (`grep -rin "superuser\|CREATE ROLE" deploy compose.yaml` boş).

Sınır: sunucudaki gerçek rolün durumu bu depodan görülmedi; yalnız depodaki kurulum tanımı karşılaştırıldı. Kontrol komutu: `docker compose exec db psql -U $POSTGRES_USER -c "select rolsuper from pg_roles where rolname = current_user"`.

Etki: veritabanına yalnız compose ağından ulaşılıyor (`ports` yok) ve EF Core sorguları parametreli; yine de uygulama bir SQL enjeksiyonu açığı bulursa süper kullanıcı yetkisi etkiyi büyütür. Karara ve koda dokunulmadı.

## Kapanış
2026-12-03: kod düzeltildi. Fixed in #12 (a9c76aa): the server API connects as kafamdakiler_app, a non-superuser role that owns nothing; checked on the server 2026-12-03 (rolsuper f, API healthy).
