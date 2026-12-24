"""Ortak altyapı: vault kökü, ayar, güvenli yol, atomik yazma, dosya kilidi, zaman.

Bu modül hafif kalmalı: kancalar (hook) her mesajda içe aktarır.
"""
import fcntl
import json
import os
import re
import time
import unicodedata
import zlib
from datetime import date, datetime

SABIT_HARIC = ("sistem", "projects/_sablon", "finans/ham")
HARIC_DOSYALAR = ("CLAUDE.md", "etiketler.md")
VARSAYILAN_AYAR = {
    "haric_klasorler": ["finans/ham"],
    "kopru_alanlari": [],
    "butce": {"pano_beyin": 3500, "pano_proje": 2500, "pano_isci": 450, "pano_alt_ajan": 450},
    "bekci": {"red_baslangic": "2026-10-20T21:00:00+03:00"},
    "oto_ozet": {"model": "haiku", "en_az_mesaj": 3},
    "bakim": {"aralik_gun": 7, "uyari_gun": 14, "ilk_ay_sinirsiz": True, "haftalik_en_cok": 10,
              "olu_kural_gun": 30},          # A5: ölü kural kararı için en az bu kadar günlük kayıt
    "pano": {"kart_geride_esik": 15},                                   # H5: "Kart N commit geride" eşiği
    "kart": {"tur_esigi": 15, "tur_esigi_ogrenme": 8, "baglam_esigi": 150000, "en_az_tur": 3},   # oturum kartı B: Stop'ta "kartı tazele" eşikleri
    "kanca": {"sure": {"SessionStart": 6.0, "PreCompact": 2.0, "SubagentStart": 2.0, "SubagentStop": 3.0, "Stop": 3.0,
                       "SessionEnd": 3.0, "PreToolUse": 2.0, "PostToolUse": 2.0},   # I6: olay başına saniye
              "belge_kapisi": {"kip": "ret"}},        # belge kapısı kancası (yalnız damgalı repo): golge | ret | kapali
    "damga_gun": {"esitle": 1, "kontrol": 7, "indeks": 7, "oto-ozet": 30},                                        # E7: yazılmış damga bu kadar günden eskiyse uyarı
    "isci": {"baglam_tavani": 500000},                                  # G3: işçi panosundaki bağlam tavanı (token)
}
_TARIH = re.compile(r"\d{4}-\d{2}-\d{2}")
_PROJE = re.compile(r"[a-z0-9][a-z0-9-]*")


class BeyinHata(Exception):
    """Kullanıcıya tek satır olarak gösterilen hata ya da kural ihlali.

    `kod` makine içindir (`--json` hata çıktısı): `bulunamadi`, `gizli`, `yasak-yol`, `gecersiz-arguman`,
    belirtilmemişse `hata`. İş kartı komutlarının kodları README "İş kartı" bölümünde."""

    def __init__(self, mesaj="", kod="hata"):
        super().__init__(mesaj)
        self.kod = kod


def nfc(s):
    return s if s.isascii() else unicodedata.normalize("NFC", s)


def simdi():
    """Yerel saat. Testler `BEYIN_SIMDI=2026-10-12T15:30` ile sabitler."""
    sabit = os.environ.get("BEYIN_SIMDI")
    return datetime.fromisoformat(sabit) if sabit else datetime.now()


def bugun():
    return simdi().date().isoformat()


def tarih_dogrula(deger, alan="tarih"):
    try:
        if not _TARIH.fullmatch(deger or ""):
            raise ValueError
        date.fromisoformat(deger)
    except ValueError:
        raise BeyinHata(f"{alan} YYYY-AA-GG biçiminde olmalı: {deger!r}") from None
    return deger


def tarih_mi(deger):
    try:
        return bool(_TARIH.fullmatch(deger or "")) and bool(date.fromisoformat(deger))
    except ValueError:
        return False


_YORUM_SATIRI = re.compile(r"<!--.*?-->", re.S)


def yorum_sil(metin):
    """Kendi satırında başlayan HTML yorumlarını (tek ya da çok satırlı) siler; cümle içi yorum kalır (A9).
    Yorumdan sonra aynı satırda metin varsa o metin korunur. Pano ve `kontrol` karakter tavanı aynı kuralı kullanır."""
    kalan, icerde = [], False
    for s in metin.split("\n"):
        t = s.strip()
        if icerde:
            sonu = t.find("-->")
            if sonu < 0:
                continue
            icerde = False
            artik = t[sonu + 3:]
            if artik.strip():
                kalan.append(artik.lstrip())
            continue
        if t.startswith("<!--"):
            if "-->" not in t:
                icerde = True
                continue
            artik = _YORUM_SATIRI.sub("", t, count=1)
            if artik.strip():
                kalan.append(artik.strip())
            continue
        kalan.append(s)
    return "\n".join(kalan)


def vault_koku(kok):
    """Betiğin bulunduğu kök bir git bağlı worktree'siyse (`.git` bir dosya) ve ana çalışma ağacında da
    `sistem/beyin.py` varsa ana çalışma ağacı, yoksa `kok`. Böylece worktree'de çalışan kanca ve CLI vault
    kayıtlarını (defter, günlük, devir kartı) worktree ile birlikte silinecek kopyalara değil ana vault'a yazar.
    Yalnız dosya okur (git başlatmaz); kod okuması değişmez."""
    try:
        bag = os.path.join(kok, ".git")
        if not os.path.isfile(bag):
            return kok
        with open(bag, encoding="utf-8") as f:
            ilk = f.readline().strip()
        if not ilk.startswith("gitdir:"):
            return kok
        gitdir = os.path.join(kok, ilk[len("gitdir:"):].strip())
        with open(os.path.join(gitdir, "commondir"), encoding="utf-8") as f:
            ortak = os.path.realpath(os.path.join(gitdir, f.read().strip()))
        if os.path.basename(ortak) != ".git":
            return kok
        ana = os.path.dirname(ortak)
        return ana if os.path.isfile(os.path.join(ana, "sistem", "beyin.py")) else kok
    except (OSError, ValueError):
        return kok


class Vault:
    """Vault kökü ve ona bağlı dosya işlemleri."""

    def __init__(self, kok=None):
        kok = kok or os.environ.get("BEYIN_VAULT") or vault_koku(os.path.dirname(
            os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
        self.kok = os.path.realpath(kok)
        if not os.path.isdir(self.kok):
            raise BeyinHata(f"vault klasörü yok: {kok}")
        self.durum = os.path.join(self.kok, ".beyin")
        self._ayar = None
        self.ayar_hatasi = None

    # --- ayar -----------------------------------------------------------
    @property
    def ayar(self):
        if self._ayar is None:
            ayar = json.loads(json.dumps(VARSAYILAN_AYAR))
            try:
                with open(os.path.join(self.kok, "sistem", "ayar.json"), encoding="utf-8") as f:
                    okunan = json.load(f)
                if not isinstance(okunan, dict):
                    raise ValueError("en üstte nesne bekleniyor")
                for anahtar, deger in okunan.items():
                    if isinstance(deger, dict) and isinstance(ayar.get(anahtar), dict):
                        ayar[anahtar].update(deger)
                    else:
                        ayar[anahtar] = deger
            except FileNotFoundError:
                pass
            except (OSError, ValueError) as e:  # bozuk ayar aramayı durdurmaz; `kontrol` bildirir
                self.ayar_hatasi = f"sistem/ayar.json okunamadı: {e}"
            self._ayar = ayar
        return self._ayar

    def haric_klasorler(self):
        ek = self.ayar.get("haric_klasorler") or []
        return {nfc(str(k)).strip("/") for k in (*SABIT_HARIC, *ek) if str(k).strip("/")}

    # --- yollar ---------------------------------------------------------
    def mutlak(self, goreli):
        return os.path.join(self.kok, goreli)

    def coz(self, yol, yazma=False):
        """Yolu doğrular; (vault-göreli NFC yol, mutlak yol) döndürür.

        Vault dışına çıkan (.. ya da sembolik bağ ile) her yolu reddeder. `yazma`
        ise nokta ile başlayan parçalar ve `sistem/` de reddedilir.
        """
        if not yol or "\x00" in yol:
            raise BeyinHata("yol boş ya da geçersiz", "gecersiz-arguman")
        yol = nfc(yol)
        ham = yol if os.path.isabs(yol) else os.path.join(self.kok, yol)
        gercek = os.path.realpath(ham)
        if gercek != self.kok and not gercek.startswith(self.kok + os.sep):
            raise BeyinHata(f"yol vault dışına çıkıyor: {yol}", "yasak-yol")
        goreli = os.path.relpath(gercek, self.kok).replace(os.sep, "/")
        if goreli == ".":
            raise BeyinHata("yol bir dosya göstermeli", "gecersiz-arguman")
        if yazma:
            parcalar = goreli.split("/")
            if any(p.startswith(".") for p in parcalar) or parcalar[0] == "sistem":
                raise BeyinHata(f"bu yola yazılmaz: {goreli}", "yasak-yol")
        return goreli, gercek

    def proje_dogrula(self, proje):
        proje = (proje or "").strip()
        if not _PROJE.fullmatch(proje):
            raise BeyinHata(f"proje kimliği küçük harf, rakam ve tire olmalı: {proje!r}")
        if not os.path.isdir(os.path.join(self.kok, "projects", proje)):
            raise BeyinHata(f"proje klasörü yok: projects/{proje}/ (önce `projects/_sablon` kopyalanır)")
        return proje

    # --- dosya işlemleri ------------------------------------------------
    def oku(self, goreli):
        with open(self.mutlak(goreli), "rb") as f:
            return f.read()

    def atomik_yaz(self, goreli, veri):
        """Geçici dosyaya yazıp yerine koyar; yarım dosya hiç görünmez."""
        hedef = self.mutlak(goreli)
        os.makedirs(os.path.dirname(hedef), exist_ok=True)
        gecici = _gecici_ad(hedef)
        try:
            _yaz(gecici, veri)
            try:
                os.chmod(gecici, os.stat(hedef).st_mode & 0o7777)
            except FileNotFoundError:
                pass
            os.replace(gecici, hedef)
        finally:
            _sil(gecici)

    def yeni_dosya(self, goreli, veri):
        """Dosyayı yalnız yoksa oluşturur; varsa FileExistsError."""
        hedef = self.mutlak(goreli)
        os.makedirs(os.path.dirname(hedef), exist_ok=True)
        gecici = _gecici_ad(hedef)
        try:
            _yaz(gecici, veri)
            os.link(gecici, hedef)  # atomik: hedef varsa FileExistsError
        finally:
            _sil(gecici)

    def kilit(self, ad, bekle=15.0):
        """`ad` için süreçler arası dışlayıcı kilit (with ile kullanılır)."""
        return _Kilit(self, ad, bekle)


def _gecici_ad(hedef):
    klasor, ad = os.path.split(hedef)
    return os.path.join(klasor, f".{ad}.{os.getpid()}.{os.urandom(4).hex()}.tmp")


def _yaz(yol, veri):
    with open(yol, "wb") as f:
        f.write(veri)
        f.flush()
        os.fsync(f.fileno())


def _sil(yol):
    try:
        os.unlink(yol)
    except FileNotFoundError:
        pass


class _Kilit:
    """flock kilidi. Kilit dosyası kullanım sonunda silinir (`.beyin/kilit/` birikmesin). Silme güvenlidir çünkü
    kilidi alan taraf, açtığı dosyanın hâlâ yoldaki dosya olduğunu doğrular; silinmişse yeniden açıp yeniden dener."""

    def __init__(self, vault, ad, bekle):
        klasor = os.path.join(vault.durum, "kilit")
        os.makedirs(klasor, exist_ok=True)
        self.yol = os.path.join(klasor, f"{zlib.crc32(nfc(ad).encode()):08x}.lock")
        self.ad, self.bekle, self.fd = ad, bekle, None

    def __enter__(self):
        son = time.monotonic() + self.bekle
        while True:
            fd = os.open(self.yol, os.O_CREAT | os.O_RDWR, 0o644)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                os.close(fd)
                if time.monotonic() > son:
                    raise BeyinHata(f"kilit alınamadı (başka oturum yazıyor): {self.ad}") from None
                time.sleep(0.01)
                continue
            if _ayni_dosya(fd, self.yol):
                self.fd = fd
                return self
            os.close(fd)      # kilidi elinde tutan önceki sahip dosyayı silmiş: yenisini aç

    def __exit__(self, *_):
        try:
            os.unlink(self.yol)       # kilit hâlâ bizde: bekleyenler dosyanın silindiğini görüp yeniden açar
        except FileNotFoundError:
            pass
        fcntl.flock(self.fd, fcntl.LOCK_UN)
        os.close(self.fd)


def _ayni_dosya(fd, yol):
    try:
        return os.fstat(fd).st_ino == os.stat(yol).st_ino
    except FileNotFoundError:
        return False


def kilit_temizle(vault):
    """`.beyin/kilit/` altındaki boşta kilit dosyalarını siler (eski sürümden kalanlar); kilitli olana dokunmaz.
    Silinen dosya sayısını döndürür."""
    klasor = os.path.join(vault.durum, "kilit")
    try:
        adlar = os.listdir(klasor)
    except OSError:
        return 0
    silinen = 0
    for ad in adlar:
        if not ad.endswith(".lock"):
            continue
        yol = os.path.join(klasor, ad)
        try:
            fd = os.open(yol, os.O_RDWR | os.O_NOFOLLOW)
        except OSError:
            continue
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            if _ayni_dosya(fd, yol):
                os.unlink(yol)
                silinen += 1
        except (BlockingIOError, FileNotFoundError):
            pass
        finally:
            os.close(fd)
    return silinen
