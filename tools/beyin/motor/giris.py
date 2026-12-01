"""`giris.md` üretimi (G1): belge klasörünün giriş sayfası araçla yazılır, elle düzenlenmez; kapı araç çıktısıyla birebir aynı
olmasını ister.

Metin yalnız belge dosyalarına (raflar.yaml ve kayıtlar) bağlıdır: tarih, saat ve commit yoktur; aynı belge aynı baytı verir.
"""
from .bulgu import Bulgu

KOMUT = "beyin karar"
ACIK_SINIRI = 20    # açık iş bundan çoksa en küçük numaralı ACIK_SINIRI kayıt listelenir, gerisi sayı olur (boyut sınırı N1: giriş her kayıtla büyümesin)
TUR_ADLARI = {"karar": "karar", "gundem": "gündem", "uyumsuzluk": "uyumsuzluk", "ders": "ders", "rehber": "rehber",
              "plan": "plan"}
KOMUTLAR = (
    ("karar yeni <raf> --baslik …", "yeni kayıt iskeleti yazar (numarayı araç verir)"),
    ("karar kapi [--taban REV]", "belge kapısı: bütün kurallar (ilk satır: N dosya, M kural tarandı)"),
    ("karar yerini-al <eski> <yeni>", "kararın bir maddesi başka maddeyle yer değiştirir"),
    ("karar dusur <madde> --sebep …", "maddeyi sebebiyle düşürür"),
    ("karar kapat <G-ya da A-NNNN> …", "açık gündemi ya da uyumsuzluğu kapatır"),
    ("karar giris [--yaz]", "bu sayfayı üretir"),
)


def _hucre(s):
    return " ".join(str(s).split()).replace("|", "\\|")


def _baglanti(k):
    return f"[{_hucre(k.alan('baslik') or k.ad_kimligi or k.yol)}]({k.yol.split('/', 1)[1]})"


def uret(k):
    """Korpus → giris.md metni (son satır sonu dahil)."""
    belge = k.belge.rsplit("/", 1)[-1]
    s = [f"# {belge} - giriş", "",
         f"Bu dosya üretilir, elle düzenlenmez: `{KOMUT} giris --yaz`. Kayıtlar değişince yeniden üretilir; "
         "kapı (G1) eskimiş halini reddeder.", "", "## Raflar", "",
         "| raf | yol | tür | indeks | kayıt |", "|---|---|---|---|---|"]
    for ad, r in sorted(k.raflar.rafs.items()):
        kayitlar = [x for x in k.kayitlar.values() if x.raf is r]
        acik = sum(1 for x in kayitlar if x.acik_mi)
        sayi = f"{len(kayitlar)} (açık {acik})" if r.tur in ("gundem", "uyumsuzluk") else str(len(kayitlar))
        s.append(f"| {_hucre(ad)} | {r.yol}/ | {TUR_ADLARI[r.tur]} | {'evet' if r.indeks else 'hayır'} | {sayi} |")
    s += ["", "## Açık işler", ""]
    acik = [x for t in ("gundem", "uyumsuzluk") for x in k.turu(t) if x.acik_mi]
    if not acik:
        s.append("Açık iş yok.")
    sirali = sorted(acik, key=lambda x: x.ad_kimligi or x.yol)
    for x in sirali[:ACIK_SINIRI]:
        ek = x.alan("soru") if x.raf.tur == "gundem" else f"ihlal {x.alan('ihlal')}"
        s.append(f"- {x.ad_kimligi} · {_baglanti(x)} · {_hucre(ek or '')} · "
                 f"{_hucre(x.alan('sahip') or x.alan('tetik') or 'sahipsiz')}")
    if len(sirali) > ACIK_SINIRI:
        yollar = ", ".join(f"`{y}/`" for y in sorted({x.raf.yol for x in sirali[ACIK_SINIRI:]}))
        s.append(f"- … ve {len(sirali) - ACIK_SINIRI} açık kayıt daha ({yollar} klasöründe, hepsi `beyin ara` ile bulunur)")
    s += ["", "## Rehber", ""]
    rehber = k.turu("rehber")
    if not rehber:
        s.append("Henüz rehber yok.")
    for x in rehber:
        s.append(f"- {_baglanti(x)} · {_hucre(x.alan('soru') or '')}")
    planlar = k.turu("plan")
    if planlar:
        s += ["", "## Planlar", ""]
        s += [f"- {_baglanti(x)} · görev {x.alan('gorev')} · {x.alan('durum')}" for x in planlar]
    s += ["", "## Komutlar", "", "| komut | ne yapar |", "|---|---|"]
    s += [f"| `{KOMUT.split()[0]} {c}` | {a} |" for c, a in KOMUTLAR]
    return "\n".join(s) + "\n"


def g1(h):
    """G1: giris.md araçla birebir aynı."""
    yol = f"{h.k.belge}/giris.md"
    simdiki = h.k.kok_metin("giris.md")
    if simdiki is None:
        return [Bulgu("G1", yol, 1, f"giris.md yok: `{KOMUT} giris --yaz` üretir")]
    if simdiki != uret(h.k):
        return [Bulgu("G1", yol, 1, f"giris.md eskimiş ya da elle düzenlenmiş: `{KOMUT} giris --yaz` yeniden üretir")]
    return []
