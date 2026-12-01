"""Muaf listesi (N3): yalnız eski kayıtlara ve yalnız kısalır. Dosya `muaf.yaml`: kural → kayıt ya da madde listesi.

    T1:
      - K-0007
    N2:
      - K-0060/m01

Yalnız eski eksikler muaf olabilir: dayanak (T1), ret koşulu ve kapsam dışı sahibi (T3), doğrulama (N2), bedel (N5).
Liste tabandan uzayamaz (yeni giriş ret); ilk kurulum (tabanda `raflar.yaml` yokken) tek sefer yazılabilir. Artık gerekmeyen
giriş uyarı verir. Muaf bir bulgu `kapi` çıktısında "muaf" olarak sayılır, saklanmaz.
"""
import re

from .bulgu import UYARI, Bulgu
from .cekirdek_yolu import ustbilgi

MUAF_KURALLAR = ("T1", "T3", "N2", "N5")
_GIRIS = re.compile(r"^[A-Z]{1,3}-\d{4}(?:/[a-z]\d{2,3})?$")
DOSYA = "muaf.yaml"


def oku(metin):
    """muaf.yaml metni → ({kural: [giriş]}, hatalar [(satır, mesaj)])."""
    if not (metin or "").strip():
        return {}, []
    ham, hatalar = ustbilgi.coz(metin)
    sonuc, hata = {}, [(1, h) for h in hatalar]
    for kural, v in ham.items():
        if kural not in MUAF_KURALLAR:
            hata.append((1, f"muaf listesinde kural {kural} olamaz (yalnız {', '.join(MUAF_KURALLAR)})"))
            continue
        liste = [] if v in (None, "") else (v if isinstance(v, list) else [str(v)])
        for g in liste:
            if not _GIRIS.match(str(g)):
                hata.append((1, f"{kural}: muaf girişi K-0007 ya da K-0007/m01 biçiminde olmalı: {g}"))
        sonuc[kural] = [str(g) for g in liste if _GIRIS.match(str(g))]
    return sonuc, hata


def giris_kumesi(sozluk):
    return {(k, g) for k, liste in sozluk.items() for g in liste}


def uygula(bulgular, sozluk):
    """(kalan bulgular, muaf sayısı, kullanılan {(kural, giriş)}); yalnız ret bulgusu muaf olur."""
    kalan, say, kullanilan = [], 0, set()
    for b in bulgular:
        gir = set(sozluk.get(b.kural, ()))
        hit = next((g for g in (b.madde, b.kayit) if g and g in gir), None)
        if hit and b.seviye == "ret":
            say += 1
            kullanilan.add((b.kural, hit))
        else:
            kalan.append(b)
    return kalan, say, kullanilan


def n3(h):
    """N3: muaf listesi tabandan uzamaz; geçersiz giriş ret; artık gereksiz giriş uyarı."""
    yol = f"{h.k.belge}/{DOSYA}"
    simdi, hatalar = oku(h.k.kok_metin(DOSYA))
    out = [Bulgu("N3", yol, s, m) for s, m in hatalar]
    for kural, g in sorted(giris_kumesi(simdi)):
        k, md = h.k.madde_bul(g)
        if k is None or ("/" in g and md is None):
            out.append(Bulgu("N3", yol, 1, f"{kural}: muaf girişi bir kayda çıkmıyor, listeden çıkarılmalı: {g}", UYARI))
    if h.t is not None and h.t.raflar is not None:
        eski, _ = oku(h.t.kok_metin(DOSYA))
        for kural, g in sorted(giris_kumesi(simdi) - giris_kumesi(eski)):
            out.append(Bulgu("N3", yol, 1, f"muaf listesi yalnız kısalır: yeni giriş yazılamaz ({kural}: {g}); "
                                           "eksik kayda yazılır"))
    return out


def gereksiz(yol, sozluk, kullanilan):
    return [Bulgu("N3", yol, 1, f"{k}: muaf girişi artık gereksiz (kural geçiyor): {g}", UYARI)
            for k, g in sorted(giris_kumesi(sozluk) - kullanilan)]
