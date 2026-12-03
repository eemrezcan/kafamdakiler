---
baslik: "Kafamdakiler: nasıl çalıştırılır"
tur: not
soru: "Uygulama yerelde nasıl kurulup çalıştırılır?"
kavramlar: [çalıştırma, kurulum, docker-compose]
---

# Kafamdakiler: nasıl çalıştırılır

## Nasıl çalıştırılır
kavramlar: çalıştırma, kurulum, migration
Kurulum, veritabanı, migration ve çalıştırma adımları kök dizindeki `README.md` içindedir; mobil için `mobile/README.md`. Kısaca:

```sh
docker compose up -d                       # geliştirme Postgres'i
dotnet ef database update --project backend
dotnet run --project backend --launch-profile http   # web ve API: http://localhost:5051, API belgesi /scalar
cd mobile && flutter pub get && flutter run --dart-define=API_URL=http://localhost:5051
```
