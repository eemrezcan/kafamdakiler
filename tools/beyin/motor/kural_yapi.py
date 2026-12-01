"""Yapı kuralları: Y1 raf ve ad, Y2 alanlar, Y4 madde kimliği (dosyada), Y5 numara, Y6 eski ad, Y8 biçim.

Her kural bir işlevdir: `kural(h) -> [Bulgu]`; `h.k` yargılanan durumun korpusudur (`kapi.Hal`).
"""
import re

from .bulgu import Bulgu
from .cekirdek_yolu import dil, kalip, madde as madde_modulu, ortak, ustbilgi
from .kayit import ISKELET, KIMLIK

ZORUNLU = {
    "karar": ("kimlik", "baslik", "tur", "soru", "sonuc", "kavramlar"),
    "gundem": ("kimlik", "baslik", "tur", "soru", "durum", "tarih", "kavramlar"),
    "uyumsuzluk": ("kimlik", "baslik", "tur", "ihlal", "ihlal-turu", "durum", "tarih", "kavramlar"),
    "ders": ("kimlik", "baslik", "tur", "tarih", "kavramlar"),
    "rehber": ("baslik", "tur"),
    "plan": ("baslik", "tur", "gorev", "durum"),
}
TUR_DEGERI = {"karar": "karar", "gundem": "gundem", "uyumsuzluk": "uyumsuzluk", "ders": "ders", "rehber": "not",
              "plan": "not"}
BOLUMLER = {"gundem": ("Neden açık", "Neyi engeller"), "uyumsuzluk": ("Kanıt",),
            "ders": ("Ne oldu", "Bedel", "Ne zaman → ne yap")}
DURUMLAR = {"gundem": ("acik", "kapandi"), "uyumsuzluk": ("acik", "kapandi"), "plan": ("acik", "bitti")}
IHLAL_TURLERI = ("yazilmadi", "yanlis-yazildi")
_IHLAL = re.compile(r"^[A-Z]{1,3}-\d{4}/[a-z]\d{2}$")
_SLUG = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
_TEKRAR = "madde kimliği tekrar ediyor"


def _b(kural, k, satir, mesaj, m=None):
    return Bulgu(kural, k.yol, satir, mesaj, kayit=k.ad_kimligi, madde=k.ref(m) if m else None)


def kavramlar_hatasi(deger):
    """`kavramlar` değeri geçerli mi: boş olamaz, en çok MAX_KAVRAM; hata metni ya da None."""
    liste = madde_modulu.kavram_listesi(deger)
    if not liste:
        return "kavramlar boş (en az bir kavram)"
    if len(liste) > ustbilgi.MAX_KAVRAM:
        return f"kavramlar en çok {ustbilgi.MAX_KAVRAM} olabilir ({len(liste)})"
    return None


# --- Y1 -----------------------------------------------------------------------------------------
def y1(h):
    """Y1: dosya kayıtlı bir rafta ve adı rafın biçiminde; README ve şablon raflarda yok; kimlik dosya adıyla aynı."""
    out = [Bulgu("Y1", yol, 1, neden) for yol, neden in h.k.rafsiz]
    for k in h.k.kayitlar.values():
        if k.raf.onekli and k.kimlik and k.kimlik != k.adtan_kimlik:
            out.append(_b("Y1", k, 1, f"kimlik {k.kimlik} dosya adındaki {k.adtan_kimlik} ile aynı değil"))
    return out


# --- Y2 -----------------------------------------------------------------------------------------
def _on_alan_hatalari(k):
    raf, h = k.raf, []
    if not k.ust_var:
        return [(1, "üst bilgi yok (dosya `---` ile başlamalı)")]
    for ad in ZORUNLU[raf.tur]:
        v = k.alan(ad)
        if v in (None, "", []):
            h.append((1, f"zorunlu alan eksik: {ad}"))
    if h:
        return h
    if k.alan("tur") != TUR_DEGERI[raf.tur]:
        h.append((1, f"tur {TUR_DEGERI[raf.tur]} olmalı: {k.alan('tur')!r}"))
    if "kavramlar" in ZORUNLU[raf.tur] and (e := kavramlar_hatasi(k.alanlar.get("kavramlar"))):
        h.append((1, e))
    if raf.onekli and not (KIMLIK.match(str(k.kimlik)) and k.kimlik.startswith(raf.onek + "-")):
        h.append((1, f"kimlik {raf.onek}-NNNN biçiminde olmalı: {k.kimlik!r}"))
    if "tarih" in ZORUNLU[raf.tur] and not ortak.tarih_mi(str(k.alan("tarih"))):
        h.append((1, f"tarih YYYY-AA-GG biçiminde olmalı: {k.alan('tarih')}"))
    if raf.tur == "karar" and k.alan("sonuc") not in ustbilgi.SONUCLAR:
        h.append((1, f"sonuc şunlardan biri olmalı: {', '.join(ustbilgi.SONUCLAR)}"))
    if raf.tur in DURUMLAR and str(k.alan("durum")).lower() not in DURUMLAR[raf.tur]:
        h.append((1, f"durum şunlardan biri olmalı: {', '.join(DURUMLAR[raf.tur])}"))
    if raf.tur == "uyumsuzluk":
        if not _IHLAL.match(str(k.alan("ihlal"))):
            h.append((1, "ihlal K-0012/m01 biçiminde (çiğnenen madde) olmalı"))
        if k.alan("ihlal-turu") not in IHLAL_TURLERI:
            h.append((1, f"ihlal-turu şunlardan biri olmalı: {', '.join(IHLAL_TURLERI)}"))
    if raf.tur == "plan" and not _SLUG.match(str(k.alan("gorev"))):
        h.append((1, f"gorev görev adı (küçük harf, rakam, tire) olmalı: {k.alan('gorev')!r}"))
    return h


def _madde_alan_hatalari(k):
    h = []
    for m in k.maddeler:
        satir, tur_ham = k.satir(m), m["alan"].get("tur")
        for ad in ("tur", "durum", "tarih"):
            if not str(m["alan"].get(ad) or "").strip():
                h.append((satir, f"{m['kimlik']}: zorunlu madde alanı eksik: {ad}"))
        if tur_ham and kalip.tur_adi(tur_ham) != kalip.HARF_TURLERI.get(m["harf"]):
            h.append((satir, f"{m['kimlik']}: blokta tur {tur_ham!r} ama başlıktaki harf {m['harf']!r}"))
        if m["alan"].get("tarih") and not ortak.tarih_mi(str(m["alan"]["tarih"])):
            h.append((satir, f"{m['kimlik']}: tarih YYYY-AA-GG biçiminde olmalı: {m['alan']['tarih']}"))
        if m["tur"] == kalip.HUKUM and not k.ham_alan(m, "karar-veren"):
            h.append((satir, f"{m['kimlik']}: hükümde zorunlu alan eksik: karar-veren"))
    return h


def _govde_hatalari(k):
    raf, h = k.raf, []
    parcalar = madde_modulu.bolumler(k.govde)[1]
    if raf.tur == "karar":
        if not k.maddeler:
            h.append((1, "kayıtta madde yok (`## m01 - başlık` + yaml bloğu)"))
        for baslik, _, no, madde, gecmis in parcalar:
            if not madde and not gecmis:
                h.append((k.ofset + no, f"madde başlığı `## <harf><NN> - <başlık>` biçiminde olmalı: {baslik}"))
        h.extend(_madde_alan_hatalari(k))
    elif raf.tur in BOLUMLER:
        var = {dil.katla(b) for b, _, _, _, _ in parcalar}
        h.extend((1, f"zorunlu bölüm eksik: ## {ad}") for ad in BOLUMLER[raf.tur] if dil.katla(ad) not in var)
    return h


def y2(h):
    """Y2: zorunlu alan ve tür (üst bilgi ve madde yaml'ı); doldurulmamış iskelet işareti ret."""
    out = []
    for k in h.k.kayitlar.values():
        for satir, mesaj in _on_alan_hatalari(k) + _govde_hatalari(k):
            out.append(_b("Y2", k, satir, mesaj))
        for no, s in enumerate(k.metin.split("\n"), 1):
            if ISKELET in s:
                out.append(_b("Y2", k, no, f"iskelet doldurulmamış: {ISKELET} işareti duruyor, yeri doldurulmalı"))
    return out


# --- Y4 (dosya içinde), Y8 ------------------------------------------------------------------------
def y4_dosya(h):
    """Y4 (dosya): madde kimliği dosyada tekil."""
    return [_b("Y4", k, k.satir(m), f"{m['kimlik']}: {_TEKRAR}")
            for k in h.k.kayitlar.values() for m in k.maddeler if any(_TEKRAR in x for x in m["hatalar"])]


def y8(h):
    """Y8: UTF-8, LF, üst bilgi ve madde ayrıştırıcısı hatasız (indeksle aynı ayrıştırıcı)."""
    out = []
    for k in h.k.kayitlar.values():
        out.extend(_b("Y8", k, s, m) for s, m in k.bicim_hatalari)
        out.extend(_b("Y8", k, 1, f"üst bilgi: {e}") for e in k.ust_hatalari)
        out.extend(_b("Y8", k, 1, f"madde: {e}") for e in k.ayr["hatalar"] if _TEKRAR not in e)
    for ad, ham in h.k.kok_icerik.items():
        if ad.endswith((".yaml", ".yml")):
            yol = f"{h.k.belge}/{ad}"
            try:
                ham.decode("utf-8")
            except UnicodeDecodeError:
                out.append(Bulgu("Y8", yol, 1, "UTF-8 değil"))
            if b"\r" in ham:
                out.append(Bulgu("Y8", yol, 1, "satır sonu LF olmalı (CR bulundu)"))
    return out


# --- Y5, Y6 ---------------------------------------------------------------------------------------
def y5(h):
    """Y5: önekli numara tek dosyada (dosya adı ve üst bilgi kimliği birlikte sayılır)."""
    sahipler = {}
    for k in h.k.kayitlar.values():
        for kim in {k.adtan_kimlik, k.kimlik} - {None}:
            sahipler.setdefault(kim, set()).add(k.yol)
    out = []
    for kim, yollar in sorted(sahipler.items()):
        if len(yollar) > 1:
            for yol in sorted(yollar):
                out.append(Bulgu("Y5", yol, 1, f"numara {kim} birden fazla dosyada: {', '.join(sorted(yollar - {yol}))}",
                                 kayit=kim))
    return out


def y6(h):
    """Y6: eski ad yalnız `aliases` alanında; göç adı alanı yok; bir ad tek kayda gider (harf katlama ile)."""
    adlar, out = {}, []
    for k in h.k.kayitlar.values():
        for ad in [k.ad_kimligi, *ustbilgi.liste(k.alanlar.get("aliases"))]:
            if ad:
                adlar.setdefault(dil.katla(ad).strip(), set()).add(k.yol)
    for k in h.k.kayitlar.values():
        for yasak in ("eski", "eski-ad", "eski-adlar"):
            if yasak in k.alanlar:
                out.append(_b("Y6", k, 1, f"`{yasak}` alanı yok: yeniden adlandırma için yalnız `aliases` kullanılır"))
        for ad in ustbilgi.liste(k.alanlar.get("aliases")):
            diger = sorted(adlar.get(dil.katla(ad).strip(), set()) - {k.yol})
            if diger:
                out.append(_b("Y6", k, 1, f"alias {ad!r} başka kayda da gidiyor: {', '.join(diger)}"))
    return out


def y9(h):
    """Y9: `raflar.yaml` tutarlı (okuma `raflar.oku`)."""
    if h.k.raflar is None:
        return [Bulgu("Y9", f"{h.k.belge}/raflar.yaml", 1, "raflar.yaml yok: belge klasörü raf kaydı olmadan denetlenmez")]
    return [Bulgu("Y9", f"{h.k.belge}/raflar.yaml", s, m) for s, m in h.k.raflar.hatalar]

