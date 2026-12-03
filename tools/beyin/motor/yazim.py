"""Yazım kapısı (Claude kancası, K-0197/m02): bir dosyaya YAZILMAK ÜZERE olan içerik, yazılmadan önce yargılanır.

Kural sırası: yazarken yalnız yapısal kurallar koşar (yanlış raf ve ad, biçim, boyut, donmuş metin, aynı numara, `raflar.yaml`
ve `muaf.yaml` tutarlılığı); tamlık kuralları (gerekçe, doğrulama, bedel, atıf, zincir, giriş) commit'te koşar, çünkü bir kaydı
yazarken eksik gerekçe ya da henüz yazılmamış başka kayıt doğal bir ara durumdur. İskelet işareti (`<<doldur>>`) taşıyan kayıtta
alan denetimi (Y2) de bekler.

Yalnız YENİ bulgu reddedilir: yazımdan önceki durumda zaten olan bir bulgu (eski bir dosyadaki bozukluk) başka bir düzeltmeyi
durdurmaz. Bulgu anahtarı (kural, madde, ileti); boyut iletisindeki sayı anahtara girmez.

Bu modül yalnız hesaplar: dosyaya yazmaz, ağ kullanmaz.
"""
import os
import re
import time

from . import depo, kapi, kural_boyut, kural_degisim, kural_yapi, muaf
from .bulgu import RET, Bulgu
from .kayit import ISKELET

YAPISAL = (("Y1", kural_yapi.y1), ("Y2", kural_yapi.y2), ("Y4", kural_yapi.y4_dosya), ("Y5", kural_yapi.y5),
           ("Y8", kural_yapi.y8))
CARE = {
    "Y1": "Dosyayı rafın biçimine getir (kararlar K-NNNN-konu.md, rehber konu.md) ya da yeni bir raf için `raflar.yaml`a giriş "
          "aç. Numarayı elle uydurma: `beyin karar yeni <raf> --baslik …` sayaçtan numara verir.",
    "Y2": "Üst bilgideki zorunlu alanı ve türünü tamamla; yeni kaydı elle kurmak yerine `beyin karar yeni` iskeleti kullan.",
    "Y4": "Aynı madde kimliğini ikinci kez yazma; maddeyi yeniden numarala. Tabandaki madde silinemez, `beyin karar yerini-al` "
          "ya da `dusur` ile işaretlenir.",
    "Y5": "Numara başka bir dosyada kullanılıyor. `beyin karar yeni <raf> --baslik …` komutuyla sayaçtan numara al; var olan "
          "kaydı çoğaltma.",
    "Y8": "Dosya UTF-8, LF satır sonlu ve beynin ayrıştırıcısının okuyacağı biçimde olmalı (BOM yok, üst bilgi ve madde "
          "bloğu kapalı).",
    "Y9": "`raflar.yaml` tutarlı olmalı: rafların yolu, türü ve öneki biri öbürüyle çakışmaz; hatayı düzeltip yaz.",
    "D1": "Kabul edilen madde metni donuk. Düzeltme için yeni madde ya da yeni kayıt aç ve `beyin karar yerini-al <eski> "
          "<yeni>` kullan; doğrulama (k) maddesi ve `bilinmiyor` alanını kaynağıyla doldurmak serbesttir.",
    "B1": "Atıf gerçek bir kayda ve maddeye çıkmalı: kimliği ve madde numarasını kontrol et ya da hedef kaydı önce yaz.",
    "T1": "Hükümde gerekçe (`g`) ve dayanak (kullanici, olcum, kaynak, cikarim) yaz; bulunamıyorsa `bilinmiyor (arandı, YYYY-AA-GG)`.",
    "T3": "Ret ve erteleme maddesine `yeniden-ac` koşulu ya da `tetik` yaz; kapsam dışı için sahip ekle.",
    "T5": "Güncel kayıtta hüküm (ya da ret sonucunda ret maddesi) bulunmalı.",
    "N2": "Güncel hükmün doğrulamasını yaz: `test: yol::ad` (dosya ve test gerçek olmalı) ya da `test: karar: K-NNNN/mNN`, "
          "`kırma denemesi:`, `testlenemez:`, `kodla gelecek` ya da `uyumsuz: A-NNNN`. `beyin karar test-bag <hüküm> --test yol::ad` yazar.",
    "B3": "Test etiketi (`karar: K-NNNN/mNN`, `@pytest.mark.karar`, `Trait(\"Karar\", …)`, `[K-…]`) var olan, güncel bir hükmü ve "
          "gerçek bir testi göstermeli; kopuk etiketi teste bağla ya da sil, yerini almış hükmün testini yeni hükme bağla.",
    "N4": "Rehberde `soru` ve `kavramlar`, her bölümde `kavramlar:` satırı olmalı.",
    "N5": "Reddedilen ya da erteleneni seçmenin bedelini (`b` maddesi) yaz; ölçülebiliyorsa sayı ve tarihle.",
    "A1": "Açık kayıt `sahip` ya da `tetik` taşımalı.",
    "A3": "Uyumsuzluk çiğnenen maddeyi göstermeli (`ihlal: K-0012/m01`).",
    "A5": "Açık kayıt silinmez; `beyin karar kapat <kimlik>` ile kapanış yazılır.",
    "D2": "`yerini-alan` gerçek ve döngüsüz bir zincire çıkmalı; `beyin karar yerini-al` kullan.",
    "D3": "Düşürülen maddenin sebebi yazılmalı: `beyin karar dusur <madde> --sebep …`.",
    "P1": "Bağlı görevi biten plan silinmeden ya da görev yeniden açılmadan yeni plan açılmaz: önce planı hasat edip sil.",
    "P2": "Silinen planın adı yeniden verilmez; başka bir ad seç.",
    "K1": "`raflar.yaml` kuralı gevşetiyor: tabanda olmayan yeni bir güncel hükmü `kural-degisiklikleri`ne ekle.",
    "G1": "`giris.md` araçla üretilir: `beyin karar giris --yaz`.",
    "N1": "Dosya ya da bölüm sınırı aşıldı: böl ya da kısalt (sınırlar `raflar.yaml` `sinirlar`ında).",
    "N3": "Muaf listesi yalnız kısalır: eksik kayda yazılır, yeni giriş eklenmez.",
}


ONCELIK = ("Y8", "Y1", "Y9", "Y5", "Y4", "D1", "N1", "N3", "Y2")      # ret iletisinde önce kök neden (biçim bozukken alan hataları gürültüdür)


def _anahtar(b):
    mesaj = re.sub(r"\d+ karakter", "N karakter", b.mesaj) if b.kural == "N1" else b.mesaj
    return (b.kural, b.yol, b.madde or "", mesaj)


def _bulgular(repo, belge, kaynak, yol, taban, bugun, hatalar):
    """Bu dosya için yazım kuralları; kural çökerse `hatalar`a yazılır (yazım engellenmez)."""
    h, _ = kapi.hal_kur(repo, belge, taban, bugun, kaynak=kaynak)
    ad = yol[len(belge) + 1:] if yol.startswith(belge + "/") else yol
    if ad == "raflar.yaml":
        return list(kural_yapi.y9(h))
    if h.k.raflar is None:
        return []                                  # raf kaydı yok: bu belge sistemi henüz kurulmamış, denetlenecek raf yok
    kurallar = list(YAPISAL)
    if ad == muaf.DOSYA:
        kurallar = [("N3", muaf.n3)]
    out = []
    d1, y4_taban = kural_degisim.d1_y4(h)
    for kod, fn in kurallar:
        try:
            out.extend(fn(h))
        except Exception as e:                    # noqa: BLE001
            hatalar.append(f"{kod}: {type(e).__name__}: {e}")
    if ad != muaf.DOSYA:
        out.extend(d1)
        out.extend(y4_taban)
        try:
            out.extend(_boyut(h, yol))
        except Exception as e:                    # noqa: BLE001
            hatalar.append(f"N1: {type(e).__name__}: {e}")
    return out


def _boyut(h, yol):
    """N1'in yalnız bu dosyaya ait RET sınırları (uyarı yazımı engellemez; plan bekleme günü git sorar, burada yok)."""
    k = h.k.kayitlar.get(yol)
    s = h.k.raflar.sinirlar
    if k is None:
        return []
    if k.raf.tur == "rehber":
        out = [kural_boyut._sinir(k.yol, k.ad_kimligi, len(k.metin), "rehber", s["rehber"])]
        from .cekirdek_yolu import madde as madde_modulu
        for baslik, metin, no, _, _ in madde_modulu.bolumler(k.govde)[1]:
            out.append(kural_boyut._sinir(k.yol, k.ad_kimligi, len(baslik) + len(metin), "rehber-bolum", s["rehber-bolum"],
                                          k.ofset + no, f"bölüm «{baslik}»"))
    elif k.raf.tur == "plan":
        out = [kural_boyut._sinir(k.yol, k.ad_kimligi, len(k.metin), "plan", s["plan"])]
    else:
        out = []
    return [b for b in out if b and b.seviye == RET]


def denetle(repo, yol, icerik, belge=None, taban="HEAD", bugun=None):
    """`yol` (repo köküne göre) dosyasına `icerik` (bayt) yazılırsa ne olur: {sonuc, bulgular, hatalar, ms}.

    sonuc: `gecti` (denetlenecek bir şey yok ya da yeni bulgu yok) | `ret` (yazım yeni bir yapısal ret bulgusu doğuruyor).
    Denetlenmeyen: belge klasörü dışı, belge klasöründe belge uzantısı olmayan, `giris.md` (araç üretir, commit'te G1)."""
    t0 = time.monotonic()
    repo = os.path.abspath(repo)
    belge = belge or depo.belge_koku(repo)
    sonuc = {"sonuc": "gecti", "bulgular": [], "hatalar": [], "denetlenen": False}

    def bitir():
        sonuc["ms"] = round((time.monotonic() - t0) * 1000, 1)
        return sonuc
    yol = yol.replace(os.sep, "/")
    while yol.startswith("./"):
        yol = yol[2:]
    ad = yol[len(belge) + 1:] if yol.startswith(belge + "/") else None
    if ad is None or not yol.endswith(depo.UZANTILAR) or any(p.startswith(".") for p in yol.split("/")) or ad == "giris.md":
        return bitir()
    sonuc["denetlenen"] = True
    ust = depo.UstKaynak(depo.DiskKaynak(repo), {yol: icerik})
    sonra = [b for b in _bulgular(repo, belge, ust, yol, taban, bugun, sonuc["hatalar"]) if b.yol == yol and b.seviye == RET]
    if ad != "raflar.yaml" and ISKELET in icerik.decode("utf-8", "replace"):
        sonra = [b for b in sonra if b.kural != "Y2"]      # iskelet doldurulurken alan eksiği doğal ara durumdur
    if not sonra:
        return bitir()
    once = {_anahtar(b) for b in _bulgular(repo, belge, depo.DiskKaynak(repo), yol, taban, bugun, [])
            if b.yol == yol and b.seviye == RET}
    yeni = sorted((b for b in sonra if _anahtar(b) not in once),
                  key=lambda b: (ONCELIK.index(b.kural) if b.kural in ONCELIK else len(ONCELIK), b.satir))
    if yeni:
        sonuc["sonuc"] = "ret"
        sonuc["bulgular"] = [{**b.sozluk(), "care": CARE.get(b.kural, "")} for b in yeni]
    return bitir()
