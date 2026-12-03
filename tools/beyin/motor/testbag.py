"""Test etiketi bağdaştırıcıları (tasarım kararı 3): dil başına saf metin okuyucu; hiçbir test KOŞMAZ (K-0187/r01).

Etiket biçimleri (hepsi bir kararın hükmüne işaret eder: `K-0007/m01`):
- Python: `@pytest.mark.karar("K-0007/m01")` (işlev, sınıf ya da `pytestmark = …`).
- C#: `[Trait("Karar", "K-0007/m01")]` (yöntem ya da sınıf).
- TypeScript: test ya da `describe` adında `[K-0007/m01]`.
- Her dilde ortak yorum etiketi: `# karar: K-0007/m01` (Python), `// karar: K-0007/m01` (öbürleri; Dart yalnız bu). Yorum, testin
  hemen üstünde (araya yalnız boş satır, yorum ve nitelik girer) ya da gövdesinde durur.

Bir etiket ancak var olan bir teste bağlıysa bağdır; test bulunmayan etiket KOPUK sayılır (kapıda B3 reddi).
Okuyucular dil ayrıştırıcısı değil, satır tabanlı yaklaşımdır: iç içe dize ve yorum numaraları bilinen sınırlamadır (README).

Bu modül yalnız hesaplar: dosyaya yazmaz, ağ kullanmaz, kod çalıştırmaz.
"""
import os
import re
import unicodedata
from dataclasses import dataclass, field

DILLER = ("python", "csharp", "typescript", "dart")
TAKMA_AD = {"py": "python", "python3": "python", "cs": "csharp", "c#": "csharp", "dotnet": "csharp", ".net": "csharp",
            "ts": "typescript", "js": "typescript", "javascript": "typescript", "tsx": "typescript", "dart": "dart",
            "flutter": "dart"}
UZANTI_DIL = {".py": "python", ".cs": "csharp", ".ts": "typescript", ".tsx": "typescript", ".js": "typescript",
              ".jsx": "typescript", ".mjs": "typescript", ".cjs": "typescript", ".dart": "dart"}
DISLANAN = {".git", "node_modules", "__pycache__", ".venv", "venv", "env", "bin", "obj", "build", "dist", ".dart_tool",
            ".next", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".idea", ".vs", "coverage", ".gradle", "Pods"}
DOSYA_SINIRI = 1024 * 1024
DOSYA_SAYISI = 3000

KIMLIK = r"[A-Z]{1,3}-\d{4}(?:/[a-z]\d{2,3})?"
_KIMLIK = re.compile(rf"(?<![\w/-])({KIMLIK})(?![\w/-])")      # sınırlı: `K-0007/m1` (bozuk) sessizce `K-0007` olmaz
TAM_KIMLIK = re.compile(rf"^{KIMLIK}$")
_YORUM = {"python": "#", "csharp": "//", "typescript": "//", "dart": "//"}
_YORUM_ETIKET = re.compile(r"^(?:#|//)\s*karar\s*:\s*(.*?)\s*$", re.I)
_ISARET = re.compile(r"karar|\[[A-Z]{1,3}-\d{4}", re.I)        # dosyada etiket olabilir mi (hızlı eleme)
_KOSE = re.compile(r"\[([^\[\]]*)\]")
_HIC = ""


@dataclass
class Etiket:
    ref: str
    satir: int
    kopuk: str = ""            # boş değilse neden (bağlı test yok, biçim hatalı)


@dataclass
class Test:
    ad: str
    satir: int
    siniflar: tuple = ()       # kapsayan sınıf ya da describe/group adları (dıştan içe)
    etiketler: list = field(default_factory=list)      # [Etiket]


@dataclass
class Dosya:
    yol: str
    dil: str
    testler: list = field(default_factory=list)
    kopuk: list = field(default_factory=list)          # [Etiket] (kopuk neden dolu)

    def etiketli(self):
        """[(Etiket, Test)] — testlere gerçekten bağlı etiketler."""
        return [(e, t) for t in self.testler for e in t.etiketler]


# --- ortak yardımcılar --------------------------------------------------------------------------
def dil_coz(ad):
    """Dil adı (takma adlar dahil) → kanonik ad ya da None."""
    s = str(ad or "").strip().lower()
    s = TAKMA_AD.get(s, s)
    return s if s in DILLER else None


def kokleri_coz(ham):
    """Ayar eşlemi (`test-kokleri:`) → ({klasör: (diller)}, hatalar). Değer `python` ya da virgülle `python, typescript`."""
    if ham in (None, "", {}):
        return {}, []
    if not isinstance(ham, dict):
        return {}, ["test-kokleri eşlem olmalı: {tests: python, web/tests: typescript}"]
    kokler, hatalar = {}, []
    for klasor, deger in ham.items():
        ham_kl = str(klasor).strip()
        kl = ham_kl.strip("/")
        if not kl or ham_kl.startswith("/") or ".." in kl.split("/") or kl.startswith("."):
            hatalar.append(f"test-kokleri: klasör repo içinde göreli bir yol olmalı: {klasor!r}")
            continue
        parcalar = deger if isinstance(deger, list) else str(deger or "").replace(";", ",").split(",")
        diller, kotu = [], []
        for p in parcalar:
            if not str(p).strip():
                continue
            d = dil_coz(p)
            (diller if d else kotu).append(d or str(p).strip())
        if kotu or not diller:
            hatalar.append(f"test-kokleri: {kl}: dil tanınmıyor ya da yok ({', '.join(kotu) or 'boş'}); "
                           f"diller: {', '.join(DILLER)}")
            continue
        kokler[kl] = tuple(dict.fromkeys(diller))
    return kokler, hatalar


def kimlikler(metin):
    return _KIMLIK.findall(metin or "")


def _yorum_etiketi(satir):
    """Yorum satırı etiketiyse (kimlikler, ham) döner; değilse None. `karar:` var ama kimlik yoksa kimlikler boştur."""
    m = _YORUM_ETIKET.match(satir.strip())
    if not m:
        return None
    return kimlikler(m.group(1)), m.group(1)


def _kapali_mi(metin):
    return metin.count("(") <= metin.count(")") and metin.count("[") <= metin.count("]")


def _ekle(liste, ref, satir):
    liste.append(Etiket(ref, satir))


def ad_katla(ad):
    """Test adı karşılaştırması: boşluk katlanır, etiket köşelileri ve parametre ekleri atılır."""
    s = unicodedata.normalize("NFC", str(ad or ""))
    s = re.sub(rf"\[\s*{KIMLIK}(?:\s*,\s*{KIMLIK})*\s*\]", " ", s)
    return " ".join(s.split())


def _kopuk_etiket(kopuk, ref, satir, neden):
    kopuk.append(Etiket(ref, satir, neden))


def _bekleyenleri_kopar(bekleyen, kopuk, neden):
    for e in bekleyen:
        _kopuk_etiket(kopuk, e.ref, e.satir, neden)
    bekleyen.clear()


def _etiket_ekle(hedef, kimlik_listesi, satir, kopuk, ham, neden_bos="`karar:` etiketinde kimlik yok"):
    if not kimlik_listesi:
        _kopuk_etiket(kopuk, ham or "", satir, neden_bos)
        return
    for k in kimlik_listesi:
        _ekle(hedef, k, satir)


# --- Python -------------------------------------------------------------------------------------
_PY_DEKOR = re.compile(r"^@\s*(?:pytest\.)?mark\.karar\b(.*)$", re.S)
_PY_TEST = re.compile(r"^(?:async\s+)?def\s+(test\w*)\s*\(")
_PY_DEF = re.compile(r"^(?:async\s+)?def\s+(\w+)\s*\(")
_PY_SINIF = re.compile(r"^class\s+(\w+)")
_PY_MODUL = re.compile(r"^pytestmark\s*=(.*)$", re.S)


def python_oku(yol, metin):
    d = Dosya(yol, "python")
    satirlar = metin.split("\n")
    bekleyen = []                # üstteki, henüz bir tanıma bağlanmamış etiketler
    siniflar = []                # (girinti, ad, [Etiket])
    acik = None                  # (Test, def girintisi)
    modul = []
    i = 0
    while i < len(satirlar):
        ham = satirlar[i].rstrip("\r")
        no = i + 1
        s = ham.strip()
        girinti = len(ham) - len(ham.lstrip())
        i += 1
        if not s:
            continue
        # girintisi çıkan kapsamlar kapanır
        if acik and girinti <= acik[1] and not s.startswith(("#", ")", "]")):
            acik = None
        while siniflar and girinti <= siniflar[-1][0] and not s.startswith(("#", ")", "]")):
            siniflar.pop()
        yorum = _yorum_etiketi(s) if s.startswith("#") else None
        if yorum is not None:
            hedef = acik[0].etiketler if acik and girinti > acik[1] else bekleyen
            _etiket_ekle(hedef, yorum[0], no, d.kopuk, yorum[1])
            continue
        if s.startswith("#"):
            continue
        if s.startswith("@"):
            dekor = s
            while not _kapali_mi(dekor) and i < len(satirlar):
                dekor += " " + satirlar[i].strip()
                i += 1
            m = _PY_DEKOR.match(dekor)
            if m:
                ids = kimlikler(m.group(1))
                if ids:
                    for k in ids:
                        _ekle(bekleyen, k, no)
                else:
                    _kopuk_etiket(d.kopuk, "", no, "`mark.karar(...)` içinde kimlik yok")
            continue
        m = _PY_MODUL.match(s) if girinti == 0 else None
        if m and re.search(r"mark\.karar\b", m.group(1)):
            govde = s
            while not _kapali_mi(govde) and i < len(satirlar):
                govde += " " + satirlar[i].strip()
                i += 1
            ids = kimlikler(govde)
            for k in ids:
                _ekle(modul, k, no)
            if not ids:
                _kopuk_etiket(d.kopuk, "", no, "`pytestmark` içinde kimlik yok")
            continue
        m = _PY_SINIF.match(s)
        if m:
            siniflar.append((girinti, m.group(1), list(bekleyen)))
            bekleyen.clear()
            acik = None
            continue
        m = _PY_TEST.match(s)
        if m:
            t = Test(m.group(1), no, tuple(c[1] for c in siniflar))
            t.etiketler.extend(bekleyen)
            for c in siniflar:
                t.etiketler.extend(c[2])
            bekleyen.clear()
            d.testler.append(t)
            acik = (t, girinti)
            continue
        if _PY_DEF.match(s):
            _bekleyenleri_kopar(bekleyen, d.kopuk, "etiket bir test işlevine (`test…`) bağlı değil")
            acik = None
            continue
        _bekleyenleri_kopar(bekleyen, d.kopuk, "etiketin altında test tanımı yok")
    _bekleyenleri_kopar(bekleyen, d.kopuk, "etiketin altında test tanımı yok")
    return _modulu_bagla(d, modul)


def _modulu_bagla(d, modul):
    if modul and d.testler:
        for t in d.testler:
            t.etiketler.extend(Etiket(e.ref, e.satir) for e in modul)
    else:
        for e in modul:
            _kopuk_etiket(d.kopuk, e.ref, e.satir, "dosyada test yok")
    return d




# --- C# -----------------------------------------------------------------------------------------
_CS_TEST_NITELIK = re.compile(r"\b(?:Fact|Theory|Test|TestCase|TestCaseSource|TestMethod|DataTestMethod|SkippableFact)\b")
_CS_TRAIT = re.compile(r"\bTrait\s*\(\s*\"Karar\"\s*,\s*\"([^\"]*)\"\s*\)")
_CS_TRAIT_ADI = re.compile(r"\bTrait\s*\(\s*\"Karar\"")
_CS_SINIF = re.compile(r"\b(?:class|record|struct|interface)\s+(\w+)")
_CS_METOT = re.compile(r"^(?:[\w<>\[\],.?]+\s+)+(\w+)\s*(?:<[^>()]*>)?\s*\(")
_CS_ANAHTAR = {"if", "for", "foreach", "while", "switch", "using", "lock", "catch", "return", "new", "fixed", "else", "do",
               "try", "throw", "await", "var", "yield"}
_CS_DIZE = re.compile(r'@"(?:[^"]|"")*"|\$?"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')


def _cs_kod(satir):
    """Dizeleri ve `//` yorumu atılmış satır (parantez ve küme sayımı için)."""
    s = _CS_DIZE.sub('""', satir)
    k = s.find("//")
    return s if k < 0 else s[:k]


def _bas_nitelikler(parca):
    """Satır başındaki `[…]` nitelik gruplarını ayırır: ([grup metni], kalan). Dizeler içindeki köşeliler sayılmaz."""
    gruplar, kalan = [], parca.strip()
    while kalan.startswith("["):
        derin, dize, i = 0, False, 0
        while i < len(kalan):
            c = kalan[i]
            if dize:
                if c == "\\":
                    i += 1
                elif c == '"':
                    dize = False
            elif c == '"':
                dize = True
            elif c == "[":
                derin += 1
            elif c == "]":
                derin -= 1
                if derin == 0:
                    break
            i += 1
        if derin != 0:
            return gruplar, kalan            # kapanmamış: çağıran sonraki satırı ekler
        gruplar.append(kalan[1:i])
        kalan = kalan[i + 1:].strip()
    return gruplar, kalan


def _cs_nitelik_acik(parca):
    kod = _CS_DIZE.sub('""', parca)
    return kod.count("[") > kod.count("]")


def csharp_oku(yol, metin):
    d = Dosya(yol, "csharp")
    satirlar = metin.split("\n")
    nit_test, nit_etiket, bekleyen = False, [], []      # üstteki niteliklerden: test mi, Trait etiketleri; yorum etiketleri
    nit_var = False
    derinlik, siniflar, bekle_sinif, acik = 0, [], None, None
    i = 0
    while i < len(satirlar):
        ham = satirlar[i].rstrip("\r")
        no = i + 1
        s = ham.strip()
        i += 1
        if not s:
            continue
        if s.startswith("//"):
            y = _yorum_etiketi(s)
            if y is not None:
                hedef = acik[0].etiketler if acik and acik[2] else bekleyen
                _etiket_ekle(hedef, y[0], no, d.kopuk, y[1])
            continue
        govdede = acik is not None and acik[2]
        kalan = s
        if not govdede and kalan.startswith("["):
            while _cs_nitelik_acik(kalan) and i < len(satirlar):
                kalan += " " + satirlar[i].strip()
                i += 1
            gruplar, kalan = _bas_nitelikler(kalan)
            for g in gruplar:
                nit_var = True
                if _CS_TEST_NITELIK.search(_CS_DIZE.sub('""', g)):
                    nit_test = True
                for m in _CS_TRAIT.finditer(g):
                    ids = kimlikler(m.group(1))
                    for k in ids:
                        _ekle(nit_etiket, k, no)
                    if not ids:
                        _kopuk_etiket(d.kopuk, m.group(1), no, "`Trait(\"Karar\", …)` değerinde geçerli kimlik yok")
                if _CS_TRAIT_ADI.search(g) and not _CS_TRAIT.search(g):
                    _kopuk_etiket(d.kopuk, "", no, "`Trait(\"Karar\", \"K-NNNN/mNN\")` biçimi okunamadı")
            if kalan.startswith("//"):                       # `[Fact] // karar: K-0007/m01` ya da düz yorum
                y = _yorum_etiketi(kalan)
                if y is not None:
                    _etiket_ekle(bekleyen, y[0], no, d.kopuk, y[1])
                continue
            if not kalan:
                continue
        kod = _cs_kod(kalan)
        acilis, kapanis = kod.count("{"), kod.count("}")
        onceki = derinlik
        if not govdede and (nit_var or bekleyen) and kod.strip() not in ("{", "}"):
            sinif = _CS_SINIF.search(kod)
            metot = _CS_METOT.match(kod)
            ilk = kod.split()[0] if kod.split() else ""
            if sinif and not re.search(r"\bnew\b", kod):
                bekle_sinif = (sinif.group(1), nit_etiket + bekleyen)
                nit_test, nit_var, nit_etiket, bekleyen = False, False, [], []
            elif metot and ilk not in _CS_ANAHTAR and metot.group(1) not in _CS_ANAHTAR:
                if nit_test:
                    t = Test(metot.group(1), no, tuple(c[1] for c in siniflar))
                    t.etiketler.extend(nit_etiket + bekleyen)
                    for c in siniflar:
                        t.etiketler.extend(c[2])
                    d.testler.append(t)
                    acik = (t, onceki, False)
                    if "=>" in kod and acilis == 0 or (acilis == 0 and kod.rstrip().endswith(";")):
                        acik = None
                else:
                    _bekleyenleri_kopar(nit_etiket, d.kopuk, "etiket `[Fact]`/`[Theory]` taşıyan bir teste bağlı değil")
                    _bekleyenleri_kopar(bekleyen, d.kopuk, "etiket `[Fact]`/`[Theory]` taşıyan bir teste bağlı değil")
                nit_test, nit_var, nit_etiket, bekleyen = False, False, [], []
            else:
                _bekleyenleri_kopar(nit_etiket, d.kopuk, "etiketin altında test yöntemi yok")
                _bekleyenleri_kopar(bekleyen, d.kopuk, "etiketin altında test yöntemi yok")
                nit_test, nit_var = False, False
        elif not govdede and not nit_var and not bekleyen:
            sinif = _CS_SINIF.search(kod)
            if sinif and not re.search(r"\bnew\b", kod):
                bekle_sinif = (sinif.group(1), [])
        derinlik += acilis - kapanis
        if bekle_sinif and acilis:
            siniflar.append((onceki, bekle_sinif[0], bekle_sinif[1]))
            bekle_sinif = None
        if acik is not None:
            if not acik[2] and acilis:
                acik = (acik[0], acik[1], True)
            if acik[2] and derinlik <= acik[1]:
                acik = None
        while siniflar and derinlik <= siniflar[-1][0] and kapanis:
            siniflar.pop()
    _bekleyenleri_kopar(nit_etiket, d.kopuk, "etiketin altında test yöntemi yok")
    _bekleyenleri_kopar(bekleyen, d.kopuk, "etiketin altında test yöntemi yok")
    return d


# --- TypeScript ve Dart (çağrı biçimli test çerçeveleri) ---------------------------------------
_JS_CAGRI = re.compile(
    r"""\b(?P<f>it|test|describe|suite|context)(?:\s*\.\s*(?:only|skip|concurrent|todo|fails|failing|sequential|"""
    r"""each\s*(?:\([^)]*\)|`[^`]*`)))*\s*\(\s*(?P<q>["'`])(?P<ad>(?:\\.|(?!(?P=q)).)*)(?P=q)""")
_DART_CAGRI = re.compile(
    r"""\b(?P<f>test|testWidgets|group|blocTest|testGoldens|patrolTest)\s*(?:<[^>()]*>)?\s*\(\s*(?P<q>["'])"""
    r"""(?P<ad>(?:\\.|(?!(?P=q)).)*)(?P=q)""")
_KAPSAM_ADLARI = {"describe", "suite", "context", "group"}
_JS_DIZE = re.compile(r"""'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|`(?:\\.|[^`\\])*`""")


def _js_kod(satir):
    s = _JS_DIZE.sub('""', satir)
    k = s.find("//")
    return s if k < 0 else s[:k]


def _isim_etiketleri(ad, kopuk, no):
    """Test adındaki `[K-0007/m01]` köşelileri → [Etiket]; kimlik gibi görünen ama bozuk köşeli kopuk sayılır."""
    sonuc = []
    for m in _KOSE.finditer(ad):
        icerik = m.group(1).strip()
        ids = kimlikler(icerik)
        if ids:
            sonuc.extend(Etiket(k, no) for k in ids)
        elif re.match(r"^[A-Z]{1,3}-\d+(?:/\S*)?$", icerik):
            _kopuk_etiket(kopuk, icerik, no, "köşeli etiketin kimliği geçersiz (K-NNNN/mNN)")
    return sonuc


def cagri_oku(yol, metin, dil):
    """TypeScript ve Dart: `it("ad", …)`/`test('ad', …)` çağrıları, `describe`/`group` kapsamları."""
    d = Dosya(yol, dil)
    desen = _DART_CAGRI if dil == "dart" else _JS_CAGRI
    satirlar = metin.split("\n")
    bekleyen, kapsamlar, derinlik = [], [], 0          # kapsam: [taban, tur, Test|None, etiketler, adlar, açıldı]
    i = 0
    while i < len(satirlar):
        ham = satirlar[i].rstrip("\r")
        no = i + 1
        s = ham.strip()
        i += 1
        if not s:
            continue
        if s.startswith("//"):
            y = _yorum_etiketi(s)
            if y is not None:
                ic = next((k for k in reversed(kapsamlar) if k[2] is not None and k[5]), None)
                hedef = ic[2].etiketler if ic else bekleyen
                _etiket_ekle(hedef, y[0], no, d.kopuk, y[1])
            continue
        kod = _js_kod(s)
        if kod.rstrip().endswith("(") and i < len(satirlar):          # `test(` + ad sonraki satırda
            s_ek = s + " " + satirlar[i].strip()
            m = desen.search(s_ek)
        else:
            s_ek = s
            m = desen.search(s)
        yeni = None
        if m and not s.lstrip().startswith(("//", "*")) and m.start() < len(_js_kod(s_ek)) + 1:
            f, ad = m.group("f"), m.group("ad")
            isim = [] if dil == "dart" else _isim_etiketleri(ad, d.kopuk, no)
            adlar = tuple(x for k in kapsamlar if k[1] == "kapsam" for x in k[4])
            miras = [e for k in kapsamlar if k[1] == "kapsam" for e in k[3]]
            if f in _KAPSAM_ADLARI:
                yeni = [derinlik, "kapsam", None, isim + bekleyen, (ad,), False]
            else:
                t = Test(ad, no, adlar)
                t.etiketler.extend(bekleyen + isim)
                t.etiketler.extend(Etiket(e.ref, e.satir) for e in miras)
                d.testler.append(t)
                yeni = [derinlik, "test", t, [], (ad,), False]
            bekleyen = []
        elif bekleyen and s not in ("{", "}", "});", "}).", ");"):
            _bekleyenleri_kopar(bekleyen, d.kopuk, "etiketin altında test çağrısı yok")
        acilis, kapanis = kod.count("{"), kod.count("}")
        onceki = derinlik
        derinlik += acilis - kapanis
        if yeni is not None:
            kapsamlar.append(yeni)
        for k in kapsamlar:
            if not k[5] and acilis:
                k[5] = True                                           # gövde bu satırda açıldı (aynı satırda kapanmış olabilir)
        if yeni is not None and not yeni[5] and kod.count("(") <= kod.count(")") and acilis == 0:
            kapsamlar.pop()                                           # gövdesiz (tek satırlık) çağrı
        while kapsamlar and kapsamlar[-1][5] and derinlik <= kapsamlar[-1][0]:
            kapsamlar.pop()
        del onceki
    _bekleyenleri_kopar(bekleyen, d.kopuk, "etiketin altında test çağrısı yok")
    return d


def oku(yol, dil, metin):
    """Bir test dosyasının etiketleri ve testleri. `dil` kanonik ad."""
    if dil == "python":
        return python_oku(yol, metin)
    if dil == "csharp":
        return csharp_oku(yol, metin)
    return cagri_oku(yol, metin, dil)


# --- havuz: kök klasörlerindeki test dosyaları ---------------------------------------------------
def dosya_dili(yol):
    return UZANTI_DIL.get(os.path.splitext(yol)[1].lower())


def dislanan_mi(yol):
    return any(p in DISLANAN for p in yol.split("/")[:-1])


class Havuz:
    """`dosyalar` {yol: bayt} ve `kokler` {klasör: (diller)}: etiketler ve testler yalnız bu dosyalardan okunur."""

    def __init__(self, dosyalar, kokler):
        self.kokler, self.ham, self._oku = dict(kokler), {}, {}
        for yol, b in dosyalar.items():
            if self.dil(yol) and not dislanan_mi(yol):
                self.ham[yol] = b

    @property
    def var(self):
        return bool(self.kokler)

    def kok_diller(self, yol):
        en = None
        for kl, diller in self.kokler.items():
            if (yol == kl or yol.startswith(kl + "/")) and (en is None or len(kl) > len(en[0])):
                en = (kl, diller)
        return en[1] if en else ()

    def dil(self, yol):
        dl = dosya_dili(yol)
        return dl if dl and dl in self.kok_diller(yol) else None

    @staticmethod
    def _metin(b):
        return (b or b"").decode("utf-8", "replace").lstrip("﻿")

    def dosya(self, yol):
        if yol not in self.ham:
            return None
        if yol not in self._oku:
            self._oku[yol] = oku(yol, self.dil(yol), self._metin(self.ham[yol]))
        return self._oku[yol]

    def etiketli_dosyalar(self):
        """İşaretli (etiket olabilir) dosyalar ayrıştırılıp döner; öbürleri okunmaz (hız)."""
        sonuc = []
        for yol in sorted(self.ham):
            if yol in self._oku or _ISARET.search(self._metin(self.ham[yol])):
                sonuc.append(self.dosya(yol))
        return sonuc

    def etiketler(self):
        """({ref: [(Dosya, Test, Etiket)]}, [(Dosya, Etiket)] kopuk): hükümlere bağlı testler ve kopuk etiketler."""
        bagli, kopuk = {}, []
        for d in self.etiketli_dosyalar():
            for e, t in d.etiketli():
                bagli.setdefault(e.ref, []).append((d, t, e))
            kopuk.extend((d, e) for e in d.kopuk)
        return bagli, kopuk

    def yol_coz(self, ifade):
        """Dosya ifadesi → havuzdaki gerçek yol: tam yol, bir kök klasörüne göre yol ya da tek eşleşen son parça; yoksa None."""
        ifade = ifade.strip().strip("`").replace("\\", "/")
        while ifade.startswith("./"):
            ifade = ifade[2:]
        if not ifade:
            return None
        if ifade in self.ham:
            return ifade
        for kl in self.kokler:
            if f"{kl}/{ifade}" in self.ham:
                return f"{kl}/{ifade}"
        adaylar = [y for y in self.ham if y.endswith("/" + ifade)]
        return adaylar[0] if len(adaylar) == 1 else None

    def test_bul(self, yol, ad_ifadesi):
        """Dosyada `ad_ifadesi` adlı test: Python `Sinif::test_ad`, `test_ad[param]`; TS/Dart `ad` ya da `describe > ad`."""
        d = self.dosya(yol)
        if d is None:
            return None
        parcalar = [p.strip() for p in re.split(r"::|\s>\s", ad_ifadesi.strip()) if p.strip()]
        if not parcalar:
            return None
        son = re.sub(r"\[[^\]]*\]$", "", parcalar[-1]) if d.dil == "python" else parcalar[-1]
        hedef = ad_katla(son)
        for t in d.testler:
            if ad_katla(t.ad) == hedef and all(p in map(ad_katla, t.siniflar) for p in map(ad_katla, parcalar[:-1])):
                return t
        return None
