"""N1: boyut ve bölüm sınırı (tasarım kararı 13). Sınırlar `raflar.yaml`dadır; iki basamak: uyarı ve ret.

`giris.md`, rehber dosyası, rehberde tek bölüm ve plan dosyası karakterle sınırlanır. Karar kaydında karakter sınırı yok;
8'den fazla güncel hüküm varsa kapı uyarır (S8.2: bölünebilir mi?). Plan `plan-bekleme-gun` günden uzun değişmediyse uyarı (ret yok).
"""
import datetime
import os

from . import gitio
from .bulgu import RET, UYARI, Bulgu
from .cekirdek_yolu import kalip, madde as madde_modulu

HUKUM_ESIGI = 8


def _sinir(yol, kayit, uzunluk, ad, sinir, satir=1, ne="dosya"):
    uyari, ret = sinir
    if uzunluk > ret:
        return Bulgu("N1", yol, satir, f"{ne} {uzunluk} karakter: ret sınırı {ret} aşıldı ({ad}); bölünmeli", RET, kayit=kayit)
    if uzunluk > uyari:
        return Bulgu("N1", yol, satir, f"{ne} {uzunluk} karakter: uyarı sınırı {uyari} aşıldı ({ad})", UYARI, kayit=kayit)
    return None


def _son_degisim(h, k):
    t = gitio.son_degisim_tarihi(h.repo, k.yol) if h.repo else None
    if t:
        return t
    try:
        return datetime.date.fromtimestamp(os.stat(os.path.join(h.repo, k.yol)).st_mtime).isoformat()
    except (OSError, TypeError):
        return None


def n1(h):
    k_, out = h.k, []
    s = k_.raflar.sinirlar
    giris = k_.kok_metin("giris.md")
    if giris is not None and (b := _sinir(f"{k_.belge}/giris.md", None, len(giris), "giris", s["giris"])):
        out.append(b)
    for k in k_.turu("rehber"):
        if b := _sinir(k.yol, k.ad_kimligi, len(k.metin), "rehber", s["rehber"]):
            out.append(b)
        for baslik, metin, no, _, _ in madde_modulu.bolumler(k.govde)[1]:
            if b := _sinir(k.yol, k.ad_kimligi, len(baslik) + len(metin), "rehber-bolum", s["rehber-bolum"],
                           k.ofset + no, f"bölüm «{baslik}»"):
                out.append(b)
    for k in k_.turu("plan"):
        if b := _sinir(k.yol, k.ad_kimligi, len(k.metin), "plan", s["plan"]):
            out.append(b)
        t = _son_degisim(h, k)
        if t and (datetime.date.fromisoformat(h.bugun) - datetime.date.fromisoformat(t)).days > k_.raflar.plan_gun:
            out.append(Bulgu("N1", k.yol, 1, f"plan {k_.raflar.plan_gun} günden uzun süredir değişmedi (son: {t}): "
                                             "hasat edilip silinmeli ya da yürütülmeli", UYARI, kayit=k.ad_kimligi))
    for k in k_.turu("karar"):
        n = len(k.guncel_maddeler(kalip.HUKUM))
        if n > HUKUM_ESIGI:
            out.append(Bulgu("N1", k.yol, 1, f"{n} güncel hüküm var (>{HUKUM_ESIGI}): kayıt bölünebilir mi?", UYARI,
                             kayit=k.ad_kimligi))
    return out
