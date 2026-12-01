"""Tabana (git commit'i) göre değişim kuralları: D1 donma, Y4 (tabandaki madde silinemez), A5 (açık kayıt silinemez),
K1 (raf gevşemesi yeni karar ister). Taban yoksa (git yok, ilk commit, tabanda `raflar.yaml` yok) bu kurallar atlanır.

Donma (D1): kabul edilen madde metni değişmez. Serbest olanlar (kurulum planı, karar 5): yeni madde eklemek, doğrulama (`k`)
maddesine yazmak, güncel maddeyi yerini-aldı ya da düştü işaretlemek (zincir D2/D3'te denetlenir), açık bir belirlemediği (`u`)
maddeyi kapandı işaretlemek (faz 3 geçmiş ölçümü: brain K-0183 u01) ve `bilinmiyor` / "Belgede yazılmamış" alanını kaynağıyla
doldurmak.
"""
from . import raflar as raflar_modulu
from .bulgu import Bulgu
from . import testbag
from .cekirdek_yolu import dil, kalip, ustbilgi

_ATLA = ("durum",)
_SONRADAN = ("kimlik", "sonuc")    # tabanda hiç yoksa (eski biçimli kayıt) eklenmesi değişiklik değil, doldurmadır; kimlik tabanda dosya adındandır


def _n(v):
    if isinstance(v, (list, tuple)):
        v = ", ".join(str(x) for x in v)
    return " ".join(str(v if v is not None else "").split())


def _bilinmiyor(v):
    return dil.katla(_n(v)).startswith(("bilinmiyor", "belgede yazilmamis"))


def madde_farki(em, ym):
    """Eski ve yeni madde sözlüğü → donmuş parçada ne değişti (liste; boşsa serbest değişim)."""
    if em["tur"] == kalip.DOGRULAMA:
        return []
    sorun, doldu = [], False
    if em["tur"] != ym["tur"]:
        sorun.append("türü değişti")
    if _n(em["baslik"]) != _n(ym["baslik"]):
        sorun.append("başlığı değişti")
    if em["durum"] != ym["durum"] and not (em["durum"] == kalip.GUNCEL and (
            ym["durum"] in (kalip.YERINI_ALDI, kalip.DUSTU) or (em["tur"] == kalip.BELIRLEMEDIGI and ym["durum"] == kalip.KAPANDI))):
        sorun.append(f"durumu geri alındı ya da değişti ({em['durum']} → {ym['durum']})")
    for ad, ev in em["alan"].items():
        if ad in _ATLA:
            continue
        yv = ym["alan"].get(ad)
        if _n(ev) != _n(yv):
            if _bilinmiyor(ev):
                doldu = True
            else:
                sorun.append(f"`{ad}` değişti")
    eg, yg = _n(em["govde"]), _n(ym["govde"])
    if eg != yg:
        if _bilinmiyor(eg):
            doldu = True
        elif not (doldu and yg.startswith(eg)):
            sorun.append("gövde metni değişti")
    return sorun


def _bulgu(kural, k, mesaj, m=None):
    return Bulgu(kural, k.yol, k.satir(m), mesaj, kayit=k.ad_kimligi, madde=k.ref(m) if m else None)


def d1_y4(h):
    """(D1, Y4 tabanı): donuk rafta tabandaki kayıt ve madde silinemez, metni değişemez."""
    if h.t is None:
        return [], []
    d1, y4 = [], []
    for kimlik, eskiler in h.t.kimlikler.items():
        ek = eskiler[0]
        if not ek.raf.donuk:
            continue
        yk = h.k.kayit(kimlik)
        if yk is None:
            y4.append(Bulgu("Y4", ek.yol, 1, f"tabandaki kayıt silinemez: {kimlik} ({len(ek.maddeler)} madde); "
                                             "yön dönerse yeni kayıt açılır, eskisi yerini aldı olur", kayit=kimlik))
            continue
        for ad, eski, yeni in (("kimlik", ek.ad_kimligi, yk.ad_kimligi), ("sonuc", ek.alan("sonuc"), yk.alan("sonuc"))):
            if _n(eski) != _n(yeni) and not (ad in _SONRADAN and not _n(eski)):
                d1.append(_bulgu("D1", yk, f"donmuş kayıtta `{ad}` değişti ({_n(eski)!r} → {_n(yeni)!r})"))
        for em in ek.maddeler:
            ym = yk.madde(em["kimlik"])
            if ym is None:
                y4.append(_bulgu("Y4", yk, f"{em['kimlik']}: tabandaki madde silinemez", None))
                continue
            for s in madde_farki(em, ym):
                d1.append(_bulgu("D1", yk, f"{em['kimlik']}: kabul edilen madde donmuş, {s}", ym))
    return d1, y4


def a5_silinen(h):
    """A5 (silme): tabanda açık olan gündem ya da uyumsuzluk kaydı sessizce silinemez; kapatılır (`karar kapat`)."""
    if h.t is None:
        return []
    out = []
    for raf_tur in ("gundem", "uyumsuzluk"):
        for ek in h.t.turu(raf_tur):
            if ek.acik_mi and ek.ad_kimligi and h.k.kayit(ek.ad_kimligi) is None:
                out.append(Bulgu("A5", ek.yol, 1, f"açık kayıt sessizce silinemez: {ek.ad_kimligi}; `beyin karar kapat` ile "
                                                  "kapanış yazılır", kayit=ek.ad_kimligi))
    return out


# --- K1 ---------------------------------------------------------------------------------------
def etkin_kokler(korpus):
    """Test kökleri: `raflar.yaml` ve `.beyin.yaml` içindeki `test-kokleri` birleşimi ({klasör: diller}). Kaynak ayar dosyasını
    okuyamazsa (ya da dosya yoksa) yalnız `raflar.yaml`ınki sayılır: `.beyin.yaml`ı silmek kökleri de silmiştir."""
    kok = {k: tuple(v) for k, v in korpus.raflar.test_kokleri.items()} if korpus.raflar else {}
    ayar = korpus.kaynak.ayar_metni() if hasattr(korpus.kaynak, "ayar_metni") else None
    if ayar:
        ek, _ = testbag.kokleri_coz(ustbilgi.coz(ayar)[0].get("test-kokleri"))
        for kl, diller in ek.items():
            kok[kl] = tuple(dict.fromkeys((*kok.get(kl, ()), *diller)))
    return kok


def kok_gevsemeleri(eski, yeni):
    """Etkin test kökü birleşimi daralırsa (kök silindi, dil çıktı, klasör yeniden adlandırıldı ya da ayar dosyası gitti) gevşemedir
    (K1, faz 5): kök hangi dosyada tanımlı olursa olsun karşılaştırma birleşim üzerindedir; kök eklemek ya da kökü bir dosyadan
    ötekine taşımak (birleşim aynı) gevşeme değildir."""
    g = []
    for kl, diller in eski.items():
        gidenler = set(diller) - set(yeni.get(kl, ()))
        if gidenler:
            g.append(f"test kökü kaldırıldı ({kl}: {', '.join(sorted(gidenler))}); kararla test bağı (B3) o klasörü görmez olur")
    return g


def gevsemeler(eski, yeni):
    """Taban raflar.yaml'ına göre kuralı gevşeten değişiklikler (metin listesi; test kökleri `kok_gevsemeleri`nde)."""
    g = []
    for ad, er in eski.rafs.items():
        yr = yeni.rafs.get(ad)
        if yr is None:
            g.append(f"raf {ad} kaldırıldı")
            continue
        for alan in ("yol", "tur", "onek"):
            if getattr(er, alan) != getattr(yr, alan):
                g.append(f"raf {ad}: {alan} değişti ({getattr(er, alan)!r} → {getattr(yr, alan)!r})")
        if er.indeks and not yr.indeks:
            g.append(f"raf {ad}: indeks evet → hayir")
        if er.donuk and not yr.donuk:
            g.append(f"raf {ad}: donuk evet → hayir")
    for s in raflar_modulu.SINIR_ADLARI:
        if any(y > e for e, y in zip(eski.sinirlar[s], yeni.sinirlar[s])):
            g.append(f"sınır {s} yükseltildi ({eski.sinirlar[s]} → {yeni.sinirlar[s]})")
    if yeni.plan_gun > eski.plan_gun:
        g.append(f"plan-bekleme-gun yükseltildi ({eski.plan_gun} → {yeni.plan_gun})")
    ek = set(yeni.kok_dosyalari) - set(eski.kok_dosyalari)
    if ek:
        g.append(f"kök dosya izni eklendi: {', '.join(sorted(ek))}")
    return g


def k1(h):
    """K1: raflar.yaml'ı gevşeten değişiklik, tabanda olmayan yeni bir güncel hükmü `kural-degisiklikleri`ne ekleyerek geçer;
    liste yalnız uzar."""
    if h.t is None or h.t.raflar is None or h.k.raflar is None:
        return []
    yol, eski, yeni, out = f"{h.k.belge}/raflar.yaml", h.t.raflar, h.k.raflar, []
    for silinen in sorted(set(eski.degisiklikler) - set(yeni.degisiklikler)):
        out.append(Bulgu("K1", yol, 1, f"kural-degisiklikleri yalnız uzar: {silinen} silinemez"))
    g = gevsemeler(eski, yeni) + kok_gevsemeleri(etkin_kokler(h.t), etkin_kokler(h.k))
    if h.t.belge != h.k.belge:
        g.append(f"belge klasörü değişti ({h.t.belge} → {h.k.belge}); taban karşılaştırması kaçırılamaz")
    if not g:
        return out
    yeni_girisler = [d for d in yeni.degisiklikler if d not in eski.degisiklikler]
    izinli = False
    for d in yeni_girisler:
        k, m = h.k.madde_bul(d)
        _, taban_m = h.t.madde_bul(d)
        izinli = izinli or bool(k and m and m["tur"] == kalip.HUKUM and k.guncel_mi(m) and taban_m is None)
    if not izinli:
        out.extend(Bulgu("K1", yol, 1, f"raf kuralı gevşiyor: {x}; tabanda olmayan yeni bir güncel hüküm "
                                       "(`kural-degisiklikleri: [K-0012/m01]`) ister") for x in g)
    return out
