"""Okunmuş kayıt ve kayıt kümesi (korpus). Okuma beynin ayrıştırıcısıdır; motor ikinci bir ayrıştırıcı yazmaz.

`Kayit` = `ustbilgi.oku` + `madde.ayristir` (indeksin `kaynak.not_kaydi`sinin kullandığı aynı iki çağrı, K-0055/m01):
maddeler indeksle birebir aynıdır. Satır numaraları dosyaya göredir (`ofset` + maddenin gövdedeki satırı).
"""
import re

from . import cekirdek_yolu  # noqa: F401
from .cekirdek_yolu import kalip, madde as madde_modulu, ustbilgi

KONU = r"[a-z0-9]+(?:-[a-z0-9]+)*"
ATIF_BIR = re.compile(r"^(?:([A-Z]{1,3}-\d{4})[/ ])?([a-z]\d{2,3})$")
KIMLIK = re.compile(r"^[A-Z]{1,3}-\d{4}$")
ISKELET = "<<doldur>>"


def ad_coz(raf, ad):
    """Dosya adı rafın biçimine uyuyorsa (kimlik ya da None, ok); önekli: ÖNEK-NNNN-konu.md, öbürü konu.md."""
    if raf.onekli:
        m = re.fullmatch(rf"({re.escape(raf.onek)})-(\d{{4}})-({KONU})\.md", ad)
        return (f"{m.group(1)}-{m.group(2)}" if m else None), m is not None
    return None, re.fullmatch(rf"{KONU}\.md", ad) is not None


def _ofset(metin, govde):
    k = len(metin) - len(govde)
    return metin.count("\n", 0, k) if k > 0 and metin.endswith(govde) else 0


class Kayit:
    def __init__(self, yol, raf, ham, adtan_kimlik=None):
        self.yol, self.raf, self.ham, self.adtan_kimlik = yol, raf, ham, adtan_kimlik
        self.bicim_hatalari = []          # [(satır, mesaj)]: Y8
        try:
            self.metin = ham.decode("utf-8")
        except UnicodeDecodeError as e:
            self.metin = ham.decode("utf-8", "replace")
            self.bicim_hatalari.append((1, f"UTF-8 değil (bayt {e.start})"))
        if self.metin.startswith("﻿"):
            self.bicim_hatalari.append((1, "BOM var; dosya BOM'suz UTF-8 olmalı"))
        if "\r" in self.metin:
            self.bicim_hatalari.append((1, "satır sonu LF olmalı (CR bulundu)"))
        self.alanlar, self.govde, self.ust_hatalari = ustbilgi.oku(self.metin)
        self.ust_var = bool(self.alanlar) or (not self.ust_hatalari and self.metin.startswith("---"))
        self.ayr = madde_modulu.ayristir(self.govde)
        self.ofset = _ofset(self.metin, self.govde)
        self.maddeler = self.ayr["maddeler"] if self.ayr["bicim"] == "maddeli" else []
        self.bolumler = self.ayr["maddeler"] if self.ayr["bicim"] == "bolum" else []
        self._md = {}
        for m in self.maddeler:
            self._md.setdefault(m["kimlik"], m)

    # --- alanlar -----------------------------------------------------------------------------
    def alan(self, ad):
        v = self.alanlar.get(ad)
        return v.strip() if isinstance(v, str) else v

    @property
    def kimlik(self):
        v = self.alan("kimlik")
        return v if isinstance(v, str) and v else None

    @property
    def ad_kimligi(self):
        """Kayıt kimliği: üst bilgideki, yoksa dosya adındaki."""
        return self.kimlik or self.adtan_kimlik

    @property
    def guncel(self):
        return not self.alan("yerine") and not self.alan("dustu")

    @property
    def acik_mi(self):
        return str(self.alan("durum") or "").lower() == "acik"

    @property
    def kapali_mi(self):
        return str(self.alan("durum") or "").lower() == "kapandi"

    # --- maddeler -----------------------------------------------------------------------------
    def madde(self, mid):
        return self._md.get(mid)

    def ref(self, m):
        return f"{self.ad_kimligi}/{m['kimlik']}" if self.ad_kimligi else f"{self.yol}#{m['kimlik']}"

    def satir(self, m=None):
        return self.ofset + m["satir"] if m else 1

    def guncel_mi(self, m):
        """Güncel madde: kendi durumu güncel ve kayıt başka kayda yerini bırakmamış (tek tanım, tüm kurallar bunu sorar)."""
        return m["durum"] == kalip.GUNCEL and self.guncel

    def guncel_maddeler(self, tur):
        return [m for m in self.maddeler if m["tur"] == tur and self.guncel_mi(m)]

    def ham_alan(self, m, ad):
        """Madde yaml'ında değer; metne çevrilmiş ve kırpılmış ('' = yok)."""
        v = m["alan"].get(ad)
        if isinstance(v, (list, tuple)):
            return ", ".join(str(x) for x in v).strip()
        return "" if v is None else str(v).strip()


class Korpus:
    """Bir repo durumundaki (çalışma ağacı ya da bir commit) belge kümesi."""

    def __init__(self, kaynak, belge, raflar=None, raflar_metin=None):
        self.kaynak, self.belge, self.raflar, self.raflar_metin = kaynak, belge, raflar, raflar_metin
        self.kayitlar = {}        # yol → Kayit
        self.rafsiz = []          # (yol, neden): Y1
        self.dosya_yollari = []   # belge klasöründeki bütün belge dosyaları (md, yaml, yml)
        self.kok_icerik = {}      # belge köküne göre ad → bayt (raflar.yaml, muaf.yaml, giris.md)
        self.kimlikler = {}       # kimlik → [Kayit]

    def ekle(self, k):
        self.kayitlar[k.yol] = k
        if k.ad_kimligi:
            self.kimlikler.setdefault(k.ad_kimligi, []).append(k)

    def kayit(self, kimlik):
        k = self.kimlikler.get(kimlik)
        return k[0] if k else None

    def turu(self, tur):
        return sorted((k for k in self.kayitlar.values() if k.raf.tur == tur), key=lambda k: k.yol)

    def madde_bul(self, ref, yerel=None):
        """Atıf (`K-0060/m01`, `K-0060 m01`, yerelde `m01`, yalnız `K-0060`) → (Kayit ya da None, madde ya da None)."""
        ref = (ref or "").strip()
        if KIMLIK.match(ref):
            return self.kayit(ref), None
        m = ATIF_BIR.match(ref)
        if not m:
            return None, None
        k = self.kayit(m.group(1)) if m.group(1) else yerel
        return (k, k.madde(m.group(2))) if k else (None, None)

    def kok_metin(self, ad):
        b = self.kok_icerik.get(ad)
        return None if b is None else b.decode("utf-8", "replace")
