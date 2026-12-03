"""Var olan kayıtta komutla yapılan düzenlemeler: `yerini-al`, `dusur`, `kapat`. Hepsi donma (D1) izin verdiği değişikliklerdir:
maddenin `durum` alanı ve yeni bir alan eklenir; metin, başlık ve öbür alanlar değişmez.

Komut yazmadan önce ön koşulları denetler (madde var ve güncel, hedef var ve güncel, gündem açık…); yazım atomiktir
(geçici dosya + yeniden adlandırma).
"""
import os
import re

from .cekirdek_yolu import dil, madde as madde_modulu, ortak, ustbilgi

_CIT = re.compile(r"^[ \t]*(```|~~~)")
SEBEPLER = ("zaten-cevapli", "soru-degil", "kapsam-disi", "gecersiz")
KAPANDI_OK = "kapandı → "


class DuzenlemeHatasi(Exception):
    pass


def atomik_yaz(mutlak, metin):
    gecici = f"{mutlak}.{os.getpid()}.tmp"
    with open(gecici, "w", encoding="utf-8", newline="\n") as f:
        f.write(metin)
    os.replace(gecici, mutlak)


def _yaml_blogu(satirlar, mid):
    """Maddenin yaml bloğunun (açılış, kapanış) satır indeksleri; bulunamazsa None."""
    kod, baslik = False, None
    for i, s in enumerate(satirlar):
        if _CIT.match(s):
            if baslik is not None and not kod and s.strip().startswith("```yaml"):
                bas = i
                for j in range(i + 1, len(satirlar)):
                    if satirlar[j].strip().startswith("```"):
                        return bas, j
                return None
            kod = not kod
            continue
        m = None if kod else madde_modulu.MADDE_BASLIGI.match(s)
        if m:
            if baslik is not None:
                return None            # sonraki madde başladı, yaml bloğu yoktu
            baslik = i if m.group(1) == mid else None
    return None


def madde_yaml_guncelle(metin, mid, degisiklikler):
    """Maddenin yaml bloğunda anahtarları değiştirir ya da ekler (sırayı ve öbür satırları korur)."""
    satirlar = metin.split("\n")
    blok = _yaml_blogu(satirlar, mid)
    if blok is None:
        raise DuzenlemeHatasi(f"{mid} maddesinin yaml bloğu bulunamadı")
    bas, son = blok
    for anahtar, deger in degisiklikler.items():
        yeni = ustbilgi.yaz_satirlari(anahtar, deger)
        for i in range(bas + 1, son):
            if re.match(rf"{re.escape(anahtar)}[ \t]*:", satirlar[i]):
                satirlar[i:i + 1] = yeni
                son += len(yeni) - 1
                break
        else:
            satirlar[son:son] = yeni
            son += len(yeni)
    return "\n".join(satirlar)


def _oku(repo, k):
    with open(os.path.join(repo, k.yol), encoding="utf-8", newline="") as f:
        return f.read()


def _madde_coz(korpus, ref, ad):
    k, m = korpus.madde_bul(ref)
    if k is None or m is None:
        raise DuzenlemeHatasi(f"{ad} madde bulunamadı: {ref} (K-0012/m01 biçimi)")
    if k.raf.tur != "karar":
        raise DuzenlemeHatasi(f"{ad} madde karar kaydında olmalı: {ref}")
    return k, m


def yerini_al(repo, korpus, eski_ref, yeni_ref):
    """Eski güncel maddeyi yeni güncel maddenin yerine geçmiş işaretler (`durum: yerini-aldi`, `yerini-alan`). Döner: (yol, yeni metin)."""
    ek, em = _madde_coz(korpus, eski_ref, "eski")
    yk, ym = _madde_coz(korpus, yeni_ref, "yeni")
    if (ek.yol, em["kimlik"]) == (yk.yol, ym["kimlik"]):
        raise DuzenlemeHatasi("madde kendi yerini alamaz")
    if not ek.guncel_mi(em):
        raise DuzenlemeHatasi(f"{ek.ref(em)} zaten güncel değil ({em['durum']}); yerine geçen yeniden işaretlenmez")
    if not yk.guncel_mi(ym):
        raise DuzenlemeHatasi(f"{yk.ref(ym)} güncel değil; yerine yalnız güncel madde geçer")
    if em["tur"] != ym["tur"]:
        raise DuzenlemeHatasi(f"tür uyuşmuyor: {em['tur']} ≠ {ym['tur']}; hüküm hükmün, ret retin yerini alır")
    yeni = madde_yaml_guncelle(_oku(repo, ek), em["kimlik"], {"durum": "yerini-aldi", "yerini-alan": yk.ref(ym)})
    return ek.yol, yeni


def dusur(repo, korpus, ref, sebep):
    """Güncel maddeyi sebebiyle düşürür (`durum: dustu`, `dusurme`)."""
    sebep = " ".join(str(sebep or "").split())
    if len(sebep) < 3:
        raise DuzenlemeHatasi("düşürmenin sebebi yazılır: --sebep \"…\"")
    k, m = _madde_coz(korpus, ref, "düşürülecek")
    if not k.guncel_mi(m):
        raise DuzenlemeHatasi(f"{k.ref(m)} zaten güncel değil ({m['durum']})")
    return k.yol, madde_yaml_guncelle(_oku(repo, k), m["kimlik"], {"durum": "dustu", "dusurme": sebep})


def kapat(repo, korpus, kimlik, karar=None, sebep=None, neden=None):
    """Açık gündemi ya da uyumsuzluğu kapatır; döner: {yol: yeni metin} (gündem kararla kapanınca kararın `diger-sorular`ı da)."""
    k = korpus.kayit(kimlik)
    if k is None or k.raf.tur not in ("gundem", "uyumsuzluk"):
        raise DuzenlemeHatasi(f"açık kayıt bulunamadı: {kimlik} (G-NNNN ya da A-NNNN)")
    if not k.acik_mi:
        raise DuzenlemeHatasi(f"{kimlik} zaten kapalı ya da açık değil (durum: {k.alan('durum')})")
    neden = " ".join(str(neden or "").split())
    bugun, yazilacak = ortak.bugun(), {}
    karar_k = None
    if karar:
        karar_k = korpus.kayit(karar)
        if karar_k is None or karar_k.raf.tur != "karar":
            raise DuzenlemeHatasi(f"karar bulunamadı: {karar}")
    if k.raf.tur == "gundem":
        if bool(karar) == bool(sebep):
            raise DuzenlemeHatasi("tam biri verilir: --karar K-NNNN (kararla kapanış) ya da --sebep "
                                  f"{'|'.join(SEBEPLER)} --neden \"…\"")
        if sebep and (sebep not in SEBEPLER or not neden):
            raise DuzenlemeHatasi(f"--sebep şunlardan biri ve --neden dolu olmalı: {', '.join(SEBEPLER)}")
        sonuc = f"{KAPANDI_OK}{karar}" if karar else sebep
        ek = f"{bugun}: {sonuc}." + (f" {neden}" if neden else "")
    else:
        if not neden:
            raise DuzenlemeHatasi("uyumsuzluk kapanışı ister: --neden \"hükmü koruyan testin adı ya da yeni kararın kimliği\"")
        sonuc = f"{KAPANDI_OK}{karar}" if karar else "kod düzeltildi"
        ek = f"{bugun}: {sonuc}. {neden}"
    metin = _oku(repo, k)
    metin = ustbilgi.guncelle(metin, {"durum": "kapandi", "kapanis-sonucu": sonuc, "kapanis-tarihi": bugun})
    yazilacak[k.yol] = _kapanis_ekle(metin, ek)
    if karar_k is not None and k.raf.tur == "gundem" and k.alan("soru"):
        kt = _oku(repo, karar_k)
        diger = ustbilgi.liste(karar_k.alanlar.get("diger-sorular"))
        soru = " ".join(str(k.alan("soru")).split())
        if soru not in diger:
            yazilacak[karar_k.yol] = ustbilgi.guncelle(kt, {"diger-sorular": [*diger, soru]})
    return yazilacak


def _kapanis_ekle(metin, ek):
    satirlar = metin.split("\n")
    for i, s in enumerate(satirlar):
        if dil.katla(s.strip().lstrip("#").strip()) == "kapanis" and s.startswith("## "):
            satirlar[i + 1:i + 1] = [ek]
            return "\n".join(satirlar)
    return metin.rstrip("\n") + f"\n\n## Kapanış\n{ek}\n"


def test_bag(repo, korpus, hukum_ref, ifade, coz):
    """Hükme doğrulama (`k`) maddesi ekler: `ilgili: <madde>` + gövdede `test: <ifade>`. Test dosyasına dokunmaz.
    `coz(ref, ifade)` testi gerçekten çözmeli (("ok"|"kok-yok"|"hata", neden)); çözülmeyen test yazılmaz. Döner: (yol, yeni metin)."""
    k, m = _madde_coz(korpus, hukum_ref, "hüküm")
    if m["tur"] != "hukum":
        raise DuzenlemeHatasi(f"{hukum_ref} bir hüküm (m) değil: test bağı yalnız hükme eklenir")
    if not k.guncel_mi(m):
        raise DuzenlemeHatasi(f"{k.ref(m)} güncel değil ({m['durum']}); testi güncel hükme bağla")
    ifade = " ".join(str(ifade or "").strip().strip("`").split())
    if not ifade:
        raise DuzenlemeHatasi("--test yol::ad (ya da `karar: K-0007/m01`) ister")
    durum, neden = coz(k.ref(m), ifade)
    if durum == "hata":
        raise DuzenlemeHatasi(f"test çözülemedi, yazılmadı: {neden}")
    if durum == "kok-yok":
        raise DuzenlemeHatasi("test köklerini (`test-kokleri`) raflar.yaml ya da .beyin.yaml'a yazmadan test çözülemez")
    metin = _oku(repo, k)
    mevcut = [int(x["kimlik"][1:]) for x in k.maddeler if re.fullmatch(r"k\d{2,3}", x["kimlik"])]
    yeni = f"k{max(mevcut, default=0) + 1:02d}"
    for x in k.guncel_maddeler("dogrulama"):
        if m["kimlik"] in (k.ham_alan(x, "ilgili") or "") and f"test: {ifade}" in x["govde"]:
            raise DuzenlemeHatasi(f"zaten bağlı: {x['kimlik']} aynı testi yazıyor")
    blok = (f"\n## {yeni} - Test bağı {m['kimlik']}\n```yaml\ntur: k\ndurum: guncel\ntarih: {ortak.bugun()}\n"
            f"ilgili: {m['kimlik']}\n```\ntest: {ifade}\n")
    return k.yol, metin.rstrip("\n") + "\n" + blok


def yaz(repo, yazilacak):
    for yol, metin in yazilacak.items():
        atomik_yaz(os.path.join(repo, yol), metin)

