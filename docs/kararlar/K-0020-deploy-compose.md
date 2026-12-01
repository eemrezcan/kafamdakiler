---
kimlik: K-0020
baslik: "Deploy tek VPS üzerinde Docker Compose"
tur: karar
soru: "Uygulama nereye ve nasıl kurulur?"
sonuc: kabul
kavramlar: [deploy, docker-compose, vps, tailscale, yedek, sunucu, postgresql, caddy]
tags: [karar]
---

# K-0020 - Deploy tek VPS üzerinde Docker Compose

Kapsamı bölündü, devamı K-0030. Bu kayıtta kalan maddeler yerinde durur; taşınan maddelerin metni yeni kayıtlardadır (2026-11-27).

## m01 - Tek bir VPS üzerinde Docker Compose kullanılır: uygulama, Postgres ve Caddy
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
karar-veren: kullanici
```
2026-10-15 öneri, 2026-10-29 kayıt, kullanıcı. Tek bir VPS üzerinde Docker Compose: uygulama, Postgres ve otomatik HTTPS için Caddy.

## m02 - Her gece veritabanı ve dosya klasörü sunucu dışına yedeklenir
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [pg_dump]
karar-veren: kullanici
```
Her gece `pg_dump` ile veritabanı ve dosya klasörü (K-0015) sunucu dışına yedeklenir.

## m03 - Önce elle docker compose up ile kurulur, oturunca GitHub Actions eklenir
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [github-actions]
karar-veren: kullanici
```
Önce elle `docker compose up --build` ile kurulur; oturunca GitHub Actions eklenir.

## m04 - APK telefona doğrudan kurulur, Play Store yok
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [apk, play-store]
karar-veren: kullanici
```
APK telefona doğrudan kurulur, Play Store yok.

## m05 - Sunucu ve alan adı alınana kadar yerelde çalışılır
```yaml
tur: m
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
kavramlar: [alan-adı]
karar-veren: kullanici
```
Sunucu ve alan adı henüz yok; o zamana kadar yerelde çalışılır, geliştirmede yalnız Postgres Compose ile çalışır.

## m06 - Sağlayıcı Google Cloud Compute Engine'dir, ücreti kredi karşılar
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [google-cloud, kredi]
karar-veren: kullanici
yerini-alan: K-0020/m11
```
Ek (2026-11-03): Sağlayıcı Google Cloud Compute Engine (kullanıcı kararı). Ücreti kullanıcının Google Developer Program Premium üyeliğindeki aylık $10 GenAI ve Cloud kredisi ile ücretsiz katman karşılar; kredinin kapsamı ve süresi konsolda (Faturalandırma → Krediler) doğrulanacak.

## m07 - Önce e2-micro denenir, yetmezse e2-small'a geçilir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [google-cloud, e2-micro]
karar-veren: kullanici
yerini-alan: K-0020/m11
```
Ek (2026-11-03): Önce ücretsiz katmandaki e2-micro (yalnız ABD bölgeleri, 1 GB bellek) denenir; uygulama, Postgres ve Python'a yetmezse e2-small'a geçilir. Kurulum aynı kalır: tek makine, Docker Compose, Caddy, Postgres.

## m08 - Gecelik yedekler Cloud Storage'a gider
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [cloud-storage]
karar-veren: kullanici
yerini-alan: K-0020/m13
```
Ek (2026-11-03): Gecelik yedekler Cloud Storage'a gider.

## m09 - Sesi yazıya çevirmede Google Speech-to-Text aday, kullanıcının sesiyle denenip seçilir
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [ses, speech-to-text]
karar-veren: kullanici
yerini-alan: K-0030/m01
```
Kapsamı bölündü: bu madde K-0030/m01 olarak taşındı.

## m10 - İlk iş 10 dolarlık bütçe uyarısıdır, veri ABD bölgesinde durur
```yaml
tur: m
durum: yerini-aldi
tarih: 2026-11-03
dayanak: kullanici
kavramlar: [bütçe-uyarısı, google-cloud]
karar-veren: kullanici
yerini-alan: K-0020/m11
```
Ek (2026-11-03): İlk iş $10'luk bütçe uyarısı. Kredi aboneliğe bağlıdır; abonelik biterse ücret karta geçer. Veri ABD bölgesinde durur.

## u01 - Kurulum zamanı ve alan adı belirlenmedi
```yaml
tur: u
durum: guncel
tarih: 2026-11-03
```
Ek (2026-11-03): Kurulum zamanı ve alan adı ayrıca kararlaştırılacak.

## r01 - Cloud Run + Cloud SQL
```yaml
tur: r
durum: guncel
tarih: 2026-11-03
dayanak: kullanici
yeniden-ac: "Sunucu alınırken seçilen sağlayıcı Compose çalıştıramıyorsa."
karar-veren: kullanici
```
Ek (2026-11-03): Alınmayan: Cloud Run + Cloud SQL. Konteynerin diski kalıcı değil (beynin klonu ve yüklenen dosyalar için kod değişir), Cloud SQL'in ücretsiz katmanı yok; yukarıdaki "bulut PaaS" reddiyle aynı gerekçe.

## m11 - Sağlayıcı kiralık VPS'tir: Hosting Dünyam TR-VPS4, Ubuntu 24.04
```yaml
tur: m
durum: guncel
tarih: 2026-11-06
dayanak: kullanici
kavramlar: [hosting-dünyam, ubuntu]
karar-veren: kullanici
```
Ek (2026-11-06, kayıt 2026-11-07): Sağlayıcı değişti: Google Cloud yerine kiralık VPS, Hosting Dünyam TR-VPS4, Ubuntu 24.04 (kullanıcı kararı; makine 2026-11-06'da alındı). 2026-11-03 ekindeki Google Cloud, e2-micro, $10 kredi ve bütçe uyarısı maddeleri geçersiz.

## m12 - Erişim yalnız Tailscale ile olur, HTTPS tailscale serve ile verilir
```yaml
tur: m
durum: guncel
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [tailscale-serve, tailnet]
karar-veren: kullanici
```
Ek (2026-11-06, kayıt 2026-11-07): Kurulum aynı kalır: tek makine, Docker Compose, Postgres. Erişim yalnız Tailscale (Kat 2 karar 3, 2026-11-07): kapılar `127.0.0.1`'e bağlı, HTTPS `tailscale serve` ile (`*.ts.net` sertifikası); Caddy ve alan adı şimdilik yok. Yeniden açma: uygulamaya tailnet dışından erişim gerekirse.

## m13 - Gece yedeği restic ile şifreli olarak Backblaze B2'ye gider
```yaml
tur: m
durum: guncel
tarih: 2026-11-07
dayanak: kullanici
kavramlar: [restic, backblaze-b2]
karar-veren: kullanici
```
Ek (2026-11-06, kayıt 2026-11-07): Gece yedeği (Kat 2 karar 5, 2026-11-07): restic ile şifreli olarak Backblaze B2'ye (Cloud Storage yerine). Ses sağlayıcısı Kat 2 karar 8'de ayrıca seçilir.

## o01 - Makinenin bellek, disk ve takas boyutu ölçüldü
```yaml
tur: o
durum: guncel
tarih: 2026-11-07
dayanak: olcum
```
Ek (2026-11-06, kayıt 2026-11-07): Makine (2026-11-07): 3.8 GB bellek, 39 GB disk, Ubuntu 24.04.5, sağlayıcı imajında 2 GB `/swap.img` hazır.

## o02 - Çalışan servislerin yükü ölçüldü, 2 GB bellekli makine yoğun anda sıkışır
```yaml
tur: o
durum: guncel
tarih: 2026-11-06
dayanak: olcum
```
Ek (2026-11-06, kayıt 2026-11-07): Ölçülen yük (2026-11-06): API ~210 MB, Postgres ~65 MB, `beyin.py` ~30 MB; 2 GB bellekli makine yoğun anda sıkışır.

## k01 - Tek VPS üzerinde uygulama ve Postgres compose ile çalışır
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m01
```
test: backend.Tests/DeployDosyalariTests.cs::TheServerCompose_RunsTheAppAndPostgres_AsServicesOfOneFile
kısmen: sınanmayan kısım tek bir VPS olması (kiralık makine, dış hizmet) ve Caddy servisi; sunucu compose dosyasında Caddy yok, erişimi K-0020/m12 Tailscale'e bırakır

## k02 - Gece yedeği betiği veritabanını ve dosya klasörünü sunucu dışına yollar
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m02
```
test: backend.Tests/DeployDosyalariTests.cs::TheBackup_DumpsTheDatabase_AndSendsTheFolderEncryptedToB2_EveryDay
kısmen: sınanmayan kısım yedeğin gerçekten çalışıp sunucu dışına ulaşması (çalışan sunucu ve dış depo gerekir) ve saati; test yalnız betik, zamanlayıcı ve örnek ayar dosyasının içeriğini sınar, zamanlayıcı her gün sabah 06:00'da çalıştırır

## k03 - Kurulum sırası ve GitHub Actions eklenmesi sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m03
```
testlenemez: süreç hükmü: önce elle kurulum, oturunca otomatik dağıtım eklenir; otomatik dağıtım iş akışı henüz yazılmamış (depoda yok), sınanacak davranış yok

## k04 - APK'nın doğrudan kurulması sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m04
```
testlenemez: dağıtım biçimi bir süreçtir (APK elle kurulur, mağaza yayını yapılmaz); kodda sınanacak davranış yok

## k05 - Geliştirmede yalnız Postgres compose ile çalışır
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m05
```
test: backend.Tests/DeployDosyalariTests.cs::TheDevelopmentCompose_HasOnlyPostgres
kısmen: sınanmayan kısım sunucu ve alan adı alınana kadar yerelde çalışılması (zamana bağlı süreç); test yalnız geliştirme compose dosyasının Postgres'ten ibaret olmasını sınar

## k06 - Sağlayıcı seçimi sınanamaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m11
```
testlenemez: sağlayıcı ve işletim sistemi seçimi dış hizmettir (kiralık VPS), depodan görülmez

## k07 - Uygulama yalnız yerel adreste yayımlanır, veritabanı hiç yayımlanmaz
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m12
```
test: backend.Tests/DeployDosyalariTests.cs::TheServerCompose_PublishesTheAppOnLoopbackOnly_AndTheDatabaseNotAtAll
kısmen: sınanmayan kısım HTTPS'in tailscale serve ile verilmesi ve ağa Tailscale dışından erişilememesi (sunucudaki Tailscale kurulumu, dış hizmet); test yalnız kapıların yerel adrese bağlı olmasını sınar

## k08 - Yedek restic ile şifreli olarak B2'ye gider
```yaml
tur: k
durum: guncel
tarih: 2026-12-02
ilgili: m13
```
test: backend.Tests/DeployDosyalariTests.cs::TheBackup_DumpsTheDatabase_AndSendsTheFolderEncryptedToB2_EveryDay
kısmen: sınanmayan kısım şifrelemenin ve B2'ye yazmanın gerçekten çalışması (dış hizmet); test betikte restic kullanıldığını, örnek ayarda B2'nin S3 uyumlu deposunu ve parola alanını sınar

## g01 - Tek kullanıcılı uygulamaya tek sunucu yeter
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
```
Tek kullanıcılı uygulamaya tek sunucu yeter.

## g02 - Compose geliştirme ve sunucu kurulumunu aynı dosya biçiminde tutar
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
```
Compose, geliştirmedeki Postgres ile sunucudaki kurulumu aynı dosya biçiminde tutar.

## g03 - Caddy sertifikayı kendisi alır ve yeniler
```yaml
tur: g
durum: guncel
tarih: 2026-10-29
dayanak: kaynak
```
Caddy, sertifikayı kendisi alır ve yeniler.

## r02 - Kubernetes, bulut PaaS
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "Sunucu alınırken seçilen sağlayıcı Compose çalıştıramıyorsa."
karar-veren: kullanici
```
Bu ölçekte gereksiz karmaşa ya da ücret.

## r03 - Nginx + elle certbot
```yaml
tur: r
durum: guncel
tarih: 2026-10-29
dayanak: kullanici
yeniden-ac: "bilinmiyor (arandı, 2026-12-02)"
karar-veren: kullanici
```
Caddy aynı işi tek satırla yapar.

## b01 - Seçilenin bedeli belgede yazılmamış
```yaml
tur: b
durum: guncel
tarih: 2026-10-29
dayanak: cikarim
```
Gece yedeği için bir yedek hesabı açılması gerekir; yedek şifresi kaybolursa yedek açılmaz (şifre parola yöneticisinde saklanır). Karşılaştırma tablosu çıkarımdır, seçim kullanıcıdan (kullanıcı, sohbet, 2026-11-07).
