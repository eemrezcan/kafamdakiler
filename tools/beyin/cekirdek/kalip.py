"""Satır kalıpları, madde türleri ve tek anlam eşleme tablosu (B11, B3, D4, Ç1, Z1, S9.1).

Beyin notlarında altı kalıp satırı vardır:

    - Karar: <hüküm>
    - Ret: <seçenek> · yeniden aç: <koşul>
    - Ertelendi: <fikir> · tetik: <koşul>
    - Açık soru: <soru>
    - Bağlı: [başlık](yol.md)
    - Ders: <ders>

Maddeli kayıtlar (backend ve S9.1 beyin kararı) `## m01 - başlık` + yaml ile yazılır; harf türü söyler
(`HARF_TURLERI`). Repo kararları kendi madde dilini korur (Ç1); `ESLEME` iki dili aynı türlere eşler, böylece arama
ve işaretler her iki kaynakta çalışır. Bu tablo anlamın tek yeridir: yeni tür ya da durum burada eklenir.

Madde türü (ne söylüyor) ve madde durumu (hâlâ geçerli mi) ayrı eksenlerdir (Z1).
"""
import re

KARAR, RET, ERTELENDI, ACIK_SORU, BAGLI, DERS = "karar", "ret", "ertelendi", "acik_soru", "bagli", "ders"
TURLER = (KARAR, RET, ERTELENDI, ACIK_SORU, BAGLI, DERS)

# Satır başı etiketi → tür (katlanmamış yazım; büyük/küçük harf ayrımı yok)
ETIKETLER = {"karar": KARAR, "ret": RET, "ertelendi": ERTELENDI, "açık soru": ACIK_SORU, "bağlı": BAGLI,
             "ders": DERS}
_SATIR = re.compile(
    r"^[ \t]*[-*][ \t]+(Karar|Ret|Ertelendi|Açık soru|Bağlı|Ders)[ \t]*:[ \t]*(.*?)[ \t]*$", re.I)
_YENIDEN_AC = re.compile(r"\s*[·|]\s*yeniden\s+aç\s*:\s*", re.I)
_TETIK = re.compile(r"\s*[·|]\s*tetik\s*:\s*", re.I)
_BAGLANTI = re.compile(r"\[([^\]]*)\]\(([^)\s]+)\)")
_KOD_CITI = re.compile(r"^[ \t]*(```|~~~)")

# Madde türleri (arama satırında görünen ad). Harf, S9.1 ve backend `## m01 - …` başlığının ilk harfidir.
HUKUM, GEREKCE, OLCUM, KAPSAM_DISI, BEDEL, DOGRULAMA, BELIRLEMEDIGI = (
    "hukum", "gerekce", "olcum", "kapsam_disi", "bedel", "dogrulama", "belirlemedigi")
BOLUM = "bolum"       # bilgi notunun `##` bölümü
HARF_TURLERI = {"m": HUKUM, "g": GEREKCE, "r": RET, "o": OLCUM, "d": KAPSAM_DISI, "b": BEDEL, "k": DOGRULAMA,
                "e": ERTELENDI, "u": BELIRLEMEDIGI}
TUR_ADLARI = {HUKUM: "hüküm", GEREKCE: "gerekçe", RET: "ret", OLCUM: "ölçüm", KAPSAM_DISI: "kapsam dışı",
              BEDEL: "bedel", DOGRULAMA: "doğrulama", ERTELENDI: "ertelendi", BELIRLEMEDIGI: "belirlemediği",
              BOLUM: "bölüm", KARAR: "hüküm", ACIK_SORU: "açık soru", DERS: "ders", BAGLI: "bağlı"}
# `tur:` yaml'ı harf ya da ad yazabilir (`tur: m`, `tur: hukum`)
_TUR_ADLARI_TERS = {**{ad: ad for ad in HARF_TURLERI.values()}, "hüküm": HUKUM, "gerekçe": GEREKCE, "ölçüm": OLCUM,
                    "kapsam-disi": KAPSAM_DISI, "kapsam dışı": KAPSAM_DISI, "dogrulama": DOGRULAMA,
                    "doğrulama": DOGRULAMA, "belirlemediği": BELIRLEMEDIGI, "karar": HUKUM, "ret": RET}

# Maddenin aranabilir "kalıp" karşılığı (`--kararlar`, `--retler` süzgeçleri): yalnız bu türler kalıp satırıdır.
# Anahtar: madde türü. Tabloda olmayan madde (gerekçe, ölçüm, bedel…) kalıp değildir; yalnız metinde ve madde
# satırlarında aranır.
MADDE_KALIBI = {HUKUM: KARAR, RET: RET, ERTELENDI: ERTELENDI, BELIRLEMEDIGI: ACIK_SORU}

# Eski tablo biçimi (kaynak türü, harf) → kalıp; testler ve dış çağıranlar için tek giriş: `madde_turu`
ESLEME = {(kaynak, harf): MADDE_KALIBI[tur] for kaynak in ("backend", "beyin") for harf, tur in HARF_TURLERI.items()
          if tur in MADDE_KALIBI}

# Madde ve kayıt durumu (Z1): güncel, yerini aldı, düştü, kapandı. Ham yazımlar (backend `eski`, beyin `yerine`)
# bu dört değere eşlenir; tanınmayan yazım güncel sayılır ve `kontrol` söyler.
GUNCEL, YERINI_ALDI, DUSTU, KAPANDI = "guncel", "yerini_aldi", "dustu", "kapandi"
DURUMLAR = (GUNCEL, YERINI_ALDI, DUSTU, KAPANDI)
DURUM_ESLEME = {
    "": GUNCEL, "guncel": GUNCEL, "güncel": GUNCEL,
    "eski": YERINI_ALDI, "yerini-aldi": YERINI_ALDI, "yerini_aldi": YERINI_ALDI, "yerine": YERINI_ALDI,
    "yerini aldı": YERINI_ALDI,
    "dustu": DUSTU, "düştü": DUSTU, "dusur": DUSTU,
    "kapandi": KAPANDI, "kapandı": KAPANDI,
}
GECERLI_DURUM = frozenset({GUNCEL})
DURUM_ADLARI = {GUNCEL: "güncel", YERINI_ALDI: "yerini aldı", DUSTU: "düştü", KAPANDI: "kapandı"}

# Gerekçenin dayanağı (S3): dört sınıf; backend yazımı (`akil`, `is-sahibi`, `eski-sistem`) zihin'de eşlenir (Ç1)
DAYANAKLAR = ("kullanici", "olcum", "kaynak", "cikarim")
DAYANAK_ESLEME = {"kullanici": "kullanici", "olcum": "olcum", "kaynak": "kaynak", "cikarim": "cikarim",
                  "is-sahibi": "kullanici", "akil": "cikarim", "eski-sistem": "kaynak"}   # eski sistem kaynağın çeşidi


def dayanak_adi(ham):
    """Dayanak yazımı → S3 sınıfı; tanınmazsa None (yazılmamışsa da None)."""
    return DAYANAK_ESLEME.get(str(ham or "").strip().lower())


# `sonuc:` üst bilgisi ret ise notun tamamı ret sayılır (B3, Z25: ret işareti kaydın kendisi retse)
RET_SONUCLARI = frozenset({"ret", "reddedildi"})


def durum_adi(ham):
    """Ham durum yazımı → ortak durum; tanınmazsa None."""
    return DURUM_ESLEME.get(" ".join(str(ham or "").strip().lower().split()))


def tur_adi(ham, harf=""):
    """`tur:` yaml değeri (harf ya da ad) → madde türü; yazılmamışsa başlık harfinden; tanınmazsa None."""
    ham = " ".join(str(ham or "").strip().lower().split())
    if ham in HARF_TURLERI:
        return HARF_TURLERI[ham]
    return _TUR_ADLARI_TERS.get(ham) or (HARF_TURLERI.get(harf) if not ham else None)


def madde_turu(kaynak_turu, madde, durum=""):
    """Repo maddesinin kalıp türü; kalıp değilse ya da geçerli değilse None."""
    tur = ESLEME.get((kaynak_turu, (madde or "").strip().lower()))
    if tur is None or durum_adi(durum) not in GECERLI_DURUM:
        return None
    return tur


def not_kaliplari(govde):
    """Beyin notunun gövdesinden [(tür, metin, ek, satır no)]: `ek` ret için yeniden açma koşulu, ertelendi için
    tetik, bağlı için yol.

    Kod çitleri içindeki satırlar kalıp sayılmaz (örnek göstermek kalıp yazmak değildir)."""
    bulunan, kod = [], False
    for no, satir in enumerate(govde.splitlines(), 1):
        if _KOD_CITI.match(satir):
            kod = not kod
            continue
        if kod:
            continue
        m = _SATIR.match(satir)
        if not m:
            continue
        tur = ETIKETLER[m.group(1).replace("I", "ı").replace("İ", "i").lower()]  # AÇIK → açık
        metin, ek = m.group(2).strip(), ""
        if tur == RET:
            parca = _YENIDEN_AC.split(metin, maxsplit=1)
            metin, ek = parca[0].strip(), (parca[1].strip() if len(parca) > 1 else "")
        elif tur == ERTELENDI:
            parca = _TETIK.split(metin, maxsplit=1)
            metin, ek = parca[0].strip(), (parca[1].strip() if len(parca) > 1 else "")
        elif tur == BAGLI:
            b = _BAGLANTI.search(metin)
            if b:
                metin, ek = b.group(1).strip() or b.group(2), b.group(2)
        if metin:
            bulunan.append((tur, metin, ek, no))
    return bulunan
