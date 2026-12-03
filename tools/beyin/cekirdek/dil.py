"""Türkçe arama dili: katlama, hafif kök bulma, dolgu sözcükler, etiket sözlüğü, sorgu planı.

Belgeler indekse olduğu gibi girer (FTS5 `unicode61` katlar); zekâ sorgu tarafındadır:
sorgu sözcüğü köke iner ve ön ek olarak aranır, böylece `projelerimizden` → `proj*`
hem `proje` hem `projeler` ile eşleşir. Çekimli fiil (`kurmadık`) gövdesine iner (`kur`) ve
indeksin söz dağarcığında aynı gövdeyi taşıyan fiil biçimlerine açılır (`kurulmadı`, `kuruyoruz`).
"""
import re
import unicodedata

from .ortak import nfc

_SOZCUK = re.compile(r"[^\W_]+")
_KESME_EKI = re.compile(r"(?<=\w)['’]\w+")  # Ankara'ya → Ankara

_TR_DOLGU = """
ve veya ya da de ki mi mı mu mü ile ama fakat ancak çünkü eğer ise iken bu şu o bunlar
şunlar onlar bunu şunu onu buna şuna ona bunun şunun onun burada şurada orada bir her hep
hiç çok az daha en gibi kadar için göre karşı rağmen diye üzere değil var yok ne neden
niçin niye nasıl hangi kim nerede nereye ben sen biz siz bana sana bize size beni seni
bizi sizi benim senin bizim sizin misin mısın musun müsün yani zaten sadece yalnız bile
artık belki evet hayır tamam lütfen şey şeyi şeyler olan olarak olur oldu olmak olsun
hakkında ilgili nedir şimdi sonra önce hem kez kere bazı birkaç tüm bütün diğer başka
aynı öyle böyle şöyle kanka kank bi yada falan güzel devam
"""
_EN_DOLGU = """
a an the and or but of to in on at for with by from is are was were be been being it its
this that these those i you he she we they me him us them my your our their not no do
does did have has had will would should could what which who whom how why when where as
if so than then there here about into over under again also just only very too up down
out off
"""


def indeks_metni(s):
    """İndekse giden metin: yalnız `ı/İ→i` (FTS5 katlamadığı için). Uzunluk değişmez."""
    if "ı" in s:
        s = s.replace("ı", "i")
    if "İ" in s:
        s = s.replace("İ", "i")
    if "\x01" in s or "\x02" in s:
        s = s.replace("\x01", " ").replace("\x02", " ")
    return s


def kucult(s):
    return s.replace("İ", "i").lower()


def katla(s):
    """Küçük harf, `ı/İ→i`, aksan ve şapkalar düz harfe."""
    s = kucult(s).replace("ı", "i")
    if s.isascii():
        return s
    return "".join(c for c in unicodedata.normalize("NFKD", s) if not unicodedata.combining(c))


def sozcukler(metin):
    return _SOZCUK.findall(katla(metin))


def _dolgu_kumesi():
    kume = set(_EN_DOLGU.split())
    for s in _TR_DOLGU.split():
        kume.add(s)
        if not s.startswith("şu"):  # `su` gerçek bir sözcük (ve etiket); katlanmışı dolgu sayılmaz
            kume.add(katla(s))
    return frozenset(kume)


DOLGU = _dolgu_kumesi()

# --- kök bulma ------------------------------------------------------------
_ISIM_EKLERI = sorted(
    "lar ler i u e a yi yu ye ya in un nin nun im um imiz umuz iniz unuz si su de da te ta "
    "den dan ten tan nde nda nden ndan le la yle yla ki daki deki taki teki".split(),
    key=len, reverse=True)
_EKLER = sorted(
    _ISIM_EKLERI + "mak mek iyor uyor yor acak ecek mis mus di du ti tu dir dur tir tur".split(),
    key=len, reverse=True)
# İki harfli kökler ön ekle aranmaz (çok gürültülü); yaygın çekimleri tek tek denenir.
_KISA_CEKIM = ("", "i", "u", "e", "a", "yi", "yu", "ye", "ya", "in", "un", "nin", "nun", "im",
               "um", "de", "da", "te", "ta", "den", "dan", "ten", "tan", "yle", "yla", "ler",
               "lar", "leri", "lari", "lere", "lara", "lerde", "larda")
_YUMUSAMA = {"p": "b", "b": "p", "t": "d", "d": "t", "k": "g", "g": "k"}
_SERT = {"b": "p", "d": "t", "g": "k"}


def kok(s):
    """Katlanmış sözcükten çekim eklerini soyar; kökte en az 4 harf bırakır."""
    if len(s) < 5 or not s.isalpha():
        return s
    for _ in range(6):
        for ek in _EKLER:
            if s.endswith(ek) and len(s) - len(ek) >= 4:
                s = s[:-len(ek)]
                break
        else:
            break
    return s


def _kisa_kok(k):
    """`evde → ev`, `notlar → not`: 2–3 harfli olası kök (yalnız tam sözcük olarak aranır)."""
    for ek in _ISIM_EKLERI:
        if k.endswith(ek) and 2 <= len(k) - len(ek) <= 3:
            return k[:-len(ek)]
    return None


def _yumusak(k):
    """Ünsüz yumuşaması eşi: kitap↔kitab, renk↔reng, kağıt↔kağıd."""
    return k[:-1] + _YUMUSAMA[k[-1]] if len(k) >= 3 and k[-1] in _YUMUSAMA else None


def anahtar(s):
    """Aynı sözcüğün çekimlerini buluşturan anahtar (kök + sert ünsüz)."""
    k = kok(s)
    return k[:-1] + _SERT[k[-1]] if len(k) >= 3 and k[-1] in _SERT else k


# --- fiil çekimi ------------------------------------------------------------
# Katlanmış metinde dar ünlüler (ı i u ü) `i u`, geniş ünlüler (a e) `a e` olur. Zincir:
# gövde + çatı* + olumsuzluk? + yeterlik? + (zaman + ek fiil? + kişi? | emir | eylemsi).
# Sözlük yok: gövde yalnız biçimden çıkar, yanlış aile birleşebilir (düş/düşün, gel/geliş).
# Desenler `desen.match(sözcük, gövde_uzunluğu)` ile kullanılır: ek, sözcüğün kendisinde gövdeden
# sonra başlar, böylece ünsüz uyumu geriye bakışla (`(?<=…)`) gövdenin son harfini görür.
_U, _A = "[iu]", "[ae]"
_D = r"(?:(?<=[cfhkpst])t|(?<![fhkpst])d)"                   # -dı/-tı: sert ünsüzden sonra t (c: ç ile karışır)
_CATI = rf"(?:{_U}l|{_U}n|{_D}{_U}r|{_U}s|(?<=\w{{3}}[aeiou])s|n|t)"  # edilgen, dönüşlü, ettirgen, işteş (anla-ş)
_OLMSZ = rf"(?:m{_A}|m(?={_U}yor))"                         # yap-ma-dı, yap-m-ıyor
_YETER = rf"(?:y?{_A}bil|y?{_A}m{_A}|y?{_A}m(?={_U}yor))"   # yap-abil-ir, yap-ama-dı, yap-am-ıyor
_KISI = rf"(?:s{_U}n{_U}z|n{_U}z|s{_U}n|l{_A}r|y?{_U}m|y?{_U}z|m|n|k)"
_DIR = rf"{_D}{_U}r(?:l{_A}r)?"                             # bildirme eki: yapılmış-tır
_EKFIIL = rf"(?:y?{_D}{_U}|y?m{_U}s|y?s{_A}|y?ken)"
_HAL = rf"(?:n?{_U}n|n?{_D}{_A}n|n?{_D}{_A}|y?l{_A}|[yn]?{_A}|[yn]?{_U})"
_ISIM_SON = rf"(?:l{_A}r)?(?:{_U}m{_U}z|{_U}n{_U}z|l{_A}r{_U}|{_U}m|{_U}n|s{_U}|{_U})?{_HAL}?"
_CEKIM_SONU = rf"(?:{_EKFIIL})?(?:{_KISI})?"
_BILDIRME_SONU = rf"(?:{_EKFIIL})?(?:{_KISI}|{_DIR})?"
# yap-ma-m, yap-ama-yız: olumsuz geniş zamanın birinci kişisi
_OLMSZ_KISI = rf"(?:y?{_A}m{_A}|m{_A})(?:m|y{_U}z)"
# yap-ma-m, yap-ma-mız, yap-ma-nız, yap-ma-sı: -ma/-me sonrası iyelik (ünlüyle biten gövdede ünsüzle başlar).
# İkinci tekil `-n` yok: `yapman` ile `antrenman`, `roman` karışır.
_MA_IYELIK = rf"m{_A}(?:m{_U}z|n{_U}z|l{_A}r{_U}|m|s{_U})"
# güçlü: isimde görülmeyen ekler (yap-ıyor, yap-acak, yap-tı, yap-mış, yap-malı, yap-maz,
# yap-mak, yap-tığı, yap-ınca, yap-arak, yap-madan, yap-tıkça, yap-mıştır, yap-maktadır, yap-mam)
_GUCLU = (rf"(?:(?:{_U}?yor|y?{_A}c{_A}[kg]|{_D}{_U}|m{_U}s|m{_A}l{_U}|y?{_A}m{_A}z|m{_A}z){_BILDIRME_SONU}"
          rf"|m{_A}k(?:t{_A}(?:n|{_BILDIRME_SONU})?)?|{_D}{_U}[kg]{_ISIM_SON}|y?{_A}c{_A}[kg]{_ISIM_SON}"
          rf"|y?{_U}nc{_A}|y?{_A}r{_A}k|m{_A}d{_A}n|{_D}{_U}kc{_A}|{_OLMSZ_KISI})")
# fiilimsi: yap-ma(sı), yap-ma-mız, yap-ıp, yap-alım, yap-ayım, yap-sın
_FIILIMSI = rf"(?:m{_A}{_ISIM_SON}|{_MA_IYELIK}{_HAL}?|y?{_U}p|y?{_A}l{_U}m|y?{_A}y{_U}m|s{_U}n(?:l{_A}r)?)"
# isimle karışan: geniş zaman (gelir, yazar), emir (sorun, kesin), şart (kasa), ortaç (gelen, zaman)
_KARISAN = rf"(?:(?:{_A}r|{_U}r|s{_A}){_CEKIM_SONU}|y?{_U}n(?:{_U}z)?|y?{_A}n{_ISIM_SON})"
# üç harfli gövdede geniş zaman yalnız kişi, ek fiil ya da -ken ile gelirse sayılır: yap-ar-ız, gel-ir-ken,
# yaz-ar-dı, yap-ar-sak. Yalın `yapar`, `gelir`, `yazar` ve `-ın` (yazarın) isimle karışır, dışarıda.
_GENIS_KISA = (rf"(?:{_A}r|{_U}r)(?:{_EKFIIL}(?:{_KISI})?|s{_U}n{_U}z|{_U}n{_U}z|s{_U}n|y?{_U}m|y?{_U}z)")
# aorist+kişi gibi görünen yaygın isimler (tasarım, yatırım) ve çok anlamlı `gelirim`: fiil sayılmaz
_ISIM_ISTISNA = frozenset({"tasarim", "yatirim", "gelirim"})
_ON = rf"{_CATI}{{0,3}}(?:{_OLMSZ})?(?:{_YETER})?"
_SON = rf"(?:{_GUCLU}|{_FIILIMSI}|{_KARISAN})"
_CEKIM = re.compile(rf"{_ON}{_SON}$")                         # çekimli biçim: son ek şart
_UZUN_EK = re.compile(rf"{_CATI}{{0,3}}(?:(?:{_OLMSZ})?(?:{_YETER})?{_SON})?$")  # yalın gövde de olur
# Üç harfli gövdede çatısız ve yalın `_KARISAN` biçimleri sayılmaz: `gel-ir`, `sor-un`, `gel-en`.
# Çatılı biçimde dönüşlü `-ın/-n` doğrudan emir ya da şartla sürerse sayılmaz (`sor-un-un`).
_KISA_EK = re.compile(rf"(?:{_ON}(?:{_GUCLU}|{_FIILIMSI}|{_GENIS_KISA})"
                      rf"|(?!(?:{_U}n|n)(?:{_U}n(?:{_U}z)?|s{_A})){_CATI}{{1,3}}(?:{_OLMSZ})?(?:{_YETER})?{_KARISAN}"
                      rf"|(?:{_OLMSZ}(?:{_YETER})?|{_YETER}){_KARISAN})$")
_YALIN = re.compile(rf"{_CATI}{{0,3}}$")                       # eksiz ya da yalnız çatılı
_SON_EKLI = re.compile(rf"{_ON}(?:{_GUCLU}|{_FIILIMSI})$")     # gerçek bir son eki olan
_GUCLU_ZINCIR = re.compile(rf"{_ON}{_GUCLU}$")
_UNLU_GENIS = re.compile(rf"{_A}r")
_DARALMA = re.compile(rf"{_U}yor")
FIIL_ACILIMI = 24  # bir sorgu sözcüğünün açılacağı en çok fiil biçimi
FIIL_TOPLAM = 96   # bir sorgunun toplam fiil açılımı: fiil dolu uzun mesajda arama süresini sınırlar


def _fiil_eki(sozcuk, uzunluk):
    """`sozcuk`, ilk `uzunluk` harfi gövde sayılınca geri kalanı geçerli bir fiil eki zinciri mi?
    (boş ek: yalın gövde; yalnız dört ve üstü harfli gövdede geçerli)."""
    if uzunluk <= 3:
        return bool(_KISA_EK.match(sozcuk, uzunluk))
    return bool(_UZUN_EK.match(sozcuk, uzunluk))


def fiil_govdesi(s):
    """Katlanmış çekimli fiilin en kısa geçerli gövdesi (en az 3 harf); fiil değilse None.

    `kurmadik → kur`, `kullanacaktik → kulla`, `bekliyoruz → bekl`. İki harfli gövdeler
    (`et`, `ol`, `al`, `de`) çözülmez."""
    if len(s) < 5 or not s.isascii() or not s.isalpha() or s in _ISIM_ISTISNA:
        return None
    for n in range(3, len(s)):
        if (_KISA_EK if n == 3 else _CEKIM).match(s, n):
            return s[:n]
    return None


def _govde_adaylari(govde, ek):
    """Aynı fiilin öbür gövde yazımları: `gid ↔ git`, `bekl-iyor`/`bekl-er` → `bekle`.
    [(gövde, ünlü eklenmiş mi)]: eklenmiş gövdeler yalnız gerçek son ekiyle eşleşir."""
    adaylar = [(govde, False)]
    if govde[-1] in "td":
        adaylar.append((govde[:-1] + ("d" if govde[-1] == "t" else "t"), False))
    if govde[-1] not in "aeiou" and (_DARALMA.match(ek) or _UNLU_GENIS.match(ek)):
        adaylar += [(g + u, True) for g, _ in list(adaylar) for u in "ae"]
    return adaylar


def _ayni_fiil(terim, adaylar, guclu):
    """`terim`, adaylardan birinin geçerli bir çekimi mi? `guclu`: sorgu sözcüğünün eki güçlü mü.
    Dört ve üstü harfli gövdede eksiz ya da yalnız çatılı terim, ancak sorgu eki güçlüyse sayılır
    (`haziran → hazır`, `tamamen → tamam` olmasın; `sıkılaştıracaktık → sıkılaştır` olsun)."""
    if terim in _ISIM_ISTISNA:
        return False
    for a, eklenmis in adaylar:
        if terim.startswith(a):
            n = len(a)
            if eklenmis:
                if _SON_EKLI.match(terim, n):
                    return True
            elif _fiil_eki(terim, n) and (guclu or n <= 3 or not _YALIN.match(terim, n)):
                return True
        if a[-1] in "ae" and terim.startswith(a[:-1]):  # ünlüsü daralmış biçim: bekle- → bekliyor
            n = len(a) - 1
            if _DARALMA.match(terim, n) and _fiil_eki(terim, n):
                return True
    return False


def fiil_acilimi(s, soz, en_cok=FIIL_ACILIMI):
    """Katlanmış sözcük çekimli fiilse, indeksin söz dağarcığında aynı gövdeyi taşıyan öbür
    fiil biçimleri. `soz(onek)`: `onek` ile başlayan (terim, not sayısı). Sınır aşılırsa en az
    notta geçen biçimler kalır: her yerde geçen biçim az şey söyler."""
    govde = fiil_govdesi(s)
    if not govde:
        return []
    adaylar = _govde_adaylari(govde, s[len(govde):])
    guclu = bool(_GUCLU_ZINCIR.match(s, len(govde)))
    onekler = {a[:-1] if a[-1] in "ae" else a for a, _ in adaylar}
    bulunan = {}
    for onek in onekler:
        if any(onek != o and onek.startswith(o) for o in onekler):
            continue  # daha kısa ön ekin taraması bunu da kapsar
        for terim, adet in soz(onek):
            if terim != s and terim not in bulunan and _ayni_fiil(terim, adaylar, guclu):
                bulunan[terim] = adet
    return [t for t, _ in sorted(bulunan.items(), key=lambda x: (x[1], x[0]))[:en_cok]]


def _kaliplar(s, genis=True, acilim=()):
    """Katlanmış tek sözcük için kalıplar: ('on', ön ek), ('tam', sözcük) ya da ('fiil', sözcük).

    `acilim`: çekimli fiilin indekste geçen öbür biçimleri (`fiil_acilimi`); `fiil` kalıbı tam
    sözcük gibi aranır ama sorgunun kendi sözcüğü sayılmaz (bkz. `Plan.eslesen_kokler`)."""
    if len(s) <= 2:
        return [("tam", s + ek) for ek in _KISA_CEKIM]
    k = kok(s)
    kaliplar = [("on", k)]
    if _yumusak(k):
        kaliplar.append(("on", _yumusak(k)))
    kisa = _kisa_kok(k) if genis else None
    if kisa:
        kaliplar.append(("tam", kisa))
        if _yumusak(kisa):
            kaliplar.append(("tam", _yumusak(kisa)))
    if genis:
        kaliplar += [("fiil", t) for t in acilim]
    return kaliplar


def _fts(kaliplar):
    parcalar = []
    for tur, deger in kaliplar:
        metin = " ".join(deger) if tur == "obek" else deger
        parcalar.append('"' + metin.replace('"', "") + ('"*' if tur in ("on", "obek") else '"'))
    return " OR ".join(parcalar)


# --- soru tespiti -----------------------------------------------------------
_SORU_SOZCUGU = frozenset(("ne neler nedir neydi neyi neye neyin nelerdi neden niye nasil nasildi hangi hangisi hangisini hangisine "
                           "hangileri kim kimin kimi kime kimler nerede nereden nereye kac").split())
_SORU_EKI = re.compile(r"m[iu](?:y[iu][mz]|s[iu]n(?:[iu]z)?|d[iu]r|y(?:d[iu]|m[iu]s)(?:k|m|n|niz|ler)?)?$")


def soru_mu(mesaj):
    """Ham mesaj bir soru mu: `?` var, soru sözcüğü ya da `mi/mı/mu/mü` (ve çekimleri) ayrı sözcük olarak
    geçiyor. Dolgu sözcükler atılmadan önceki mesajda bakılır (`ne`, `mi` sorgu kökü sayılmaz)."""
    if "?" in mesaj:
        return True
    return any(s in _SORU_SOZCUGU or _SORU_EKI.match(s) for s in sozcukler(_KESME_EKI.sub(" ", nfc(mesaj))))


# --- etiket sözlüğü ---------------------------------------------------------
class Sozluk:
    """`etiketler.md`: `## alan` başlıkları altında `- ana: eş1, eş2` satırları."""

    def __init__(self, metin=""):
        self.gruplar = []      # her grup: etiket listesi (küçük harf, NFC)
        self.etiketler = set()
        self._dizin = {}       # anahtar demeti → grup sıraları
        kod = False
        for satir in nfc(metin).splitlines():
            if satir.lstrip().startswith("```"):
                kod = not kod
                continue
            m = None if kod else re.match(r"\s*[-*]\s+(.+)", satir)
            if not m:
                continue
            grup = [g.strip().lstrip("#") for g in kucult(m.group(1)).replace(":", ",", 1).split(",")]
            grup = [g for g in grup if g]
            if not grup:
                continue
            for giris in grup:
                self.etiketler.add(giris)
                a = tuple(anahtar(t) for t in sozcukler(giris))
                if a:
                    self._dizin.setdefault(a, []).append(len(self.gruplar))
            self.gruplar.append(grup)

    @classmethod
    def yukle(cls, vault):
        try:
            with open(vault.mutlak("etiketler.md"), encoding="utf-8", errors="replace") as f:
                return cls(f.read())
        except OSError:
            return cls()

    def genislet(self, sira):
        """Sorgu sözcük dizisinin (katlanmış) değdiği grupların tüm girişleri."""
        bulunan, girisler = [], []
        for i in range(len(sira)):
            adaylar = [tuple(anahtar(t) for t in sira[i:i + n]) for n in (3, 2, 1) if i + n <= len(sira)]
            kisa = _kisa_kok(kok(sira[i]))
            if kisa:
                adaylar.append((kisa,))
            for a in adaylar:
                for g in self._dizin.get(a, ()):
                    if g not in bulunan:
                        bulunan.append(g)
                        girisler.extend(self.gruplar[g])
        return girisler


# --- sorgu planı ------------------------------------------------------------
class Plan:
    """`kokler`: sorgunun kendi kökleri → kalıplar. `genisletme`: sözlükten gelen kalıplar."""

    def __init__(self, kokler, genisletme):
        self.kokler, self.genisletme = kokler, genisletme

    def dogrudan_fts(self):
        return _fts([k for kaliplar in self.kokler.values() for k in kaliplar])

    def taban_fts(self):
        """Yalnız sorgunun kendi sözcüklerinin kalıpları (fiil açılımı hariç)."""
        return _fts([k for kaliplar in self.kokler.values() for k in kaliplar if k[0] != "fiil"])

    def acilim_fts(self):
        """Yalnız fiil açılımının kalıpları; açılım yoksa boş."""
        return _fts([k for kaliplar in self.kokler.values() for k in kaliplar if k[0] == "fiil"])

    def genisletme_fts(self):
        return _fts(self.genisletme)

    def eslesen_kokler(self, metin, dogrudan=False):
        """Vurgulanmış metindeki sözcüklerin karşıladığı sorgu kökleri. `dogrudan`: yalnız sorgunun
        kendi sözcüğünün kalıpları (ön ek, kısa kök); fiil açılımıyla gelen biçimler sayılmaz."""
        bulunan = set()
        for s in sozcukler(metin):
            for ad, kaliplar in self.kokler.items():
                if ad not in bulunan and any(
                        s.startswith(d) if tur == "on" else s == d
                        for tur, d in kaliplar if not (dogrudan and tur == "fiil")):
                    bulunan.add(ad)
        return bulunan


def sorgu_plani(sorgu, sozluk=None, en_cok_kok=24, soz=None):
    hamlar = _SOZCUK.findall(kucult(_KESME_EKI.sub(" ", nfc(sorgu))))
    sira = [katla(h) for h in hamlar if h not in DOLGU]
    sira = [s for s in sira if len(s) >= 2] or [s for s in map(katla, hamlar) if len(s) >= 2]
    sira = sira[:2 * en_cok_kok]
    kokler, kalan = {}, FIIL_TOPLAM
    for s in sira:
        if len(kokler) >= en_cok_kok:
            break
        if anahtar(s) not in kokler:
            acilim = fiil_acilimi(s, soz, min(FIIL_ACILIMI, kalan)) if soz and kalan > 0 and len(s) > 2 else []
            kokler[anahtar(s)] = _kaliplar(s, acilim=acilim)
            kalan -= len(acilim)  # bütçeden yalnız fiil açılımı düşer, kısa sözcüklerin kalıpları değil
    genisletme = []
    if sozluk and kokler:
        gorulen = {k for kaliplar in kokler.values() for k in kaliplar}
        for giris in sozluk.genislet(sira):
            parcalar = sozcukler(giris)
            if len(parcalar) == 1:
                yeni = _kaliplar(parcalar[0], genis=False)
            else:  # tireli etiket: bitişik sözcük öbeği, son sözcük ön ek
                yeni = [("obek", (*parcalar[:-1], kok(parcalar[-1])))] if parcalar else []
            for k in yeni:
                if k not in gorulen:
                    gorulen.add(k)
                    genisletme.append(k)
    return Plan(kokler, genisletme)
