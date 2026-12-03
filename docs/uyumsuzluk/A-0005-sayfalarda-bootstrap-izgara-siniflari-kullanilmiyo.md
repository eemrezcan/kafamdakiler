---
kimlik: A-0005
baslik: Sayfalarda Bootstrap ızgara sınıfları kullanılmıyor
tur: uyumsuzluk
ihlal: K-0018/m02
ihlal-turu: yanlis-yazildi
durum: acik
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [bootstrap, mobile-first]
---

# A-0005 - Sayfalarda Bootstrap ızgara sınıfları kullanılmıyor

## Kanıt
K-0018/m02 görünümün Bootstrap 5 ile ve mobile-first ızgarada (`col-12 col-md-6` gibi) yazılmasını ister. Bootstrap 5 yüklü (`backend/Pages/Shared/_Layout.cshtml:61`, `:240`), `container` sınıfı kullanılıyor, `viewport` meta etiketi var (`:54`). Ama `backend/Pages` altındaki hiçbir `.cshtml` dosyasında `col-*` ızgara sınıfı yok; yerleşim kendi `kd-*` sınıflarıyla ve `backend/wwwroot/css/site.css` ile kurulmuş. Koşturulabilir kanıt: `grep -rlE 'class="[^"]*\bcol-' backend/Pages --include=*.cshtml` boş döner.

Yorum: web temasının sonradan yeniden yapılması (K-0022, K-0024) ızgara yerine kendi CSS'ine geçmiş olabilir; öyleyse m02 eskimiştir. Bu kayıt yalnız kod ile hüküm arasındaki farkı yazar.

Risk: yok, görünüm etkilenir, veri ve yetki etkilenmez. Karar metnine ve koda dokunulmadı; karar sahibi m02'yi yerine alınmış sayar mı, kod mu değişir, kararı verir.
