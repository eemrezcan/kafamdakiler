"""Belge kaynakları (çalışma ağacı ya da bir git commit'i) ve korpus kurulumu.

İki kaynak aynı arayüzü taşır: `dosyalar(belge)` (belge klasöründeki md/yaml/yml dosyaları, repo köküne göre),
`oku(yol)` (bayt ya da None), `var(yol)`. Korpus kurulumu yalnız bu arayüzü bilir; taban karşılaştırması (D1, K1, N3…)
aynı kodla taban commit'i üzerinde de koşar.
"""
import os

from . import gitio, raflar as raflar_modulu, testbag
from .cekirdek_yolu import ustbilgi
from .kayit import Kayit, Korpus, ad_coz

UZANTILAR = (".md", ".yaml", ".yml")
VARSAYILAN_BELGE = "docs"
AYAR_DOSYASI = ".beyin.yaml"
OKUMA_SINIRI = 4 * 1024 * 1024


def belge_metinden(metin):
    if metin is None:
        return VARSAYILAN_BELGE
    b = ustbilgi.coz(metin)[0].get("belge")
    return b.strip().strip("/") if isinstance(b, str) and b.strip() else VARSAYILAN_BELGE


def belge_koku(repo):
    """Belge klasörü: çalışma ağacındaki `.beyin.yaml` içindeki `belge:` anahtarı, yoksa `docs`."""
    try:
        with open(os.path.join(repo, AYAR_DOSYASI), encoding="utf-8") as f:
            return belge_metinden(f.read())
    except OSError:
        return VARSAYILAN_BELGE


def taban_belge_koku(repo, rev):
    """Taban commit'inin KENDİ `.beyin.yaml`ındaki belge klasörü (yoksa `docs`): çalışma ağacındaki ayar tabanı belirlemez,
    yoksa `belge:` değiştirerek taban karşılaştırması (D1, Y4, A5, K1, N3) atlatılırdı."""
    ham = gitio.icerikler(repo, rev, [AYAR_DOSYASI]).get(AYAR_DOSYASI)
    return belge_metinden(None if ham is None else ham.decode("utf-8", "replace"))


def test_yolu_uygun(yol):
    """Test kökü altında okunacak dosya mı: bilinen dil uzantısı, dışlanan klasör (node_modules, bin…) ve gizli klasör yok."""
    return testbag.dosya_dili(yol) is not None and not testbag.dislanan_mi(yol) \
        and not any(p.startswith(".") for p in yol.split("/"))


class DiskKaynak:
    ad = "çalışma ağacı"

    def __init__(self, kok):
        self.kok = kok

    def dosyalar(self, belge):
        sonuc, yigin = [], [belge]
        while yigin:
            goreli = yigin.pop()
            try:
                girdiler = list(os.scandir(os.path.join(self.kok, goreli)))
            except OSError:
                continue
            for g in girdiler:
                if g.name.startswith("."):
                    continue
                try:
                    if g.is_dir(follow_symlinks=False):
                        yigin.append(f"{goreli}/{g.name}")
                    elif g.is_file(follow_symlinks=False) and g.name.endswith(UZANTILAR):
                        sonuc.append(f"{goreli}/{g.name}")
                except OSError:
                    continue
        return sorted(sonuc)

    def oku(self, yol):
        try:
            with open(os.path.join(self.kok, yol), "rb") as f:
                return f.read(OKUMA_SINIRI)
        except OSError:
            return None

    def var(self, yol):
        return os.path.exists(os.path.join(self.kok, yol))

    def ayar_metni(self):
        ham = self.oku(AYAR_DOSYASI)
        return None if ham is None else ham.decode("utf-8", "replace")

    def test_dosyalari(self, kokler):
        """Test köklerindeki kaynak dosyalar {yol: bayt}: dışlanan klasörlere inilmez, büyük dosya ve fazlası atlanır."""
        sonuc = {}
        for kl in sorted(kokler):
            yigin = [kl]
            while yigin and len(sonuc) < testbag.DOSYA_SAYISI:
                goreli = yigin.pop()
                try:
                    girdiler = list(os.scandir(os.path.join(self.kok, goreli)))
                except OSError:
                    continue
                for g in sorted(girdiler, key=lambda x: x.name):
                    yol = f"{goreli}/{g.name}"
                    try:
                        if g.is_dir(follow_symlinks=False):
                            if g.name not in testbag.DISLANAN and not g.name.startswith("."):
                                yigin.append(yol)
                        elif g.is_file(follow_symlinks=False) and test_yolu_uygun(yol) \
                                and g.stat().st_size <= testbag.DOSYA_SINIRI:
                            ham = self.oku(yol)
                            if ham is not None:
                                sonuc[yol] = ham
                    except OSError:
                        continue
        return sonuc


class GitKaynak:
    """Bir commit'in ağacı; içerikler ilk istekte tek süreçle okunur."""

    def __init__(self, kok, rev):
        self.kok, self.rev = kok, rev
        self.ad = f"taban {rev}"
        self._yollar, self._icerik = None, None

    def _liste(self, belge):
        if self._yollar is None:
            self._yollar = gitio.dosyalar(self.kok, self.rev, belge) or []
        return self._yollar

    def dosyalar(self, belge):
        return sorted(y for y in self._liste(belge) if y.endswith(UZANTILAR)
                      and not any(p.startswith(".") for p in y.split("/")))

    def oku(self, yol):
        if self._icerik is None:
            self._icerik = gitio.icerikler(self.kok, self.rev, self._yollar or [])
        return self._icerik.get(yol)

    def var(self, yol):
        return any(y == yol or y.startswith(yol.rstrip("/") + "/") for y in (self._yollar or []))

    def ayar_metni(self):
        ham = gitio.icerikler(self.kok, self.rev, [AYAR_DOSYASI]).get(AYAR_DOSYASI)
        return None if ham is None else ham.decode("utf-8", "replace")

    def test_dosyalari(self, kokler):
        yollar = []
        for kl in sorted(kokler):
            yollar += [y for y in (gitio.dosyalar(self.kok, self.rev, kl) or []) if test_yolu_uygun(y)]
        yollar = yollar[:testbag.DOSYA_SAYISI]
        return {y: b for y, b in gitio.icerikler(self.kok, self.rev, yollar).items() if len(b) <= testbag.DOSYA_SINIRI}


class IndeksKaynak(GitKaynak):
    """Git indeksi (`git commit`e girecek staged içerik): çalışma ağacını değil, commit'e GİRECEĞİ hali yargılar.
    `git commit -a` ve `git commit <yol>` geçici indeks kurar; hook bu indeksi (GIT_INDEX_FILE) olduğu gibi okur."""

    def __init__(self, kok):
        super().__init__(kok, ":")
        self.ad = "indeks (staged)"
        self._girdi = None
        self._belge = None

    def _liste(self, belge):
        if self._girdi is None or self._belge != belge:
            self._girdi = gitio.indeks_girdileri(self.kok, belge) or {}
            self._belge = belge
            self._yollar = sorted(self._girdi)
        return self._yollar

    def dosyalar(self, belge):
        self._liste(belge)
        return super().dosyalar(belge)

    def oku(self, yol):
        if self._girdi is None:
            return None
        if self._icerik is None:
            ham = gitio.nesneler(self.kok, self._girdi.values())
            self._icerik = {y: ham.get(s) for y, s in self._girdi.items() if s in ham}
        return self._icerik.get(yol)

    def ayar_metni(self):
        """İndeksteki `.beyin.yaml` (indeks tam ağaçtır: staged değilse HEAD'dekiyle aynıdır); yoksa None."""
        ham = gitio.indeks_dosya(self.kok, AYAR_DOSYASI)
        return None if ham is None else ham.decode("utf-8", "replace")

    def test_dosyalari(self, kokler):
        girdi = {}
        for kl in sorted(kokler):
            girdi.update({y: sha for y, sha in (gitio.indeks_girdileri(self.kok, kl) or {}).items() if test_yolu_uygun(y)})
        girdi = dict(list(girdi.items())[:testbag.DOSYA_SAYISI])
        ham = gitio.nesneler(self.kok, girdi.values())
        return {y: ham[s] for y, s in girdi.items() if s in ham and len(ham[s]) <= testbag.DOSYA_SINIRI}


class UstKaynak:
    """Bir kaynağın üstüne bellekteki içerik bindirir (yazılmak üzere olan dosya): `ust` = {yol: bayt}."""

    def __init__(self, alt, ust):
        self.alt, self.ust = alt, dict(ust)
        self.ad = getattr(alt, "ad", "çalışma ağacı") + " + yazım"

    def dosyalar(self, belge):
        yollar = set(self.alt.dosyalar(belge))
        yollar |= {y for y in self.ust if y.startswith(belge + "/") and y.endswith(UZANTILAR)
                   and not any(p.startswith(".") for p in y.split("/"))}
        return sorted(yollar)

    def oku(self, yol):
        return self.ust[yol] if yol in self.ust else self.alt.oku(yol)

    def var(self, yol):
        return yol in self.ust or self.alt.var(yol)

    def ayar_metni(self):
        return self.alt.ayar_metni()

    def test_dosyalari(self, kokler):
        sonuc = self.alt.test_dosyalari(kokler)
        sonuc.update({y: b for y, b in self.ust.items() if test_yolu_uygun(y)
                      and any(y.startswith(k + "/") for k in kokler)})
        return sonuc


def yukle(kaynak, belge):
    """Kaynaktaki belge klasörünü okuyup Korpus kurar. `raflar.yaml` yoksa `korpus.raflar` None kalır."""
    yollar = kaynak.dosyalar(belge)
    ham = kaynak.oku(f"{belge}/raflar.yaml") if f"{belge}/raflar.yaml" in yollar else None
    if ham is None:
        k = Korpus(kaynak, belge)
        k.dosya_yollari = list(yollar)
        return k
    metin = ham.decode("utf-8", "replace")
    k = Korpus(kaynak, belge, raflar_modulu.oku(metin), metin)
    k.dosya_yollari = list(yollar)
    for yol in yollar:
        parcalar = yol[len(belge) + 1:].split("/")
        if len(parcalar) == 1:
            if parcalar[0] in k.raflar.kok_dosyalari:
                k.kok_icerik[parcalar[0]] = kaynak.oku(yol) or b""
            else:
                k.rafsiz.append((yol, "kök dosya değil ve kayıtlı bir rafta değil (raflar.yaml `kok-dosyalari`)"))
            continue
        raf = k.raflar.yola_gore(parcalar[0])
        if raf is None:
            k.rafsiz.append((yol, f"`{parcalar[0]}` kayıtlı bir raf değil (raflar.yaml)"))
        elif len(parcalar) > 2:
            k.rafsiz.append((yol, f"raf {raf.ad} alt klasör içermez"))
        else:
            kimlik, uygun = ad_coz(raf, parcalar[1])
            if not uygun:
                k.rafsiz.append((yol, _ad_mesaji(raf)))
                continue
            icerik = kaynak.oku(yol)
            if icerik is not None:
                k.ekle(Kayit(yol, raf, icerik, kimlik))
    return k


def _ad_mesaji(raf):
    if raf.onekli:
        return f"dosya adı {raf.onek}-NNNN-<konu>.md biçiminde olmalı (raf {raf.ad}; README ve şablon raflarda yok)"
    return f"dosya adı <konu>.md olmalı: küçük harf, rakam, tire (raf {raf.ad}; README ve şablon raflarda yok)"
