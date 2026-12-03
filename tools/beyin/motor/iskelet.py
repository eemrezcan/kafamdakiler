"""`karar yeni`: yeni kayıt iskeleti. Doldurulacak her yerde `<<doldur>>` işareti durur; işaret silinene kadar kapı (Y2) kırmızıdır.

Numarayı ortak sayaç verir (`sayac.py`, N6): bütün çalışma ağaçları, yerel ve uzak dallar ve sayacın kendi son değeri dikkate
alınır; kayıt dosyası kilit altında oluşturulur, iki süreç aynı numarayı alamaz.
"""
import os
import re

from . import gitio, sayac
from .cekirdek_yolu import dil, madde as madde_modulu, ortak, ustbilgi
from .kayit import ISKELET

SONUCLAR = ("kabul", "ret", "ertelendi")


class YazimHatasi(Exception):
    pass


def slug(metin):
    s = re.sub(r"[^a-z0-9]+", "-", dil.katla(metin or "")).strip("-")[:50].strip("-")
    return s


def siradaki_no(repo, belge, raf):
    """Yalnız bilgi (sayaca yazmaz): raftaki ve HEAD'deki en büyük numaranın bir fazlası. Gerçek numarayı `sayac.numara_al` verir."""
    desen = re.compile(rf"^{re.escape(raf.onek)}-(\d{{4}})-")
    sayilar = {int(m.group(1)) for ad in _adlar(repo, belge, raf) if (m := desen.match(ad))}
    sayilar |= gitio.en_buyuk_numaralar(repo, f"{belge}/{raf.yol}", desen)
    return max(sayilar, default=0) + 1


def _adlar(repo, belge, raf):
    try:
        return os.listdir(os.path.join(repo, belge, raf.yol))
    except OSError:
        return []


def _madde(harf, no, tur, alanlar, metin=ISKELET):
    kimlik = f"{harf}{no:02d}"
    y = "\n".join(f"{k}: {ustbilgi.yaz_deger(v)}" if not str(v).startswith("<<") else f"{k}: {v}"
                  for k, v in {"tur": tur, "durum": "guncel", "tarih": ortak.bugun(), **alanlar}.items())
    return f"## {kimlik} - {ISKELET}\n```yaml\n{y}\n```\n{metin}"


def _karar_govdesi(sonuc):
    dogrulama = (f"{ISKELET}: `test: <yol ya da ad>`, `kırma denemesi: <YYYY-AA-GG> <komut>`, `testlenemez: <sebep>`, "
                 "`kodla gelecek` ya da `uyumsuz: A-NNNN` yazılır (tek biçim, işaret silinir).")
    gerekce = f"{ISKELET}: gerekçe; dayanak kullanici, olcum, kaynak ya da cikarim."
    if sonuc == "ret":
        return [_madde("r", 1, "r", {"dayanak": ISKELET, "yeniden-ac": ISKELET}, f"{ISKELET}: elenen seçeneğin somut sebebi."),
                _madde("g", 1, "g", {"dayanak": ISKELET}, gerekce),
                _madde("b", 1, "b", {}, f"{ISKELET}: seçilenin eksisi (ölçülebiliyorsa sayı ve tarih).")]
    if sonuc == "ertelendi":
        return [_madde("e", 1, "e", {"tetik": ISKELET}, f"{ISKELET}: ertelenen fikir."),
                _madde("g", 1, "g", {"dayanak": ISKELET}, gerekce)]
    return [_madde("m", 1, "m", {"karar-veren": ISKELET}, f"{ISKELET}: seçilen seçenek ve kapsamı."),
            _madde("g", 1, "g", {"dayanak": ISKELET}, gerekce),
            _madde("k", 1, "k", {"ilgili": "m01"}, dogrulama)]


def _kavramlar(deger):
    liste = madde_modulu.kavram_listesi(deger)
    return liste or [ISKELET]


def metin_uret(raf, kimlik, baslik, a):
    """(dosya metni): `a` argümanlar sözlüğü (soru, kavram, sonuc, sahip, tetik, ihlal, ihlal_turu, gorev)."""
    bugun, soru = ortak.bugun(), a.get("soru") or ISKELET
    ortak_alanlar = {"kimlik": kimlik, "baslik": baslik}
    if raf.tur == "karar":
        sonuc = a.get("sonuc") or "kabul"
        alanlar = {**ortak_alanlar, "tur": "karar", "soru": soru, "sonuc": sonuc, "kavramlar": _kavramlar(a.get("kavram")),
                   "diger-sorular": []}
        govde = f"# {kimlik} - {baslik}\n\n" + "\n\n".join(_karar_govdesi(sonuc))
    elif raf.tur == "gundem":
        alanlar = {**ortak_alanlar, "tur": "gundem", "soru": soru, "durum": "acik", "tarih": bugun,
                   "sahip": a.get("sahip") or (None if a.get("tetik") else ISKELET), "tetik": a.get("tetik"),
                   "kavramlar": _kavramlar(a.get("kavram"))}
        govde = f"# {kimlik} - {baslik}\n\n## Neden açık\n{ISKELET}: neye bağlı, neden şimdi karar verilemiyor.\n\n" \
                f"## Neyi engeller\n{ISKELET}: hangi işi engelliyor (\"hiçbir şey\" de bir cevap)."
    elif raf.tur == "uyumsuzluk":
        alanlar = {**ortak_alanlar, "tur": "uyumsuzluk", "ihlal": a.get("ihlal") or ISKELET,
                   "ihlal-turu": a.get("ihlal_turu") or ISKELET, "durum": "acik", "tarih": bugun,
                   "sahip": a.get("sahip") or (None if a.get("tetik") else ISKELET), "tetik": a.get("tetik"),
                   "kavramlar": _kavramlar(a.get("kavram"))}
        govde = f"# {kimlik} - {baslik}\n\n## Kanıt\n{ISKELET}: dosya, satır, koşturulabilir komut."
    elif raf.tur == "ders":
        alanlar = {**ortak_alanlar, "tur": "ders", "tarih": bugun, "kavramlar": _kavramlar(a.get("kavram"))}
        govde = (f"# {kimlik} - {baslik}\n\n## Ne oldu\n{ISKELET}: olay, tarih.\n\n## Bedel\n{ISKELET}: ne kaybettirdi.\n\n"
                 f"## Ne zaman → ne yap\n{ISKELET}: hangi durumda hangi adımlar.")
    elif raf.tur == "rehber":
        alanlar = {"baslik": baslik, "tur": "not", "soru": soru, "kavramlar": _kavramlar(a.get("kavram"))}
        govde = f"# {baslik}\n\n## {ISKELET}\nkavramlar: {ISKELET}\n{ISKELET}: bölüm metni."
    else:
        alanlar = {"baslik": baslik, "tur": "not", "gorev": a.get("gorev") or ISKELET, "durum": "acik"}
        govde = f"# {baslik}\n\n{ISKELET}: plan."
    return _yaz_ust(alanlar, govde)


def _yaz_ust(alanlar, govde):
    """`ustbilgi.olustur` iskelet işaretini tırnaklar; işaret düz yazılsın diye satırlar elle kurulur."""
    satirlar = []
    for k, v in alanlar.items():
        if v is None:
            continue
        if isinstance(v, list) and v and ISKELET in v:
            satirlar.append(f"{k}: [{ISKELET}]")
        elif isinstance(v, str) and v == ISKELET:
            satirlar.append(f"{k}: {ISKELET}")
        else:
            satirlar.extend(ustbilgi.yaz_satirlari(k, v))
    return "---\n" + "\n".join(satirlar) + "\n---\n\n" + govde + "\n"


def _olustur(repo, belge, raf, ad, baslik, a, kimlikler):
    """Kaydı oluşturan, numaralı kimlik alan ve (yol, kimlik) döndüren işlev (kilit altında çağrılır)."""
    def yap(no):
        kimlik = f"{raf.onek}-{no:04d}" if raf.onekli else None
        dosya = f"{kimlik}-{ad}.md" if raf.onekli else f"{ad}.md"
        yol = f"{belge}/{raf.yol}/{dosya}"
        mutlak = os.path.join(repo, yol)
        os.makedirs(os.path.dirname(mutlak), exist_ok=True)
        try:
            fd = os.open(mutlak, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o644)
        except FileExistsError:
            raise YazimHatasi(f"dosya zaten var, üstüne yazılmaz: {yol}") from None
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(metin_uret(raf, kimlik, baslik, a))
        kimlikler.append((yol, kimlik))
        return yol, kimlik
    return yap


def yeni(repo, belge, raflar, raf_adi, baslik, uyari=None, **a):
    """Yeni kayıt dosyası yazar; (yol, kimlik) döner. Var olan dosya ezilmez. Önekli rafta numarayı sayaç verir; sayaç
    uyarıları (ağ yok, çekilmemiş uzak dal) `uyari(metin)` ile bildirilir."""
    raf = raflar.rafs.get(raf_adi) or next(iter(raflar.tura_gore(raf_adi)), None)
    if raf is None:
        raise YazimHatasi(f"raf yok: {raf_adi} (raflar: {', '.join(raflar.rafs)})")
    baslik = " ".join((baslik or "").split())
    if not baslik:
        raise YazimHatasi("başlık boş olamaz: --baslik \"…\"")
    ad = slug(a.get("konu") or baslik)
    if not ad:
        raise YazimHatasi("başlıktan dosya adı çıkmadı: --konu <ad> ver")
    if raf.tur == "gundem" and not (a.get("sahip") or a.get("tetik")):
        raise YazimHatasi("gündem sahip ya da tetik ister: --sahip emre | --tetik YYYY-AA-GG")
    if raf.tur == "uyumsuzluk" and not (a.get("ihlal") and (a.get("sahip") or a.get("tetik"))):
        raise YazimHatasi("uyumsuzluk çiğnenen madde ve sahip ya da tetik ister: --ihlal K-0012/m01 --ihlal-turu "
                          "yazilmadi|yanlis-yazildi --sahip emre")
    if raf.tur == "plan" and not a.get("gorev"):
        raise YazimHatasi("plan bağlı görevi ister: --gorev <görev-adı>")
    if raf.tur == "karar" and (a.get("sonuc") or "kabul") not in SONUCLAR:
        raise YazimHatasi(f"--sonuc şunlardan biri olmalı: {', '.join(SONUCLAR)}")
    yap = _olustur(repo, belge, raf, ad, baslik, a, [])
    if not raf.onekli:
        return yap(None)
    uyarilar = []
    try:
        sonuc = sayac.numara_al(repo, belge, raf, yap, uyarilar)
    except sayac.SayacHatasi as e:
        raise YazimHatasi(str(e)) from None
    finally:
        for u in uyarilar:
            (uyari or (lambda m: None))(u)
    return sonuc
