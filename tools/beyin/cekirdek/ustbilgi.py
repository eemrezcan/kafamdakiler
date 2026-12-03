"""Not üst bilgisi: düz YAML alt kümesi (skaler, tırnaklı metin, satır içi ve blok liste, tek düzey eşlem).

Eşlem (proje kartı alanları: `kod_kokleri`, `onekler`, `dis_kayitlar`): anahtarın altında girintili `ad: değer`
satırları; değer skaler, satır içi liste ya da satır içi eşlem (`{zincir: backend, tur: karar}`) olabilir.

Okuma hoşgörülüdür (hata listesi döner, not düşmez); yazma yalnız üst bilgi satırlarına
dokunur, gövdeyi ve bilinmeyen anahtarları olduğu gibi bırakır.
"""
import re

from .ortak import BeyinHata, tarih_mi

_ACILIS = re.compile(r"---[ \t]*(\r?\n)")
_KAPANIS = re.compile(r"^(?:---|\.\.\.)[ \t]*(?:\r?\n|\Z)", re.M)
_ANAHTAR = re.compile(r"([^\W\d][\w-]*)[ \t]*:(?:[ \t]+(.*))?")
_OGE = re.compile(r"[ \t]*-(?:[ \t]+(.*))?")
_DUZ_GUVENLI = re.compile(r"[^\s\[\]{}\"'#&*!|>%@`,?:-][^\[\]{}\"'#,\n]*")
_SAYI = re.compile(r"[-+]?(\d[\d_]*)?\.?\d+([eE][-+]?\d+)?")
_OZEL = {"true", "false", "null", "yes", "no", "on", "off", "~"}
_ESLEM_SATIRI = re.compile(r"[ \t]+(\"[^\"]*\"|[^\s:#\"'\-][^:\"]*?)[ \t]*:(?:[ \t]+(.*))?")
# B5 tarihli bilgi işareti: `kontrol` ve aramanın "bakma tarihi geçti" işareti aynı kalıbı kullanır (Z11)
TARIHLI_TAM = re.compile(r"<!--\s*tarihli\s*·\s*doğrulandı\s+(\S+)\s*·\s*bak\s+(\S+)\s*-->")


def _sinirlar(metin):
    """(üst bilgi başı, üst bilgi sonu, gövde başı, satır sonu, hata) döndürür."""
    bas = 1 if metin.startswith("﻿") else 0
    m = _ACILIS.match(metin, bas)
    if not m:
        return None, None, bas, "\n", None
    k = _KAPANIS.search(metin, m.end())
    if not k:
        return None, None, bas, "\n", "üst bilgi kapanmıyor (kapanış `---` yok)"
    return m.end(), k.start(), k.end(), m.group(1), None


def oku(metin):
    """Metni (alanlar, gövde, hatalar) olarak ayırır.

    Üst bilgi yoksa alanlar boştur. Üst bilgi bozuksa çözülebilen alanlar yine döner,
    ama gövde olarak metnin tamamı verilir ki içerik aramadan düşmesin.
    """
    a, b, govde_bas, _, hata = _sinirlar(metin)
    if a is None:
        return {}, metin[govde_bas:], [hata] if hata else []
    alanlar, hatalar = coz(metin[a:b])
    if hatalar:
        return alanlar, metin.lstrip("﻿"), hatalar
    return alanlar, metin[govde_bas:], []


def coz(ust):
    """Çitler arasındaki metni çözer: (alanlar, hatalar)."""
    alanlar, hatalar, bekleyen = {}, [], None
    for no, satir in enumerate(ust.splitlines(), 2):
        s = satir.rstrip()
        if not s.strip() or s.lstrip().startswith("#"):
            continue
        oge = _OGE.fullmatch(s)
        if oge and bekleyen is not None:
            if alanlar[bekleyen] is None:
                alanlar[bekleyen] = []
            try:
                alanlar[bekleyen].append(_metne(_skaler(oge.group(1) or "")))
            except ValueError as e:
                hatalar.append(f"satır {no}: {e}")
            continue
        if s[0] in " \t":
            e = _ESLEM_SATIRI.fullmatch(s)
            if e and bekleyen is not None and not isinstance(alanlar[bekleyen], list):
                if alanlar[bekleyen] is None:
                    alanlar[bekleyen] = {}
                try:
                    alanlar[bekleyen][_anahtar_coz(e.group(1))] = _deger(e.group(2).strip()) if e.group(2) else ""
                except ValueError as err:
                    hatalar.append(f"satır {no}: {err}")
                continue
            bekleyen = None
            hatalar.append(f"satır {no}: iç içe yapı desteklenmiyor")
            continue
        bekleyen = None
        m = _ANAHTAR.fullmatch(s)
        if not m:
            hatalar.append(f"satır {no}: `anahtar: değer` biçiminde değil")
            continue
        anahtar, deger = m.group(1), (m.group(2) or "").strip()
        if not deger:
            alanlar[anahtar] = None
            bekleyen = anahtar
            continue
        try:
            alanlar[anahtar] = _deger(deger)
        except ValueError as e:
            hatalar.append(f"satır {no}: {e}")
    return alanlar, hatalar


def _deger(v):
    if v[0] == "{":
        if not v.endswith("}"):
            raise ValueError("eşlem kapanmıyor (`}` yok)")
        sonuc = {}
        for o in _virgulle_bol(v[1:-1]):
            if not o.strip():
                continue
            ad, ayrac, deger = o.partition(":")
            if not ayrac:
                raise ValueError(f"eşlemde `ad: değer` biçimi bekleniyor: {o.strip()[:30]}")
            sonuc[_anahtar_coz(ad)] = _metne(_skaler(deger))
        return sonuc
    if v[0] == "[":
        if not v.endswith("]"):
            raise ValueError("liste kapanmıyor (`]` yok)")
        return [_metne(_skaler(o)) for o in _virgulle_bol(v[1:-1]) if o.strip()]
    return _skaler(v)


def _skaler(v):
    v = v.strip()
    if not v:
        return ""
    if v[0] == '"':
        m = re.fullmatch(r'"((?:[^"\\]|\\.)*)"(?:\s+#.*)?', v)
        if not m:
            raise ValueError("çift tırnak kapanmıyor")
        return re.sub(r"\\(.)", lambda k: {"n": "\n", "t": "\t"}.get(k.group(1), k.group(1)), m.group(1))
    if v[0] == "'":
        m = re.fullmatch(r"'((?:[^']|'')*)'(?:\s+#.*)?", v)
        if not m:
            raise ValueError("tek tırnak kapanmıyor")
        return m.group(1).replace("''", "'")
    if v[0] in "|>{&*!%@`":
        raise ValueError(f"desteklenmeyen YAML değeri: {v[:20]}")
    v = re.sub(r"\s+#.*$", "", v)
    kucuk = v.lower()
    if kucuk in ("true", "false"):
        return kucuk == "true"
    if kucuk in ("null", "~"):
        return None
    return v


def _metne(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    return "" if v is None else v


def _anahtar_coz(k):
    k = k.strip()
    return k[1:-1] if len(k) >= 2 and k[0] == k[-1] == '"' else k


def _virgulle_bol(s):
    parcalar, simdiki, tirnak, kacis = [], [], None, False
    for c in s:
        if tirnak:
            simdiki.append(c)
            if kacis:
                kacis = False
            elif c == "\\" and tirnak == '"':
                kacis = True
            elif c == tirnak:
                tirnak = None
        elif c in "\"'" and not "".join(simdiki).strip():
            tirnak = c
            simdiki.append(c)
        elif c == ",":
            parcalar.append("".join(simdiki))
            simdiki = []
        else:
            simdiki.append(c)
    if tirnak:
        raise ValueError("liste içinde tırnak kapanmıyor")
    parcalar.append("".join(simdiki))
    return parcalar


# --- yazma ----------------------------------------------------------------

def _yaz_skaler(v, listede=False):
    v = " ".join(str(v).split())
    if (v and _DUZ_GUVENLI.fullmatch(v) and ": " not in v and not v.endswith(":")
            and v.lower() not in _OZEL and not _SAYI.fullmatch(v) and not (listede and ":" in v)):
        return v
    return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'


def _yaz_anahtar(k):
    k = " ".join(str(k).split())
    return k if re.fullmatch(r"[^\s:#\"'{}\[\]\-][^:#\"'{}\[\]]*", k) else '"' + k.replace('"', "") + '"'


def yaz_deger(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, dict):  # satır içi eşlem (eşlemin iç değeri)
        return "{" + ", ".join(f"{_yaz_anahtar(k)}: {yaz_deger(o)}" for k, o in v.items()) + "}"
    if isinstance(v, (list, tuple)):
        return "[" + ", ".join(_yaz_skaler(o, True) for o in v) + "]"
    return _yaz_skaler(v)


def yaz_satirlari(anahtar, deger):
    """Bir alanın üst bilgi satırları: eşlem (dict) anahtar satırı + girintili `ad: değer`, öbürleri tek satır."""
    if isinstance(deger, dict):
        return [f"{anahtar}:"] + [f"  {_yaz_anahtar(k)}: {yaz_deger(o)}" for k, o in deger.items()]
    return [f"{anahtar}: {yaz_deger(deger)}"]


def olustur(alanlar, govde=""):
    """Yeni not metni üretir; değeri None olan alan yazılmaz."""
    satirlar = [s for k, v in alanlar.items() if v is not None for s in yaz_satirlari(k, v)]
    govde = govde.strip("\n")
    return "---\n" + "\n".join(satirlar) + "\n---\n" + (f"\n{govde}\n" if govde else "")


def guncelle(metin, degisiklikler):
    """Üst bilgide verilen anahtarları değiştirir (None ise siler); gerisine dokunmaz."""
    a, b, _, nl, hata = _sinirlar(metin)
    if a is None:
        raise BeyinHata(hata or "notta üst bilgi yok")
    if coz(metin[a:b])[1]:
        raise BeyinHata("üst bilgi okunamıyor; önce elle düzeltilmeli")
    satirlar = metin[a:b].splitlines(keepends=True)
    for anahtar, deger in degisiklikler.items():
        yeni = [] if deger is None else [s + nl for s in yaz_satirlari(anahtar, deger)]
        bas = son = None
        for i, satir in enumerate(satirlar):
            m = _ANAHTAR.match(satir)
            if bas is None:
                if m and m.group(1) == anahtar:
                    bas = son = i
            elif satir.strip() and (satir[0] in " \t-"):
                son = i  # blok liste ya da devam satırı aynı anahtara aittir
            else:
                break
        if bas is None:
            satirlar.extend(yeni)
        else:
            satirlar[bas:son + 1] = yeni
    return metin[:a] + "".join(satirlar) + metin[b:]


# --- alan sözleşmesi ----------------------------------------------------------
TURLER = ("not", "gorev", "karar", "proje", "kaynak", "gundem", "uyumsuzluk", "ders")   # son üçü beyin G/A/D kaydı (S10 eki 2)
SONUCLAR = ("kabul", "ret", "ertelendi")        # Z1: ertelendi = verildi, şimdi değil (`tetik` ister)
KIPLER = ("is", "ogrenme")                       # A8: kartın `kip` alanı
PROJE_DURUMLARI = ("fikir", "aktif", "bitti", "arsiv")   # proje kartının yaşam durumu; fikir: henüz repo yok (H-K3)
_KISA_COMMIT = re.compile(r"[0-9a-f]{4,40}")
_TARIHLI = ("son_dokunma", "bitis", "kapanis")
KART_ESLEMLERI = ("kod_kokleri", "onekler", "dis_kayitlar")  # sabit sözleşme 2: tanım burada, soru `proje bagla`da
ONEK_ALANLARI = ("zincir", "tur", "klasor", "sahip")
MAX_KAVRAM = 8                                  # Z26: kayıt, madde ve bölüm başına en çok


def liste(deger):
    """Alan değeri liste ya da tek metin olabilir (`karar_klasoru`, `repolar`, `bekler`): her durumda liste."""
    if deger is None or deger == "":
        return []
    if isinstance(deger, (list, tuple)):
        return [str(o) for o in deger if str(o).strip()]
    return [str(deger)]


def alan_hatalari(alanlar):
    """Bilinen alanların değer denetimi: [(alan, mesaj)]. Eksik alana bakmaz (zorunluluk `kontrol`ün işi)."""
    h = []
    if alanlar.get("tur") and alanlar["tur"] not in TURLER:
        h.append(("tur", f"tur şunlardan biri olmalı: {', '.join(TURLER)}"))
    if alanlar.get("sonuc") and alanlar["sonuc"] not in SONUCLAR:
        h.append(("sonuc", f"sonuc şunlardan biri olmalı: {', '.join(SONUCLAR)}"))
    if alanlar.get("kip") and alanlar["kip"] not in KIPLER:
        h.append(("kip", f"kip şunlardan biri olmalı: {', '.join(KIPLER)}"))
    if alanlar.get("tur") == "proje" and alanlar.get("durum") and alanlar["durum"] not in PROJE_DURUMLARI:
        h.append(("durum", f"proje durumu şunlardan biri olmalı: {', '.join(PROJE_DURUMLARI)}"))
    if alanlar.get("senkron") and not _KISA_COMMIT.fullmatch(str(alanlar["senkron"])):
        h.append(("senkron", "senkron kısa commit kimliği olmalı (ör. a1b2c3d)"))
    if alanlar.get("sonuc") == "ertelendi" and not str(alanlar.get("tetik") or "").strip():
        h.append(("tetik", "sonuc: ertelendi tetik ister (`tetik: <koşul>`; Z1: ertelenende tetik aktiftir)"))
    for ad in KART_ESLEMLERI:
        h.extend(_eslem_hatalari(ad, alanlar.get(ad)))
    for ad in _TARIHLI:
        if alanlar.get(ad) and not tarih_mi(str(alanlar[ad])):
            h.append((ad, f"{ad} YYYY-AA-GG biçiminde olmalı: {alanlar[ad]}"))
    return h


def _eslem_hatalari(ad, deger):
    """Kart eşlem alanlarının biçimi (sabit sözleşme 2): [(alan, mesaj)]. Alan yoksa hata değil."""
    if deger is None:
        return []
    if not isinstance(deger, dict):
        return [(ad, f"{ad} eşlem olmalı (girintili `ad: değer` satırları)")]
    h = []
    for k, v in deger.items():
        if ad == "onekler":
            if not isinstance(v, dict):
                h.append((ad, f"onekler.{k}: satır içi eşlem olmalı (`{{zincir: …, tur: …}}`)"))
                continue
            h.extend((ad, f"onekler.{k}: bilinmeyen alan {a!r} ({', '.join(ONEK_ALANLARI)})")
                     for a in v if a not in ONEK_ALANLARI)
        elif not isinstance(v, str) or not v.strip():
            h.append((ad, f"{ad}.{k}: değer boş ya da metin değil"))
    return h
