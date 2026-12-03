---
kimlik: A-0001
baslik: Panelde izin değişince security stamp güncellenmiyor
tur: uyumsuzluk
ihlal: K-0009/m04
ihlal-turu: yanlis-yazildi
durum: acik
tarih: 2026-12-02
tetik: "tam set faz 9: hüküm kodla karşılaştırıldı"
kavramlar: [security-stamp, yetki]
---

# A-0001 - Panelde izin değişince security stamp güncellenmiyor

## Kanıt
K-0009/m04 izin değişince `UpdateSecurityStampAsync` çağrılıp eski token'ın geçersiz olmasını ister. Kod bunu bilerek yapmıyor: `backend/Yonetim/YonetimIslemleri.cs:70-71` yorumu "No security stamp change here"; `IzinAyarlaAsync` (satır 73-87) yalnız `AddClaimAsync` ve `RemoveClaimAsync` çağırır. Stamp yalnız oturumları kapatma düğmesinde (`AsistaninOturumlariniKapatAsync`, satır 103) ve şifre yenilemede değişir.

Çakışma çözümü: K-0009/m07 (aynı kararın sonraki eki) izinleri her istekte veritabanından okutur; bu yüzden izin kapanınca token'ın geçersiz olmasına gerek kalmaz ve Asistan oturumda kalır. Kod m07'ye uyar, m04 eskimiş görünür. Koşturulabilir kanıt: `dotnet test backend.Tests --filter "FullyQualifiedName~Permission_OpenedAndClosed_TakesEffectOnTheNextRequest_WithTheSameToken"` aynı token'la izin açılıp kapanır (token geçersiz olmaz).

Risk: yok, izin kapanması anında etkilidir (fail closed, `IzinleriVeritabanindanOku.cs`). Karar metnine ve koda dokunulmadı; karar sahibi m04'ü yerine alınmış sayar mı, kod mu değişir, kararı verir.
