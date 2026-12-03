"""Madde ayrıştırıcı (Z25, S9.1, Z26): kayıt gövdesinden maddeleri, kavramları ve atıfları çıkarır; indeks bilmez.

Bir kaydın maddesi üç biçimden gelir ve hepsi aynı sözlüğe iner:

    maddeli    `## m01 - başlık` + ```yaml``` bloğu (backend ve S9.1 beyin kararı; tek ayrıştırıcı)
    bölüm      maddesiz bilgi notunun `##` bölümü; başlığın altındaki ilk satır `kavramlar: a, b` olabilir
    satır      düz notun `- Karar:` / `- Ret:` … satırları (eski karar notları, hasada kadar)

Madde sözlüğü: `kimlik` (m01, s2, k3), `harf`, `tur` (kalip.HARF_TURLERI ya da bölüm/satır türü), `durum`
(kalip.DURUMLAR), `baslik`, `govde`, `kavramlar` (kendi, kayıt kavramı hariç), `ilgili` (madde yaml'ındaki kimlik
listesi, atıf taraması için), `tetik`, `hatalar`.

Backend'de eskimiş madde `## Gecmis` başlığından sonra durur (Z1); yaml `durum: eski` de aynı sonucu verir.
`dusurme:` taşıyan eskimiş madde "düştü", öbürü "yerini aldı".
"""
import re

from . import dil, kalip, ustbilgi

MADDE_BASLIGI = re.compile(r"^##[ \t]+([a-z]\d+)[ \t]+-[ \t]+(.+?)[ \t]*$")
_H2 = re.compile(r"^##[ \t]+(\S.*?)[ \t#]*$")
_GECMIS = re.compile(r"^##[ \t]+Ge[cç]mi[sş][ \t]*$", re.I)
_YAML_CITI = re.compile(r"^```yaml[ \t]*\n(.*?)^```[ \t]*$", re.M | re.S)
_ALAN = re.compile(r"^([\w-]+):[ \t]*(.*?)[ \t]*$")
_KOD_CITI = re.compile(r"^[ \t]*(```|~~~)")
_KAVRAM_SATIRI = re.compile(r"^kavramlar[ \t]*:[ \t]*(.*?)[ \t]*$", re.I)
_YAZILI_ID = re.compile(r"^[a-z]\d{2,}$")
# atıf: `BK-0593`, `BK-0593 m02`, `K-0012/m01`, `lead-finder:K-0004` (proje öneki yalnız kimlikten hemen önce)
ATIF = re.compile(r"(?<![\w-])(?:([a-z][a-z0-9-]*):)?([A-Z]{1,4})-(\d{1,5})(?:[ /]([a-z]\d{2,3})(?![\w-]))?(?![\w-])")
ATIF_SINIRI = 300         # bir kayıtta saklanan en çok atıf (üretilmiş uzun kayıtlar indeksi şişirmesin)


# --- kavramlar -------------------------------------------------------------------
def kavram_listesi(deger):
    """`kavramlar` değeri (liste ya da virgüllü metin) → temiz liste, sıra korunur, tekrar atılır."""
    if isinstance(deger, str):
        deger = deger.strip()
        if deger.startswith("[") and deger.endswith("]"):
            deger = deger[1:-1]
        deger = deger.split(",")
    if not isinstance(deger, (list, tuple)):
        return []
    temiz = (" ".join(str(k).strip().strip("\"'").lstrip("#").split()) for k in deger)
    return list(dict.fromkeys(k for k in temiz if k))


def kavram_anahtari(ad):
    """Kavram eşleştirme anahtarı: harf katlama + sözcük kökleri; `fiyat-yuvarlama` = `Fiyat yuvarlaması`."""
    return " ".join(dil.anahtar(s) for s in dil.sozcukler(str(ad).replace("-", " ").replace("_", " ")))


# --- atıflar, bakma tarihi ----------------------------------------------------------
def atiflar(*metinler):
    """Metinlerdeki kimlik atıfları: [(proje ya da "", önek, kimlik, madde ya da "")], sıra korunur, tekrarsız.
    Hangi önekin gerçek bir kayıt öneki olduğunu indeks karar verir (`UTF-8` de bu biçime uyar)."""
    bulunan = {}
    for metin in metinler:
        for m in ATIF.finditer(metin or ""):
            proje, onek, no, madde = m.groups()
            bulunan.setdefault((proje or "", onek, f"{onek}-{no}", madde or ""), None)
            if len(bulunan) >= ATIF_SINIRI:
                return list(bulunan)
    return list(bulunan)


def bakma_tarihi(metin):
    """Metindeki B5 işaretlerinin en erken geçerli bakma tarihi (YYYY-AA-GG) ya da None; işaretin kendisi
    bozuksa ya da doldurulmamışsa (`—`) atlanır. Geçip geçmediğini sorgu anı söyler (`bugun()`)."""
    from .ortak import tarih_mi
    en_erken = None
    for m in ustbilgi.TARIHLI_TAM.finditer(metin or ""):
        bak = m.group(2)
        if tarih_mi(bak) and (en_erken is None or bak < en_erken):
            en_erken = bak
    return en_erken


# --- yaml bloğu -------------------------------------------------------------------
def _yaml_alanlari(blok):
    """Madde yaml bloğu → (alanlar, hata ya da None). Önce `ustbilgi.coz`; çözemezse satır satır hoşgörülü okuma."""
    alanlar, hatalar = ustbilgi.coz(blok)
    if not hatalar:
        return alanlar, None
    alanlar = {}
    for satir in blok.splitlines():
        m = _ALAN.match(satir)
        if m:
            alanlar[m.group(1)] = m.group(2).strip().strip("\"'")
    return alanlar, hatalar[0]


def _madde_sozlugu(harf_kimlik, baslik, blok, gecmiste):
    """Bir madde bloğundan (başlıktan sonraki metin) madde sözlüğü."""
    c = _YAML_CITI.search(blok)
    alan, hata = ({}, None)
    if c:
        alan, hata = _yaml_alanlari(c.group(1))
        blok = blok[:c.start()] + blok[c.end():]
    harf = harf_kimlik[0]
    hatalar = []
    if hata:
        hatalar.append(f"{harf_kimlik}: yaml okunamadı ({hata})")
    if not c:
        hatalar.append(f"{harf_kimlik}: yaml bloğu yok")
    tur = kalip.tur_adi(alan.get("tur"), harf)
    if tur is None:
        hatalar.append(f"{harf_kimlik}: tur tanınmıyor ({alan.get('tur')!r}; m g r o d b k e u)")
        tur = kalip.HARF_TURLERI.get(harf, kalip.BOLUM)
    ham_durum = alan.get("durum")
    durum = kalip.durum_adi(ham_durum) if ham_durum is not None else kalip.GUNCEL
    if durum is None:
        hatalar.append(f"{harf_kimlik}: durum tanınmıyor ({ham_durum!r}; guncel, yerini-aldi, dustu, kapandi)")
        durum = kalip.GUNCEL
    if gecmiste and durum == kalip.GUNCEL:
        durum = kalip.YERINI_ALDI
    if durum == kalip.YERINI_ALDI and alan.get("dusurme"):
        durum = kalip.DUSTU
    ilgili = " ".join(" ".join(map(str, v)) if isinstance(v, list) else str(v)
                      for v in (alan.get("ilgili"), alan.get("destekler"), alan.get("dayanak")) if v)
    return {"kimlik": harf_kimlik, "harf": harf, "tur": tur, "durum": durum, "baslik": baslik,
            "govde": blok.strip(), "kavramlar": kavram_listesi(alan.get("kavramlar")), "ilgili": ilgili,
            "tetik": (str(alan["tetik"]).strip() or None) if alan.get("tetik") else None,
            "dayanak": kalip.dayanak_adi(alan.get("dayanak")),
            "alan": alan, "hatalar": hatalar, "satir": 0}


# --- biçimlere göre ayrıştırma ---------------------------------------------------------
def bolumler(govde):
    """Gövdeyi `##` başlıklarında böler: (giriş metni, [(başlık, metin, satır no, madde mi, Gecmis mi)]).
    Kod çitleri içindeki `##` başlık sayılmaz."""
    giris, parcalar, simdiki, kod = [], [], None, False
    for no, satir in enumerate(govde.split("\n"), 1):
        if _KOD_CITI.match(satir):
            kod = not kod
        h = None if kod else _H2.match(satir)
        if h and not satir.startswith("###"):
            simdiki = [h.group(1), [], no, bool(MADDE_BASLIGI.match(satir)), bool(_GECMIS.match(satir))]
            parcalar.append(simdiki)
        elif simdiki is None:
            giris.append(satir)
        else:
            simdiki[1].append(satir)
    return "\n".join(giris), [(b, "\n".join(m), no, madde, gecmis) for b, m, no, madde, gecmis in parcalar]


def ayristir(govde, kaynak_turu="beyin"):
    """Kayıt gövdesinden madde listesi ve kalan metin.

    Dönüş: dict `maddeler` (sıralı madde sözlükleri), `giris` (maddeler dışındaki metin: giriş ve maddesiz
    `##` bölümleri), `bicim` (`maddeli` / `bolum` / `satir` / `duz`), `hatalar`, `gecmis_var`."""
    giris, parcalar = bolumler(govde)
    maddeli = any(p[3] for p in parcalar)
    sonuc = {"maddeler": [], "giris": giris, "bicim": "duz", "hatalar": [], "gecmis_var": any(p[4] for p in parcalar)}
    if maddeli:
        sonuc["bicim"] = "maddeli"
        gecmiste, artik, gorulen = False, [giris], set()
        for baslik, metin, no, madde, gecmis in parcalar:
            if gecmis:
                gecmiste = True
                artik.append(metin)
                continue
            if not madde:
                artik.append(f"{baslik}\n{metin}")
                continue
            m = MADDE_BASLIGI.match(f"## {baslik}")
            md = _madde_sozlugu(m.group(1), m.group(2), metin, gecmiste)
            md["satir"] = no
            if md["kimlik"] in gorulen:
                md["hatalar"].append(f"{md['kimlik']}: madde kimliği tekrar ediyor")
            gorulen.add(md["kimlik"])
            sonuc["maddeler"].append(md)
            sonuc["hatalar"].extend(md["hatalar"])
        sonuc["giris"] = "\n".join(a for a in artik if a.strip())
        return sonuc
    bolum_maddeleri = []
    for sira, (baslik, metin, no, _, gecmis) in enumerate(parcalar, 1):
        if gecmis:
            continue
        satirlar = metin.strip("\n").split("\n")
        kavramlar = []
        for i, s in enumerate(satirlar):
            if s.strip():
                m = _KAVRAM_SATIRI.match(s.strip())
                if m:
                    kavramlar = kavram_listesi(m.group(1))
                    satirlar = satirlar[i + 1:]
                break
        bolum_maddeleri.append({
            "kimlik": f"s{sira}", "harf": "s", "tur": kalip.BOLUM, "durum": kalip.GUNCEL, "baslik": baslik,
            "govde": "\n".join(satirlar).strip(), "kavramlar": kavramlar, "ilgili": "", "tetik": None, "alan": {},
            "hatalar": [], "satir": no})
    if bolum_maddeleri:
        sonuc["bicim"] = "bolum"
        sonuc["maddeler"] = bolum_maddeleri
        sonuc["giris"] = giris
    return sonuc


def satir_maddeleri(kaliplar):
    """`kalip.not_kaliplari` çıktısı → madde sözlükleri (düz notun `- Karar:` … satırları madde gibi davranır).
    Bağlı satırı madde değildir (bağlantıdır)."""
    sonuc = []
    for sira, (tur, metin, ek, no) in enumerate(kaliplar, 1):
        if tur == kalip.BAGLI:
            continue
        madde_tur = {kalip.KARAR: kalip.HUKUM}.get(tur, tur)
        sonuc.append({"kimlik": f"l{sira}", "harf": "l", "tur": madde_tur, "durum": kalip.GUNCEL, "baslik": metin,
                      "govde": ek, "kavramlar": [], "ilgili": "", "tetik": ek if tur == kalip.ERTELENDI else None,
                      "alan": {}, "hatalar": [], "satir": no})
    return sonuc
