"""Belge kapısı: bütün kuralları koşar, muaf listesini uygular, "N dosya, M kural tarandı" der.

Kapı yalnız belgeyi denetler, kod testi koşmaz (K-0187/r01). Çalışma ağacı yargılanır; taban (varsayılan `HEAD`) donma,
silme ve gevşeme kurallarının karşılaştırma durumudur. Taban yoksa o kurallar atlanır ve rapor bunu söyler.
Sıfır dosya taramak başarısızlıktır.
"""
import os
from dataclasses import dataclass, field

from . import depo, gitio, giris, kural_boyut, kural_degisim, kural_kayit, kural_plan, kural_test, kural_yapi, kural_zincir, muaf
from .bulgu import RET, UYARI, Bulgu, sirala
from .cekirdek_yolu import ortak


@dataclass
class Hal:
    k: object                  # yargılanan korpus
    t: object                  # taban korpusu ya da None
    repo: str
    bugun: str
    kod_anma: object = None    # commit'e girecek kodun/mesajın andığı kimlikler (küme) ya da None (bilinmiyor): `kodla gelecek` denetimi
    onbellek: dict = field(default_factory=dict)      # test kökleri ve havuz: hal başına bir kez, ilk kullanımda
    ozet: dict = field(default_factory=dict)          # N2'nin durum sayımı


def _d1(h):
    return h.d1_y4_sonucu[0]


# (kod, işlev, ne yapar); sıra rapor sırasıdır. D1 ve Y4'ün taban yarısı `kural_degisim.d1_y4`ten birlikte gelir.
KURALLAR = (
    ("Y1", kural_yapi.y1, "raf ve ad"), ("Y2", kural_yapi.y2, "alanlar"), ("Y4", kural_yapi.y4_dosya, "madde kimliği"),
    ("Y5", kural_yapi.y5, "numara"), ("Y6", kural_yapi.y6, "eski ad"), ("Y8", kural_yapi.y8, "biçim"),
    ("Y9", kural_yapi.y9, "raflar.yaml"), ("B1", kural_zincir.b1, "atıf"), ("B3", kural_test.b3, "test etiketi"),
    ("T1", kural_kayit.t1, "gerekçe"), ("T3", kural_kayit.t3, "ret ve kapsam dışı"), ("T5", kural_kayit.t5, "güncel hüküm"),
    ("D1", None, "donma"), ("D2", kural_zincir.d2, "yerini-alan zinciri"), ("D3", kural_zincir.d3, "düşürme sebebi"),
    ("A1", kural_kayit.a1, "tetik ya da sahip"), ("A3", kural_kayit.a3, "ihlal"), ("A5", kural_kayit.a5_kapanis, "kapanış"),
    ("P1", kural_plan.p1, "hasat"), ("P2", kural_plan.p2, "plan adı"), ("K1", kural_degisim.k1, "raf gevşemesi"),
    ("G1", giris.g1, "giriş"), ("N1", kural_boyut.n1, "boyut"), ("N2", kural_test.n2, "doğrulama"),
    ("N3", muaf.n3, "muaf listesi"), ("N4", kural_kayit.n4, "rehber"), ("N5", kural_kayit.n5, "bedel"),
)


@dataclass
class Sonuc:
    dosya: int = 0
    kural: int = 0
    bulgular: list = field(default_factory=list)
    muaf: int = 0
    taban: str = ""            # taban rev'i; "" = taban yok
    atlanan: list = field(default_factory=list)
    dogrulama: dict = field(default_factory=dict)     # hüküm doğrulama sayımı (N2): bagli kirma testlenemez uyumsuz kodla-gelecek muaf eksik

    @property
    def ret(self):
        return [b for b in self.bulgular if b.seviye == RET]

    @property
    def uyari(self):
        return [b for b in self.bulgular if b.seviye == UYARI]

    @property
    def basarili(self):
        return self.dosya > 0 and not self.ret

    def ozet_satirlari(self):
        """`kapi --ozet`: ilk satır, doğrulama sayımı ve kural başına ret sayısı."""
        s = [self.satirlar()[0]]
        d = self.dogrulama
        if d:
            parca = ", ".join(f"{kural_test.AD[a]} {d.get(a, 0)}" for a in
                              ("bagli", "kirma", "testlenemez", "uyumsuz", "kodla-gelecek", "muaf", "eksik"))
            s.append(f"doğrulama ({d.get('toplam', 0)} güncel hüküm): {parca}")
            if d.get("cozulmeyen"):
                s.append(f"not: {d['cozulmeyen']} hükmün `test:` ifadesi çözülmedi (test kökü bildirilmemiş: `test-kokleri`)")
        kurallar = {}
        for b in self.ret:
            kurallar[b.kural] = kurallar.get(b.kural, 0) + 1
        s.append("ret kurallara göre: " + (", ".join(f"{k} {n}" for k, n in sorted(kurallar.items())) or "yok"))
        return s

    def satirlar(self, uyari_goster=True):
        ilk = f"kapi: {self.dosya} dosya, {self.kural} kural tarandı; ret {len(self.ret)}, uyarı {len(self.uyari)}"
        ek = [f"muaf {self.muaf}"] if self.muaf else []
        ek.append(f"taban {self.taban}" if self.taban else "taban yok (donma, silme, gevşeme kuralları atlandı)")
        s = [f"{ilk} ({', '.join(ek)})"]
        if self.dosya == 0:
            s.append("BAŞARISIZ: hiç dosya taranmadı (belge klasörü ya da raflar.yaml yok)")
        s.extend(b.metin() for b in self.bulgular if uyari_goster or b.seviye == RET)
        return s


def hal_kur(repo, belge=None, taban="HEAD", bugun=None, kaynak=None):
    """(Hal ya da None, taban adı): `kaynak` yargılanan durumdur (varsayılan çalışma ağacı); taban bir git commit'i."""
    belge = belge or depo.belge_koku(repo)
    k = depo.yukle(kaynak or depo.DiskKaynak(repo), belge)
    t, ad = None, ""
    if taban and gitio.repo_koku(repo) and gitio.commit_coz(repo, taban):
        t = depo.yukle(depo.GitKaynak(repo, taban), depo.taban_belge_koku(repo, taban))
        if t.raflar is None:
            t = None                  # tabanın kendi belge klasöründe belge sistemi yok: ilk kurulum, karşılaştırılacak şey yok
        else:
            ad = taban
    return Hal(k, t, repo, bugun or ortak.bugun()), ad


def calistir(repo, belge=None, taban="HEAD", bugun=None, kaynak=None):
    repo = os.path.abspath(repo)
    h, taban_adi = hal_kur(repo, belge, taban, bugun, kaynak)
    return calistir_hal(h, taban_adi)


def calistir_hal(h, taban_adi=""):
    sonuc = Sonuc(dosya=len(h.k.dosya_yollari), taban=taban_adi)
    if h.k.raflar is None:
        sonuc.kural = 1
        sonuc.bulgular = kural_yapi.y9(h)
        sonuc.dosya = 0
        return sonuc
    ham = []
    d1, y4_taban = kural_degisim.d1_y4(h)
    for kod, fn, _ in KURALLAR:
        try:
            if kod == "D1":
                bulgu = d1
            else:
                bulgu = fn(h)
                if kod == "Y4":
                    bulgu = bulgu + y4_taban
                elif kod == "A5":
                    bulgu = bulgu + kural_degisim.a5_silinen(h)
        except Exception as e:                       # bir kuralın çökmesi kapıyı sessizce geçirmez
            bulgu = [Bulgu(kod, f"{h.k.belge}", 1, f"kural çöktü: {type(e).__name__}: {e}")]
        ham.extend(bulgu)
        sonuc.kural += 1
    sozluk, _ = muaf.oku(h.k.kok_metin(muaf.DOSYA))
    kalan, sonuc.muaf, kullanilan = muaf.uygula(ham, sozluk)
    sonuc.dogrulama = _dogrulama_sayimi(h, sozluk)
    kalan.extend(muaf.gereksiz(f"{h.k.belge}/{muaf.DOSYA}", sozluk, kullanilan))
    if h.t is None:
        sonuc.atlanan = ["D1", "Y4 (taban)", "A5 (silme)", "K1", "N3 (büyüme)", "P2"]
    sonuc.bulgular = sirala(kalan)
    return sonuc


def _dogrulama_sayimi(h, muaf_sozluk):
    """N2'nin hüküm başına durumu → sayım; `eksik` hükmün kendisi ya da kaydı N2 muaf listesindeyse `muaf` sayılır."""
    durumlar = h.ozet.get("durumlar")
    if durumlar is None:
        return {}
    gir = set(muaf_sozluk.get("N2", ()))
    say = {a: 0 for a in ("bagli", "kirma", "testlenemez", "uyumsuz", "kodla-gelecek", "muaf", "eksik")}
    for ref, durum in durumlar.items():
        if durum == "eksik" and (ref in gir or ref.split("/")[0] in gir):
            durum = "muaf"
        say[durum] += 1
    say["toplam"] = len(durumlar)
    say["cozulmeyen"] = h.ozet.get("cozulmeyen", 0)
    return say
