"""Bağ kuralları: B1 atıf ve bağlantı gerçek bir yere çıkar, D2 yerini-alan zinciri gerçek ve döngüsüz, D3 düşürmenin sebebi yazılı."""
import posixpath
import re

from .bulgu import Bulgu
from .cekirdek_yolu import kalip, madde as madde_modulu
from .kayit import KIMLIK

_BAGLANTI = re.compile(r"\[[^\]\n]*\]\(([^)\s]+)\)")
_CIT = re.compile(r"^[ \t]*(```|~~~)[ \t]*([\w-]*)")
_DIS = ("http://", "https://", "mailto:", "tel:", "#", "/")


def _taranacak_satirlar(metin):
    """(satır no, satır): kod çitleri atlanır; `yaml` çitleri (madde alanları: ilgili, yerini-alan) taranır."""
    cit, tara = False, True
    for no, s in enumerate(metin.split("\n"), 1):
        m = _CIT.match(s)
        if m:
            cit = not cit
            tara = (m.group(2).lower() == "yaml") if cit else True
            continue
        if not cit or tara:
            yield no, s


def _baglanti_hatalari(h, yol, metin, kayit=None):
    out = []
    for no, s in _taranacak_satirlar(metin):
        for hedef in _BAGLANTI.findall(s):
            if hedef.startswith(_DIS) or "://" in hedef:
                continue
            temiz = hedef.split("#", 1)[0].split("?", 1)[0]
            if not temiz or "<" in temiz:
                continue
            yeni = posixpath.normpath(posixpath.join(posixpath.dirname(yol), temiz))
            if yeni.startswith("..") or h.k.kaynak.var(yeni):
                continue
            out.append(Bulgu("B1", yol, no, f"bağlantı gerçek bir yere çıkmıyor: {hedef}", kayit=kayit))
    return out


def b1(h):
    """B1: kimlik atfı (K-0012, K-0012/m01) ve Markdown bağlantısı gerçek bir kayda, maddeye ve dosyaya çıkar (ret dahil).
    Başka projeye atıf (`proje:K-0004`) ve rafta öneki olmayan örüntüler (`UTF-8`) atlanır."""
    onekler = {r.onek for r in h.k.raflar.rafs.values() if r.onek}
    out = []
    for k in h.k.kayitlar.values():
        for no, s in _taranacak_satirlar(k.metin):
            for proje, onek, kimlik, md in madde_modulu.atiflar(s):
                if proje or onek not in onekler:
                    continue
                hedef = h.k.kayit(kimlik)
                if hedef is None:
                    out.append(Bulgu("B1", k.yol, no, f"atıf gerçek bir kayda çıkmıyor: {kimlik}", kayit=k.ad_kimligi))
                elif md and hedef.madde(md) is None:
                    out.append(Bulgu("B1", k.yol, no, f"atıf gerçek bir maddeye çıkmıyor: {kimlik}/{md}", kayit=k.ad_kimligi))
        out.extend(_baglanti_hatalari(h, k.yol, k.metin, k.ad_kimligi))
    giris = h.k.kok_metin("giris.md")
    if giris:
        out.extend(_baglanti_hatalari(h, f"{h.k.belge}/giris.md", giris))
    return out


def _hedefler(k, m):
    """`yerini-alan` hedefleri: virgül ya da boşlukla ayrılmış madde (K-0012/m01, yerelde m01) ve kayıt (K-0012) atıfları."""
    return [t for t in re.split(r"[,;\s]+", k.ham_alan(m, "yerini-alan")) if t]


def _zincir_hatasi(h, k, m, yol=()):
    """Maddenin yerini-alan zincirindeki ilk sorun (metin) ya da None: hedef gerçek, zincir döngüsüz ve düşmüş maddede bitmez.
    Kayıt düzeyinde hedef (`K-0029`) kaydın var olmasını ister; yerine birden çok madde geçebilir."""
    anahtar = (k.yol, m["kimlik"])
    if anahtar in yol:
        return f"yerini-alan zinciri döngü kuruyor ({k.ref(m)})"
    hedefler = _hedefler(k, m)
    if not hedefler:
        return "yerini-alan yok: yerine geçen madde yazılmalı (K-0012/m01)"
    for t in hedefler:
        if KIMLIK.match(t):
            if h.k.kayit(t) is None:
                return f"yerini-alan {t} gerçek bir kayıt değil"
            continue
        hk, hm = h.k.madde_bul(t, yerel=k)
        if hm is None:
            return f"yerini-alan {t} gerçek bir madde değil"
        if hm["durum"] == kalip.YERINI_ALDI:
            if e := _zincir_hatasi(h, hk, hm, yol + (anahtar,)):
                return e
        elif hm["durum"] == kalip.DUSTU:
            return f"yerini-alan zinciri düşmüş bir maddede bitiyor ({hk.ref(hm)})"
    return None


def d2(h):
    """D2: yerini-aldı olan her maddenin `yerini-alan`ı gerçek bir maddeye çıkar; zincir döngüsüz ve düşmemiş maddede biter."""
    out = []
    for k in h.k.turu("karar"):
        for m in k.maddeler:
            if m["durum"] == kalip.YERINI_ALDI and (e := _zincir_hatasi(h, k, m)):
                out.append(Bulgu("D2", k.yol, k.satir(m), f"{m['kimlik']}: {e}", kayit=k.ad_kimligi, madde=k.ref(m)))
    return out


def d3(h):
    """D3: düşen maddenin sebebi (`dusurme`) yazılı."""
    return [Bulgu("D3", k.yol, k.satir(m), f"{m['kimlik']}: düşürmenin sebebi yok (dusurme: …)", kayit=k.ad_kimligi,
                  madde=k.ref(m))
            for k in h.k.turu("karar") for m in k.maddeler
            if m["durum"] == kalip.DUSTU and len(k.ham_alan(m, "dusurme")) < 3]
