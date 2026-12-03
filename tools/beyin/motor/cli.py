"""Komut satırı: `karar yeni | kapi | yerini-al | dusur | kapat | giris | yazim | precommit` (`beyin.py karar …` buraya açılır).

Çıkış kodu: 0 başarı, 1 kapı kırmızı ya da komut reddedildi, 2 hatalı kullanım, 124 `--sure` doldu. `--json` sonucu JSON verir.
`precommit` istisnadır: reddi 17 koduyla bildirir (Python'un hata kodu 1'den ayrılsın), kendi hatası ve süre aşımı 0'dır (commit açık kalır).
`yazim` (Claude kancası: yazılmak üzere olan içeriği stdin'den okur) ve `precommit` (git kancası: staged içerik) kopyadan
doğrudan çağrılır; beyin gerekmez.
`--repo` verilmezse içinde bulunulan git deposu (yoksa çalışma klasörü), `--belge` verilmezse `.beyin.yaml` ya da `docs`.
"""
import argparse
import json
import os
import signal
import sys

from . import depo, duzenle, giris, gitio, iskelet, kapi, kural_test, testbag, yazim

PRECOMMIT_RED = 17


def _ortak(varsayilan):
    """Genel bayraklar hem komuttan önce hem sonra verilebilir (`karar --json kapi`, `karar kapi --json`)."""
    o = argparse.ArgumentParser(add_help=False)
    s = argparse.SUPPRESS if varsayilan is None else None
    o.add_argument("--repo", default=s, help="repo kökü (varsayılan: içinde bulunulan git deposu)")
    o.add_argument("--belge", default=s, help="belge klasörü (varsayılan: .beyin.yaml `belge:` ya da docs)")
    o.add_argument("--json", action="store_true", default=argparse.SUPPRESS if s else False)
    o.add_argument("--sure", type=float, default=s, help="süre sınırı (sn): dolunca süreç 124 koduyla çıkar")
    return o


def _ayristirici():
    p = argparse.ArgumentParser(prog="beyin karar", description="Tam set belge kapısı ve kayıt komutları",
                                parents=[_ortak(1)])
    alt = p.add_subparsers(dest="komut", required=True)
    ort = _ortak(None)
    k = alt.add_parser("yeni", parents=[ort], help="yeni kayıt iskeleti: yeni <raf ya da tür> --baslik …")
    k.add_argument("raf")
    k.add_argument("--baslik", required=True)
    k.add_argument("--soru")
    k.add_argument("--kavram", help="virgülle: a, b")
    k.add_argument("--sonuc", help="karar: kabul | ret | ertelendi")
    k.add_argument("--konu", help="dosya adı konusu (varsayılan başlıktan)")
    k.add_argument("--sahip")
    k.add_argument("--tetik")
    k.add_argument("--ihlal", help="uyumsuzluk: çiğnenen madde K-0012/m01")
    k.add_argument("--ihlal-turu", dest="ihlal_turu", help="yazilmadi | yanlis-yazildi")
    k.add_argument("--gorev", help="plan: bağlı görev adı")
    k = alt.add_parser("kapi", parents=[ort], help="belge kapısı (ilk satır: N dosya, M kural tarandı)")
    k.add_argument("--taban", default="HEAD", help="karşılaştırma commit'i (varsayılan HEAD)")
    k.add_argument("--taban-yok", action="store_true", help="taban karşılaştırmasını atla")
    k.add_argument("--sadece-ret", action="store_true", help="uyarıları gösterme")
    k.add_argument("--indeks", action="store_true", help="çalışma ağacını değil git indeksini (staged) yargıla")
    k.add_argument("--agac", metavar="REV", help="bir commit'in ağacını yargıla (taban: REV^); atlanan commit saptaması")
    k.add_argument("--ozet", action="store_true", help="kısa çıktı: doğrulama sayımı (bağlı, kırma denemesi, testlenemez, "
                                                       "uyumsuz, kodla gelecek, muaf, eksik) ve kural başına ret")
    k.add_argument("--mesaj", metavar="DOSYA", help="commit mesajı dosyası: `kodla gelecek` denetimi mesajdaki kimliği de sayar "
                                                    "(commit-msg kancası); --indeks ile")
    k = alt.add_parser("yazim", parents=[ort], help="yazılmak üzere olan içeriği (stdin) yargıla: yazim --yol docs/…")
    k.add_argument("--yol", required=True, help="dosya yolu (repo köküne göre)")
    k.add_argument("--taban", default="HEAD")
    k = alt.add_parser("precommit", parents=[ort], help="git pre-commit: staged içeriği yargıla (belge değişmediyse hemen çıkar)")
    k.add_argument("--mesaj", metavar="DOSYA", help="commit mesajı dosyası (commit-msg kancasından): `kodla gelecek` denetimi")
    k = alt.add_parser("test-bag", parents=[ort], help="test-bag K-0007/m01 --test yol::ad: hükmün doğrulamasına (k maddesi, "
                                                       "`ilgili:`) testi yazar; test dosyasına dokunmaz")
    k.add_argument("hukum")
    k.add_argument("--test", required=True, help="yol::ad (ya da `karar: K-0007/m01` etiket ifadesi)")
    k = alt.add_parser("yerini-al", parents=[ort], help="yerini-al <eski madde> <yeni madde>")
    k.add_argument("eski")
    k.add_argument("yeni")
    k = alt.add_parser("dusur", parents=[ort], help="dusur <madde> --sebep …")
    k.add_argument("madde")
    k.add_argument("--sebep", required=True)
    k = alt.add_parser("kapat", parents=[ort], help="kapat <G-NNNN | A-NNNN> [--karar K-NNNN] [--sebep S] [--neden …]")
    k.add_argument("kimlik")
    k.add_argument("--karar")
    k.add_argument("--sebep")
    k.add_argument("--neden")
    k = alt.add_parser("giris", parents=[ort], help="giris.md üretir (--yaz: dosyaya yazar, --denetle: araçla aynı mı)")
    k.add_argument("--yaz", action="store_true")
    k.add_argument("--denetle", action="store_true")
    return p


def _repo(a):
    if a.repo:
        return os.path.abspath(a.repo)
    return gitio.repo_koku(os.getcwd()) or os.getcwd()


def _cikti(a, veri, satirlar, kod=0):
    print(json.dumps(veri, ensure_ascii=False) if a.json else "\n".join(satirlar))
    return kod


def _yukle(repo, a):
    belge = a.belge or depo.belge_koku(repo)
    k = depo.yukle(depo.DiskKaynak(repo), belge)
    if k.raflar is None:
        raise duzenle.DuzenlemeHatasi(f"{belge}/raflar.yaml yok: belge klasörü kurulmamış")
    return belge, k


def _kod_anma(repo, belge, mesaj_dosyasi=None):
    """Commit'e girecek kodun (ve verilmişse mesajın) andığı kimlikler; okunamazsa None (denetim atlanır)."""
    eklenen = gitio.indeks_eklenen_kod(repo, belge)
    if eklenen is None:
        return None
    metin = eklenen
    if mesaj_dosyasi:
        try:
            with open(mesaj_dosyasi, encoding="utf-8", errors="replace") as f:
                metin += "\n" + f.read()
        except OSError:
            pass
    return set(testbag.kimlikler(metin))      # `K-0007/m01` yalnız o hükmü, çıplak `K-0007` kaydın bütün hükümlerini anar


def _kapi(a, repo):
    if a.agac:
        belge = a.belge or depo.taban_belge_koku(repo, a.agac)
        h, ad = kapi.hal_kur(repo, belge, f"{a.agac}^", kaynak=depo.GitKaynak(repo, a.agac))
        s = kapi.calistir_hal(h, ad)
    elif a.indeks:
        kaynak = depo.IndeksKaynak(repo)
        belge = a.belge or depo.belge_metinden(kaynak.ayar_metni())
        h, ad = kapi.hal_kur(repo, belge, None if a.taban_yok else a.taban, kaynak=kaynak)
        h.kod_anma = _kod_anma(repo, belge, a.mesaj)
        s = kapi.calistir_hal(h, ad)
    else:
        s = kapi.calistir(repo, a.belge, None if a.taban_yok else a.taban)
    satirlar = s.ozet_satirlari() if a.ozet else s.satirlar(uyari_goster=not a.sadece_ret)
    veri = {"basarili": s.basarili, "dosya": s.dosya, "kural": s.kural, "muaf": s.muaf, "taban": s.taban,
            "atlanan": s.atlanan, "dogrulama": s.dogrulama, "bulgular": [b.sozluk() for b in s.bulgular]}
    return _cikti(a, veri, satirlar, 0 if s.basarili else 1)


def _yeni(a, repo):
    belge, k = _yukle(repo, a)
    yol, kimlik = iskelet.yeni(repo, belge, k.raflar, a.raf, a.baslik, soru=a.soru, kavram=a.kavram, sonuc=a.sonuc,
                               konu=a.konu, sahip=a.sahip, tetik=a.tetik, ihlal=a.ihlal, ihlal_turu=a.ihlal_turu,
                               gorev=a.gorev, uyari=lambda m: print(f"uyarı: {m}", file=sys.stderr))
    return _cikti(a, {"yol": yol, "kimlik": kimlik},
                  [f"yazıldı: {yol}", "doldurulacak: `<<doldur>>` işaretleri silinene kadar kapı (Y2) kırmızıdır"])


def _yazimli(a, repo, islem):
    belge, k = _yukle(repo, a)
    sonuc = islem(k)
    yazilacak = sonuc if isinstance(sonuc, dict) else {sonuc[0]: sonuc[1]}
    duzenle.yaz(repo, yazilacak)
    return _cikti(a, {"yazilan": sorted(yazilacak)}, [f"yazıldı: {y}" for y in sorted(yazilacak)])


def _test_bag(a, repo):
    belge, k = _yukle(repo, a)
    h, _ = kapi.hal_kur(repo, belge, None)

    def coz(ref, ifade):
        return kural_test.test_coz(h, ref, ifade)
    yol, metin = duzenle.test_bag(repo, k, a.hukum, a.test, coz)
    duzenle.yaz(repo, {yol: metin})
    return _cikti(a, {"yazilan": [yol]}, [f"yazıldı: {yol}", "test dosyasına dokunulmadı: etiket (`karar: …`) testin yanına elle konur"])


def _giris(a, repo):
    belge, k = _yukle(repo, a)
    metin = giris.uret(k)
    yol = f"{belge}/giris.md"
    if a.yaz:
        duzenle.atomik_yaz(os.path.join(repo, yol), metin)
        return _cikti(a, {"yazilan": [yol]}, [f"yazıldı: {yol}"])
    if a.denetle:
        guncel = (k.kok_metin("giris.md") == metin)
        return _cikti(a, {"guncel": guncel}, ["giris.md güncel" if guncel else f"giris.md eskimiş: `beyin karar giris --yaz`"],
                      0 if guncel else 1)
    return _cikti(a, {"metin": metin}, [metin.rstrip("\n")])


def _yazim(a, repo):
    icerik = sys.stdin.buffer.read()
    s = yazim.denetle(repo, a.yol, icerik, belge=a.belge, taban=a.taban)
    print(json.dumps(s, ensure_ascii=False))
    return 1 if s["sonuc"] == "ret" else 0


def _precommit(a, repo):
    """Staged içeriği yargılar; belge klasörüne ve `.beyin.yaml`a dokunmayan commit'te hemen 0. Belge sistemi hiç kurulmamışsa
    (indekste de HEAD'de de `raflar.yaml` yok) geçer: damga yalnız başına commit'i durdurmaz."""
    degisen = gitio.degisen_yollar_indeks(repo)
    if degisen is None:
        print("uyarı: git indeksi okunamadı, belge kapısı atlandı", file=sys.stderr)
        return 0
    kaynak = depo.IndeksKaynak(repo)
    belge = a.belge or depo.belge_metinden(kaynak.ayar_metni())
    belgeler = {belge, depo.taban_belge_koku(repo, "HEAD") if gitio.commit_coz(repo, "HEAD") else belge}
    belge_degisti = any(y == depo.AYAR_DOSYASI or any(y.startswith(b + "/") for b in belgeler) for y in degisen)
    anma = _kod_anma(repo, belge, a.mesaj)
    if not belge_degisti and not anma:
        return 0
    h, taban_adi = kapi.hal_kur(repo, belge, "HEAD" if belge_degisti else None, kaynak=kaynak)
    h.kod_anma = anma
    if h.k.raflar is None and h.t is None:
        return 0
    if belge_degisti:
        s = kapi.calistir_hal(h, taban_adi)
    else:
        s = kapi.Sonuc(dosya=len(h.k.dosya_yollari), kural=1, taban=taban_adi)      # yalnız kod: yalnız `kodla gelecek` denetimi
        s.bulgular = kural_test.kod_anma_denetimi(h)
    satirlar = s.satirlar(uyari_goster=False)
    if a.json:
        print(json.dumps({"basarili": s.basarili, "ret": [b.sozluk() for b in s.ret]}, ensure_ascii=False))
    elif not s.basarili:
        goruldu, care = set(), []
        for b in s.ret:
            if b.kural not in goruldu and yazim.CARE.get(b.kural):
                goruldu.add(b.kural)
                care.append(f"Çare {b.kural}: {yazim.CARE[b.kural]}")
        print("Belge kapısı: commit reddedildi (staged içerik).\n" + "\n".join(satirlar[:40]) + "\n" + "\n".join(care),
              file=sys.stderr)
    return 0 if s.basarili else PRECOMMIT_RED


def _sure_koy(sn, kod=124):
    if sn and sn > 0:
        def doldu(*_):
            if kod == 0:
                print("uyarı: belge kapısı süre sınırına takıldı, atlandı (commit açık)", file=sys.stderr)
            os._exit(kod)
        signal.signal(signal.SIGALRM, doldu)
        signal.setitimer(signal.ITIMER_REAL, sn)


def main(argv=None):
    a = _ayristirici().parse_args(argv)
    _sure_koy(a.sure, 0 if a.komut == "precommit" else 124)
    repo = _repo(a)
    if a.komut == "precommit":
        try:
            return _precommit(a, repo)
        except Exception as e:  # noqa: BLE001 - açık kalma: kapının kendi hatası commit'i durdurmaz
            print(f"uyarı: belge kapısı çalışamadı, atlandı ({type(e).__name__}: {e})", file=sys.stderr)
            return 0
    try:
        if a.komut == "kapi":
            return _kapi(a, repo)
        if a.komut == "yazim":
            return _yazim(a, repo)
        if a.komut == "yeni":
            return _yeni(a, repo)
        if a.komut == "giris":
            return _giris(a, repo)
        if a.komut == "test-bag":
            return _test_bag(a, repo)
        if a.komut == "yerini-al":
            return _yazimli(a, repo, lambda k: duzenle.yerini_al(repo, k, a.eski, a.yeni))
        if a.komut == "dusur":
            return _yazimli(a, repo, lambda k: duzenle.dusur(repo, k, a.madde, a.sebep))
        return _yazimli(a, repo, lambda k: duzenle.kapat(repo, k, a.kimlik, a.karar, a.sebep, a.neden))
    except (duzenle.DuzenlemeHatasi, iskelet.YazimHatasi) as e:
        if a.json:
            print(json.dumps({"hata": {"kod": "reddedildi", "mesaj": str(e)}}, ensure_ascii=False))
        print(f"hata: {e}", file=sys.stderr)
        return 1

