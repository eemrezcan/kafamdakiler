"""`raflar.yaml` okuma ve tutarlılık (Y9). Raf adı, yolu, türü, öneki, `indeks`, `donuk` ve boyut sınırları dosyadadır.

Dosya beynin üst bilgi ayrıştırıcısıyla (`ustbilgi.coz`) okunur: tek düzey eşlem, satır içi eşlem ve liste yeter.
Tasarım kararı 13'ün sayıları varsayılandır; dosyada yazılmamış sınır varsayılana düşer. Sınır, `uyari < ret` iki basamaktır.
"""
import re
from dataclasses import dataclass

from . import cekirdek_yolu  # noqa: F401
from . import testbag
from .cekirdek_yolu import ustbilgi

TURLER = ("karar", "gundem", "uyumsuzluk", "ders", "rehber", "plan")
ONEKLI_TURLER = ("karar", "gundem", "uyumsuzluk", "ders")
RAF_ALANLARI = ("yol", "tur", "onek", "indeks", "donuk")
SINIR_ADLARI = ("giris", "rehber", "rehber-bolum", "plan")
VARSAYILAN_SINIRLAR = {"giris": (8000, 12000), "rehber": (20000, 40000), "rehber-bolum": (3000, 6000),
                       "plan": (20000, 40000)}
VARSAYILAN_PLAN_GUN = 14
KOK_VARSAYILAN = ("raflar.yaml", "muaf.yaml", "giris.md")
ATIF_MADDE = re.compile(r"^[A-Z]{1,3}-\d{4}/[a-z]\d{2}$")
_YOL = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
_ONEK = re.compile(r"^[A-Z]{1,3}$")
_ADLI_SATIR = re.compile(r"^  ([^\s:#\"'-][^:]*):")


@dataclass(frozen=True)
class Raf:
    ad: str
    yol: str
    tur: str
    onek: str          # "" ise önek yok
    indeks: bool
    donuk: bool

    @property
    def onekli(self):
        return self.tur in ONEKLI_TURLER


class Raflar:
    """Okunmuş `raflar.yaml`: `rafs` {ad: Raf}, `sinirlar`, `plan_gun`, `kok_dosyalari`, `degisiklikler`, `hatalar`."""

    def __init__(self):
        self.rafs, self.hatalar = {}, []                  # hatalar: [(satır, mesaj)]
        self.sinirlar = dict(VARSAYILAN_SINIRLAR)
        self.plan_gun = VARSAYILAN_PLAN_GUN
        self.ek_kok_dosyalari, self.degisiklikler = [], []
        self.test_kokleri = {}                            # {klasör: (diller)}: kararla test bağı (faz 4)

    @property
    def kok_dosyalari(self):
        return tuple(dict.fromkeys((*KOK_VARSAYILAN, *self.ek_kok_dosyalari)))

    def tura_gore(self, tur):
        return [r for r in self.rafs.values() if r.tur == tur]

    def yola_gore(self, yol):
        for r in self.rafs.values():
            if r.yol == yol:
                return r
        return None

    def onek_raf(self, onek):
        for r in self.rafs.values():
            if r.onek == onek:
                return r
        return None


def _satir(metin, anahtar):
    """Anahtarın geçtiği ilk satır no (bulunamazsa 1)."""
    for no, s in enumerate(metin.splitlines(), 1):
        if re.match(rf"^\s*{re.escape(anahtar)}\s*:", s):
            return no
    return 1


def _evet_hayir(deger, varsayilan):
    s = str(deger).strip().lower() if deger is not None else ""
    return varsayilan if s == "" else (True if s == "evet" else False if s == "hayir" else None)


def _tam_sayi(v):
    try:
        n = int(str(v).strip())
    except ValueError:
        return None
    return n if n > 0 else None


def oku(metin):
    """`raflar.yaml` metni → Raflar (tutarsızlıklar `hatalar` listesinde; hata varsa bile çözülebilen kısım döner)."""
    r = Raflar()
    ham, hatalar = ustbilgi.coz(metin)
    r.hatalar.extend((1, h) for h in hatalar)

    def hata(anahtar, mesaj):
        r.hatalar.append((_satir(metin, anahtar), mesaj))

    bilinen = {"kok-dosyalari", "kural-degisiklikleri", "sinirlar", "plan-bekleme-gun", "raflar", "test-kokleri"}
    for k in ham:
        if k not in bilinen:
            hata(k, f"bilinmeyen anahtar: {k}")
    ek = ham.get("kok-dosyalari")
    r.ek_kok_dosyalari = [str(x) for x in ek] if isinstance(ek, list) else []
    deg = ham.get("kural-degisiklikleri")
    r.degisiklikler = [str(x) for x in deg] if isinstance(deg, list) else []
    for d in r.degisiklikler:
        if not ATIF_MADDE.match(d):
            hata("kural-degisiklikleri", f"kural-degisiklikleri girdisi K-0012/m01 biçiminde olmalı: {d}")
    if "plan-bekleme-gun" in ham:
        n = _tam_sayi(ham["plan-bekleme-gun"])
        if n is None:
            hata("plan-bekleme-gun", "plan-bekleme-gun pozitif tam sayı olmalı")
        else:
            r.plan_gun = n
    r.test_kokleri, test_hatalari = testbag.kokleri_coz(ham.get("test-kokleri"))
    for m in test_hatalari:
        hata("test-kokleri", m)
    sinir = ham.get("sinirlar")
    if sinir is not None and not isinstance(sinir, dict):
        hata("sinirlar", "sinirlar eşlem olmalı")
    for ad, v in (sinir or {}).items() if isinstance(sinir, dict) else ():
        if ad not in SINIR_ADLARI:
            hata(ad, f"bilinmeyen sınır: {ad} ({', '.join(SINIR_ADLARI)})")
            continue
        uy, rt = (_tam_sayi(v.get("uyari")), _tam_sayi(v.get("ret"))) if isinstance(v, dict) else (None, None)
        if uy is None or rt is None or uy >= rt:
            hata(ad, f"sınır {ad}: {{uyari: N, ret: M}} ve 0 < uyari < ret olmalı")
        else:
            r.sinirlar[ad] = (uy, rt)
    _rafları_oku(r, ham.get("raflar"), metin, hata)
    return r


def _rafları_oku(r, ham, metin, hata):
    if not isinstance(ham, dict) or not ham:
        hata("raflar", "raflar eşlemi yok ya da boş: en az bir raf gerekli")
        return
    satirlar = metin.splitlines()
    basla = next((i for i, s in enumerate(satirlar) if s.startswith("raflar:")), 0)
    bitis = next((i for i in range(basla + 1, len(satirlar)) if satirlar[i][:1] not in (" ", "\t", "#", "")), len(satirlar))
    adlar = [m.group(1).strip() for s in satirlar[basla + 1:bitis] if (m := _ADLI_SATIR.match(s))]
    for ad in {a for a in adlar if adlar.count(a) > 1}:
        hata(ad, f"raf adı iki kez yazılmış: {ad}")
    yollar, onekler = {}, {}
    for ad, v in ham.items():
        if not isinstance(v, dict):
            hata(ad, f"raf {ad}: eşlem olmalı ({{yol: …, tur: …}})")
            continue
        for a in v:
            if a not in RAF_ALANLARI:
                hata(ad, f"raf {ad}: bilinmeyen alan {a} ({', '.join(RAF_ALANLARI)})")
        yol, tur, onek = str(v.get("yol") or ""), str(v.get("tur") or ""), str(v.get("onek") or "")
        ok = True
        if not _YOL.match(yol):
            hata(ad, f"raf {ad}: yol tek klasör adı olmalı (küçük harf, rakam, tire): {yol!r}")
            ok = False
        elif yol in yollar:
            hata(ad, f"raf {ad}: yol {yol} {yollar[yol]} rafında da var")
            ok = False
        if tur not in TURLER:
            hata(ad, f"raf {ad}: tur şunlardan biri olmalı: {', '.join(TURLER)}")
            ok = False
        if tur in ONEKLI_TURLER:
            if not _ONEK.match(onek):
                hata(ad, f"raf {ad}: {tur} rafı önek ister (1-3 büyük harf)")
                ok = False
            elif onek in onekler:
                hata(ad, f"raf {ad}: önek {onek} {onekler[onek]} rafında da var")
                ok = False
        elif onek:
            hata(ad, f"raf {ad}: {tur} rafı önek taşımaz")
            ok = False
        indeks = _evet_hayir(v.get("indeks"), tur != "plan")
        donuk = _evet_hayir(v.get("donuk"), tur == "karar")
        if indeks is None or donuk is None:
            hata(ad, f"raf {ad}: indeks ve donuk evet ya da hayir olmalı")
            ok = False
        if ok:
            yollar[yol], onekler[onek] = ad, ad
            r.rafs[ad] = Raf(ad, yol, tur, onek, indeks, donuk)
