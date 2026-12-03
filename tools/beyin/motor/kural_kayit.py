"""Kayıt içeriği kuralları: T1 gerekçe, T3 ret ve kapsam dışı, T5 güncel hüküm, N4 rehber, N5 bedel,
A1 açık kaydın tetiği ya da sahibi, A3 ihlal, A5 kapanış. N2 (doğrulama) ve B3 (test etiketi) `kural_test.py`dedir;
doğrulama satırlarını okuyan yardımcılar burada kalır.

Güncel madde tek yerde tanımlıdır (`Kayit.guncel_mi`): maddenin durumu güncel ve kayıt başka kayda yerini bırakmamış.
"""
import re

from . import kural_yapi
from .bulgu import Bulgu
from .cekirdek_yolu import dil, kalip, madde as madde_modulu, ortak, ustbilgi
from .kayit import ISKELET

DAYANAKLAR = ("kullanici", "olcum", "kaynak", "cikarim")
_ARANDI = re.compile(r"^bilinmiyor\s*\(\s*aran(?:dı|di)[,;\s]+(\d{4}-\d{2}-\d{2})\s*\)$", re.I)
_TARIH = re.compile(r"\d{4}-\d{2}-\d{2}")
_A_KIMLIK = re.compile(r"\bA-\d{4}\b")


def _b(kural, k, m, mesaj, seviye="ret"):
    return Bulgu(kural, k.yol, k.satir(m), mesaj, seviye, kayit=k.ad_kimligi, madde=k.ref(m) if m else None)


def _karar_kayitlari(h):
    return h.k.turu("karar")


def dayanak_durumu(ham):
    """Gerekçenin dayanağı: ("ok", sinif) | ("arandi", tarih) | ("bilinmiyor", None) | ("gecersiz", None) | ("yok", None).
    Dayanak sözcükleri bu repoların sözcükleridir (S3): kullanici olcum kaynak cikarim; `bilinmiyor` yalnız
    `bilinmiyor (arandı, YYYY-AA-GG)` biçiminde kabul edilir (K-0194/m02: uydurulmaz)."""
    s = " ".join(str(ham or "").split()).lower()
    if not s:
        return "yok", None
    if s in DAYANAKLAR:
        return "ok", s
    m = _ARANDI.match(s)
    if m and ortak.tarih_mi(m.group(1)):
        return "arandi", m.group(1)
    return ("bilinmiyor" if s == "bilinmiyor" else "gecersiz"), None


def bilgi_yok(metin):
    """Metin yalnız "bilinmiyor" ya da "Belgede yazılmamış" yer tutucusu mu (aranmış ya da sebebi yazılı biçimleri hariç)."""
    s = " ".join(str(metin or "").split())
    if _ARANDI.match(s.lower()):
        return False
    k = dil.katla(s)
    return k == "bilinmiyor" or k.startswith("belgede yazilmamis")


# --- T1 ---------------------------------------------------------------------------------------
def t1(h):
    """T1: güncel hükmü olan kaydın gerekçesi var; her güncel gerekçenin dayanağı yazılı (bilinmiyor yalnız "arandı, tarih")."""
    out = []
    for k in _karar_kayitlari(h):
        hukumler, gerekceler = k.guncel_maddeler(kalip.HUKUM), k.guncel_maddeler(kalip.GEREKCE)
        if hukumler and not gerekceler:
            out.append(_b("T1", k, hukumler[0], "kayıtta güncel gerekçe (g) yok: her hüküm bir gerekçe ister"))
        for g in gerekceler:
            durum, _ = dayanak_durumu(g["alan"].get("dayanak"))
            if durum == "yok":
                out.append(_b("T1", k, g, f"{g['kimlik']}: gerekçede dayanak yok (kullanici olcum kaynak cikarim)"))
            elif durum == "bilinmiyor":
                out.append(_b("T1", k, g, f"{g['kimlik']}: dayanak `bilinmiyor` yalnız `bilinmiyor (arandı, YYYY-AA-GG)` "
                                          "biçiminde, aranmış olarak yazılır"))
            elif durum == "gecersiz":
                out.append(_b("T1", k, g, f"{g['kimlik']}: dayanak tanınmıyor: {g['alan'].get('dayanak')!r}"))
    return out


# --- T3 ---------------------------------------------------------------------------------------
def t3(h):
    """T3: ret gövdesi ve yeniden-ac; kapsam dışı maddenin sahibi; ertelenenin tetiği."""
    out = []
    for k in _karar_kayitlari(h):
        for m in k.guncel_maddeler(kalip.RET):
            if not m["govde"].strip():
                out.append(_b("T3", k, m, f"{m['kimlik']}: ret gövdesi boş (elenen seçeneğin somut sebebi yazılır)"))
            ac = k.ham_alan(m, "yeniden-ac")
            if not ac or bilgi_yok(ac):
                out.append(_b("T3", k, m, f"{m['kimlik']}: yeniden-ac yok ya da aranmamış: koşul yazılır; koşul yoksa "
                                          "`bilinmiyor (kullanıcı koşul söylemedi)`, `bilinmiyor (arandı, YYYY-AA-GG)` "
                                          "ya da `yok (kullanıcı: kalıcı)`"))
        for m in k.guncel_maddeler(kalip.KAPSAM_DISI):
            if not k.ham_alan(m, "sahip"):
                out.append(_b("T3", k, m, f"{m['kimlik']}: kapsam dışı maddenin sahibi yok (sahip: …)"))
        for m in k.guncel_maddeler(kalip.ERTELENDI):
            if not (k.ham_alan(m, "tetik") or m.get("tetik")):
                out.append(_b("T3", k, m, f"{m['kimlik']}: ertelenen maddenin tetiği yok (tetik: …)"))
    return out


# --- T5 ---------------------------------------------------------------------------------------
def t5(h):
    """T5: güncel kayıtta hüküm var; sonucu ret olan kayıtta ret maddesi, ertelenende ertelendi maddesi."""
    out = []
    for k in _karar_kayitlari(h):
        if not k.guncel or not k.maddeler:
            continue
        sonuc = k.alan("sonuc")
        tur = {"ret": kalip.RET, "ertelendi": kalip.ERTELENDI}.get(sonuc, kalip.HUKUM)
        gecmis = any(m["tur"] == tur for m in k.maddeler)           # hepsi yerini aldıysa kayıt "tümü eski" sayılır
        if not any(m["tur"] == tur and k.guncel_mi(m) for m in k.maddeler) and not gecmis:
            ad = {kalip.RET: "ret (r)", kalip.ERTELENDI: "ertelendi (e)", kalip.HUKUM: "hüküm (m)"}[tur]
            out.append(_b("T5", k, None, f"güncel kayıtta {ad} maddesi yok (sonuc: {sonuc})"))
    return out


# --- N2 ---------------------------------------------------------------------------------------
FORMLAR = ("test", "kirma denemesi", "testlenemez", "kodla gelecek", "uyumsuz")
BICIM_OZETI = ("`test: <yol ya da ad>`, `kırma denemesi: <YYYY-AA-GG> <komut>`, `testlenemez: <sebep>`, `kodla gelecek`, "
               "`uyumsuz: A-NNNN`")


def dogrulama_satirlari(metin):
    """Metindeki doğrulama satırları: [(biçim, değer)]. Satır `- ` ile başlayabilir; anahtar harf katlanır."""
    sonuc = []
    for satir in (metin or "").splitlines():
        s = re.sub(r"^[-*+]\s+", "", satir.strip())
        ad, ayrac, deger = s.partition(":")
        anahtar = " ".join(dil.katla(ad).split())
        if anahtar in FORMLAR and (ayrac or anahtar == "kodla gelecek"):
            sonuc.append((anahtar, deger.strip().strip("`").strip()))
    return sonuc


def _gecerli(anahtar, deger):
    if ISKELET in deger:
        return False
    if anahtar == "test":
        return len(deger) >= 3
    if anahtar == "kirma denemesi":
        t = _TARIH.search(deger)
        return bool(t) and len(deger.replace(t.group(0), "").strip(" ·,;:-")) >= 3
    if anahtar == "testlenemez":
        return len(deger) >= 3
    if anahtar == "uyumsuz":
        return bool(_A_KIMLIK.search(deger))
    return True



def _dogrulama_kaynaklari(k, hukum):
    """Hükmü anan doğrulama metinleri: hükmün `dogrulama` alanı ve hükmü `ilgili`/gövdede anan güncel `k` maddeleri."""
    metinler = []
    if k.ham_alan(hukum, "dogrulama"):
        metinler.append(k.ham_alan(hukum, "dogrulama"))
    an = re.compile(rf"(?<![\w-]){re.escape(hukum['kimlik'])}(?![\w-])")
    for d in k.guncel_maddeler(kalip.DOGRULAMA):
        if an.search(k.ham_alan(d, "ilgili")) or an.search(d["govde"]) or an.search(d["baslik"]):
            metinler.append(d["govde"])
    return metinler


def _uyumsuz_hatasi(h, k, hukum, deger):
    a = _A_KIMLIK.search(deger).group(0)
    kayit = h.k.kayit(a)
    if kayit is None or kayit.raf.tur != "uyumsuzluk":
        return f"uyumsuz: {a} diye bir uyumsuzluk kaydı yok"
    if kayit.alan("ihlal") != k.ref(hukum):
        return f"{a} bu hükmü ({k.ref(hukum)}) çiğnenen madde olarak anmıyor (ihlal: {kayit.alan('ihlal')})"
    return None


# --- N4, N5 -----------------------------------------------------------------------------------
def n4(h):
    """N4: rehberde `soru` ve `kavramlar`; her `##` bölümünde `kavramlar:` satırı."""
    out = []
    for k in h.k.turu("rehber"):
        if not str(k.alan("soru") or "").strip():
            out.append(Bulgu("N4", k.yol, 1, "rehberde `soru` yok (kayıt tek soruyu cevaplar)", kayit=k.ad_kimligi))
        if (e := kural_yapi.kavramlar_hatasi(k.alanlar.get("kavramlar"))):
            out.append(Bulgu("N4", k.yol, 1, f"rehberde {e}", kayit=k.ad_kimligi))
        for b in k.bolumler:
            if not b["kavramlar"]:
                out.append(Bulgu("N4", k.yol, k.ofset + b["satir"],
                                 f"bölümde `kavramlar: a, b` satırı yok (başlığın altındaki ilk satır): {b['baslik']}",
                                 kayit=k.ad_kimligi))
            elif len(b["kavramlar"]) > ustbilgi.MAX_KAVRAM:
                out.append(Bulgu("N4", k.yol, k.ofset + b["satir"], f"bölümde en çok {ustbilgi.MAX_KAVRAM} kavram: {b['baslik']}",
                                 kayit=k.ad_kimligi))
    return out


def n5(h):
    """N5: güncel ret varsa güncel bedel (b) maddesi (S2: bedel seçilenin eksisidir). "Belgede yazılmamış" ve çıplak
    "bilinmiyor" bedel sayılmaz; aranmışsa `bilinmiyor (arandı, YYYY-AA-GG)` yazılır (K-0194/m02: bedel uydurulmaz)."""
    out = []
    for k in _karar_kayitlari(h):
        if not k.guncel_maddeler(kalip.RET):
            continue
        bedeller = k.guncel_maddeler(kalip.BEDEL)
        if not bedeller:
            out.append(_b("N5", k, None, "kayıtta ret (r) var ama bedel (b) maddesi yok: bedel seçilenin eksisini söyler"))
        elif all(bilgi_yok(b["govde"]) for b in bedeller):
            out.append(_b("N5", k, bedeller[0], f"{bedeller[0]['kimlik']}: bedel yazılmamış (yer tutucu); aranmışsa "
                                                "`bilinmiyor (arandı, YYYY-AA-GG)` yazılır"))
    return out


# --- A1, A3, A5 ---------------------------------------------------------------------------------
def _acik_kayitlar(h):
    return [k for t in ("gundem", "uyumsuzluk") for k in h.k.turu(t)]


def a1(h):
    """A1: açık kayıt kapanabilir: sahibi ya da tetiği yazılı."""
    return [Bulgu("A1", k.yol, 1, "açık kayıt sahip ya da tetik ister (en az biri): sahip: emre | tetik: YYYY-AA-GG",
                  kayit=k.ad_kimligi)
            for k in _acik_kayitlar(h) if k.acik_mi and not (k.alan("sahip") or k.alan("tetik"))]


def a3(h):
    """A3: ihlal edilen madde gerçek bir hükümdür (açık kayıtta güncel olmalı; kapalıda var olması yeter)."""
    out = []
    for k in h.k.turu("uyumsuzluk"):
        ref = str(k.alan("ihlal") or "")
        hedef, m = h.k.madde_bul(ref)
        if not ref:
            continue
        if hedef is None or m is None:
            out.append(Bulgu("A3", k.yol, 1, f"çiğnenen madde bulunamadı: {ref}", kayit=k.ad_kimligi))
        elif m["tur"] != kalip.HUKUM:
            out.append(Bulgu("A3", k.yol, 1, f"ihlal {ref} bir hüküm (m) değil", kayit=k.ad_kimligi))
        elif k.acik_mi and not hedef.guncel_mi(m):
            out.append(Bulgu("A3", k.yol, 1, f"ihlal {ref} güncel değil: yerini almış hüküm çiğnenemez", kayit=k.ad_kimligi))
    return out


def a5_kapanis(h):
    """A5 (kapanış): kapanan gündem ve uyumsuzlukta sonuç, tarih ve `## Kapanış` bölümü yazılıdır."""
    out = []
    for k in _acik_kayitlar(h):
        if not k.kapali_mi:
            continue
        if not str(k.alan("kapanis-sonucu") or "").strip():
            out.append(Bulgu("A5", k.yol, 1, "kapanan kayıtta `kapanis-sonucu` yok", kayit=k.ad_kimligi))
        if not ortak.tarih_mi(str(k.alan("kapanis-tarihi") or "")):
            out.append(Bulgu("A5", k.yol, 1, "kapanan kayıtta `kapanis-tarihi` (YYYY-AA-GG) yok", kayit=k.ad_kimligi))
        kapanis = [m for b, m, _, md, g in madde_modulu.bolumler(k.govde)[1] if dil.katla(b) == "kapanis"]
        if not any(x.strip() for x in kapanis):
            out.append(Bulgu("A5", k.yol, 1, "kapanan kayıtta dolu `## Kapanış` bölümü yok", kayit=k.ad_kimligi))
    return out
