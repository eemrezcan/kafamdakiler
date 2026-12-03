"""Kararla test bağı: N2 (hükmün doğrulaması gerçekten çözülür) ve B3 (test etiketi var olan, güncel bir hükmü gösterir).

Kapı yalnız METİN okur, kod testi koşmaz (K-0187/r01): bir testin "var" olması, test dosyasında o adlı test tanımının
bulunması demektir; geçip geçmediğini CI ve geliştirici söyler.

N2: her güncel hükmün doğrulaması şu durumlardan biridir (bir hüküm tek durumda sayılır; öncelik soldan sağa):
    bağlı > kırma denemesi > uyumsuz > testlenemez > kodla gelecek,  hiçbiri yoksa eksik (muaf listesinde ise muaf).
- `test: yol::ad` gerçek dosya ve o dosyada o adlı test; ya da `test: karar: K-0007/m01` etiketli en az bir test.
  Test kökü bildirilmemiş repoda (`test-kokleri` yok) yalnız biçim denetlenir (çözülemez; raporda "çözülmedi" diye sayılır).
- `kırma denemesi: tarih komut`, `testlenemez: sebep`, `uyumsuz: A-NNNN` (kayıt gerçek ve ihlal bu hüküm) kapıda sayılır.
- `kodla gelecek`: kararı anan ilk kod commit'i doğrulamayı da getirmeli. Pre-commit commit'e girecek kodun eklenen
  satırlarına bakar: hüküm kimliği (`K-0007/m01`) ya da kayıt kimliği (`K-0007`) geçiyor ve hüküm hâlâ yalnız `kodla gelecek`
  ise commit reddedilir. Kararı hiç anmayan kod yakalanamaz (belgelenmiş sınır).

B3: test etiketleri (`testbag.py`) üç açıdan denetlenir: kopuk (etiketin altında test yok), var olmayan hüküm, yerini almış
ya da düşmüş hükme bağlı test.
"""
import re

from . import testbag
from .bulgu import UYARI, Bulgu
from .cekirdek_yolu import kalip, ustbilgi
from .kural_kayit import (BICIM_OZETI, _b, _dogrulama_kaynaklari, _gecerli, _karar_kayitlari, _uyumsuz_hatasi,
                          dogrulama_satirlari)

DURUMLAR = ("bagli", "kirma", "uyumsuz", "testlenemez", "kodla-gelecek")     # öncelik sırası
AD = {"bagli": "bağlı", "kirma": "kırma denemesi", "uyumsuz": "uyumsuz", "testlenemez": "testlenemez",
      "kodla-gelecek": "kodla gelecek", "muaf": "muaf", "eksik": "eksik"}
_ETIKET_IFADESI = re.compile(rf"^(?:karar\s*:\s*)?\[?\s*({testbag.KIMLIK})\s*\]?$")


# --- kökler ve havuz (hal başına bir kez) -----------------------------------------------------------------------
def kokler(h):
    """({klasör: (diller)}, [(dosya, hata)]): `raflar.yaml` ve `.beyin.yaml` içindeki `test-kokleri` birleşimi."""
    on = h.onbellek
    if "kokler" not in on:
        kok = dict(h.k.raflar.test_kokleri) if h.k.raflar else {}
        hatalar = []
        ayar = h.k.kaynak.ayar_metni() if hasattr(h.k.kaynak, "ayar_metni") else None
        if ayar:
            ham, _ = ustbilgi.coz(ayar)
            ek, hh = testbag.kokleri_coz(ham.get("test-kokleri"))
            hatalar.extend((".beyin.yaml", m) for m in hh)
            for kl, diller in ek.items():
                kok[kl] = tuple(dict.fromkeys((*kok.get(kl, ()), *diller)))
        on["kokler"] = (kok, hatalar)
    return on["kokler"]


def havuz(h):
    on = h.onbellek
    if "havuz" not in on:
        kok, _ = kokler(h)
        dosyalar = h.k.kaynak.test_dosyalari(list(kok)) if kok and hasattr(h.k.kaynak, "test_dosyalari") else {}
        on["havuz"] = testbag.Havuz(dosyalar, kok)
    return on["havuz"]


# --- test ifadesi çözümü ---------------------------------------------------------------------------------------
def test_coz(h, ref, deger):
    """`test:` ifadesi → ("ok", "") | ("kok-yok", "") | ("hata", neden). Yalnız metin yetmez: dosya ve test gerçek olmalı."""
    kok, _ = kokler(h)
    d = " ".join(str(deger).strip().strip("`").split())
    if not kok:
        return "kok-yok", ""
    hv = havuz(h)
    m = _ETIKET_IFADESI.match(d)
    if m:
        if m.group(1) != ref:
            return "hata", f"etiket {m.group(1)} bu hükmü ({ref}) göstermiyor; kendi hükmünün etiketi yazılır"
        if ref not in hv.etiketler()[0]:
            return "hata", (f"hiçbir test kökünde `{ref}` etiketli test yok (etiket silinmiş ya da kopuk): "
                            "test `@pytest.mark.karar`, `[Trait(\"Karar\", …)]`, `[K-…]` ya da `karar: …` yorumuyla etiketlenir")
        return "ok", ""
    if "::" in d:
        dosya, _, ad = d.partition("::")
        yol = hv.yol_coz(dosya)
        if yol is None:
            return "hata", (f"test dosyası bulunamadı ya da test köklerinde değil: {dosya.strip()} "
                            f"(kökler: {', '.join(sorted(kok))})")
        if hv.test_bul(yol, ad) is None:
            return "hata", f"{yol} içinde `{ad.strip()}` adlı test yok (test silinmiş ya da yeniden adlandırılmış)"
        return "ok", ""
    return "hata", (f"`test:` ifadesi `yol::test_adi` ya da etiket (`karar: {ref}`) olmalı, yalnız metin yetmez: {d!r}")


# --- N2 ------------------------------------------------------------------------------------------------------
def hukum_durumu(h, k, m):
    """Bir güncel hükmün doğrulama durumu: (durum, bulgu ya da None, cozulmedi). `cozulmedi`: test kökü olmadığından
    `test:` yalnız biçimden geçti."""
    ref = k.ref(m)
    satirlar = [s for metin in _dogrulama_kaynaklari(k, m) for s in dogrulama_satirlari(metin)]
    if not satirlar:
        return "eksik", _b("N2", k, m, f"{m['kimlik']}: doğrulama yok; biçimler: {BICIM_OZETI}"), False
    durumlar, sorunlar, test_hatalari, cozulmedi = set(), [], [], False
    for anahtar, deger in satirlar:
        if not _gecerli(anahtar, deger):
            sorunlar.append(f"doğrulama biçimi geçersiz ({anahtar}: {deger!r}); biçimler: {BICIM_OZETI}")
        elif anahtar == "uyumsuz":
            hata = _uyumsuz_hatasi(h, k, m, deger)
            if hata:
                sorunlar.append(hata)
            else:
                durumlar.add("uyumsuz")
        elif anahtar == "test":
            sonuc, neden = test_coz(h, ref, deger)
            if sonuc == "hata":
                test_hatalari.append(neden)
            else:
                durumlar.add("bagli")
                cozulmedi = cozulmedi or sonuc == "kok-yok"
        elif anahtar == "kirma denemesi":
            durumlar.add("kirma")
        elif anahtar == "testlenemez":
            durumlar.add("testlenemez")
        else:
            durumlar.add("kodla-gelecek")
    if test_hatalari:
        return "eksik", _b("N2", k, m, f"{m['kimlik']}: test bağı çözülemedi: {test_hatalari[0]}"), False
    if not durumlar:
        return "eksik", _b("N2", k, m, f"{m['kimlik']}: {sorunlar[0]}"), False
    durum = next(x for x in DURUMLAR if x in durumlar)
    return durum, None, cozulmedi and durum == "bagli"


def _anildi(h, k, m):
    anma = h.kod_anma or ()
    return k.ref(m) in anma or (k.ad_kimligi in anma if k.ad_kimligi else False)


def kodla_gelecek_bulgusu(h, k, m):
    return _b("N2", k, m, f"{m['kimlik']}: doğrulama `kodla gelecek` ama bu commit kararı anıyor: kararı anan ilk kod "
                          "commit'i doğrulamayı da getirir; `test: yol::ad` (ya da `testlenemez: sebep`) yaz")


def n2(h):
    """N2: her güncel hükümde çözülen doğrulama; `h.ozet` durum sayımını doldurur."""
    out, durumlar, cozulmeyen = [], {}, 0
    for k in _karar_kayitlari(h):
        for m in k.guncel_maddeler(kalip.HUKUM):
            durum, bulgu, cozulmedi = hukum_durumu(h, k, m)
            cozulmeyen += cozulmedi
            durumlar[k.ref(m)] = durum
            if bulgu:
                out.append(bulgu)
            elif durum == "kodla-gelecek" and h.kod_anma is not None and _anildi(h, k, m):
                out.append(kodla_gelecek_bulgusu(h, k, m))
    h.ozet.update(durumlar=durumlar, cozulmeyen=cozulmeyen, kok=bool(kokler(h)[0]))
    return out


def kod_anma_denetimi(h):
    """Yalnız `kodla gelecek` hükümleri için commit'in kodunun onları anıp anmadığını bakar (kod-yalnız commit'te kapı
    tamamı koşmaz; eski bir kırmızı kod commit'ini durdurmaz)."""
    out = []
    if h.k.raflar is None or not h.kod_anma:
        return out
    for k in _karar_kayitlari(h):
        for m in k.guncel_maddeler(kalip.HUKUM):
            if not _anildi(h, k, m):
                continue
            metin = " ".join(_dogrulama_kaynaklari(k, m))
            if not any(a == "kodla gelecek" for a, _ in dogrulama_satirlari(metin)):
                continue
            durum, _, _ = hukum_durumu(h, k, m)
            if durum == "kodla-gelecek":
                out.append(kodla_gelecek_bulgusu(h, k, m))
    return out


# --- B3 ------------------------------------------------------------------------------------------------------
def b3(h):
    """B3: test etiketi var olan, güncel bir hükmü gösterir ve gerçek bir teste bağlıdır."""
    out = [Bulgu("B3", yol, 1, f"{mesaj}") for yol, mesaj in kokler(h)[1]]
    kok, _ = kokler(h)
    if not kok or h.k.raflar is None:
        return out
    hv = havuz(h)
    for kl in sorted(kok):
        if not any(y.startswith(kl + "/") for y in hv.ham):
            out.append(Bulgu("B3", f"{h.k.belge}/raflar.yaml", 1,
                             f"test kökünde ({kl}) {', '.join(kok[kl])} test dosyası yok: yol yanlış olabilir, etiketler görülmez",
                             UYARI))
    bagli, kopuk = hv.etiketler()
    for d, e in kopuk:
        out.append(Bulgu("B3", d.yol, e.satir, f"kopuk etiket{' ' + e.ref if e.ref else ''}: {e.kopuk}"))
    for ref in sorted(bagli):
        kayit, madde = h.k.madde_bul(ref)
        for d, t, e in bagli[ref]:
            mesaj = None
            if "/" not in ref:
                mesaj = f"etiket madde kimliği ister (K-0007/m01), kayıt kimliği yetmez: {ref} (test {t.ad})"
            elif kayit is None or madde is None:
                mesaj = f"var olmayan hükme bağlı test: {ref} diye bir hüküm yok (test {t.ad})"
            elif madde["tur"] != kalip.HUKUM:
                mesaj = f"{ref} bir hüküm (m) değil, etiket yalnız hükmü gösterir (test {t.ad})"
            elif not kayit.guncel_mi(madde):
                yeni = madde["alan"].get("yerini-alan") or kayit.alan("yerine") or ""
                mesaj = (f"yerini almış (ya da düşmüş) hükme bağlı test: {ref}"
                         f"{' (yerine ' + str(yeni) + ')' if yeni else ''}; test güncel hükme bağlanır (test {t.ad})")
            if mesaj:
                out.append(Bulgu("B3", d.yol, e.satir, mesaj))
    return out
