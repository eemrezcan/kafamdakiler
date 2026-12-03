"""Numara sayacı (N6, tasarım kararı 10): repodaki TEK yerel sayaç numarayı verir.

Sayaç ortak git klasöründedir (`git rev-parse --git-common-dir`): aynı reponun bütün oturumları ve çalışma ağaçları (worktree)
tek dosyayı kullanır. Numara vermeden önce şunlara bakılır ve en büyüğünün bir fazlası verilir:
  - sayacın kendi son değeri (silinen kaydın numarası yeniden verilmez),
  - bütün çalışma ağaçlarındaki raf klasörleri (henüz commit edilmemiş kayıtlar dahil),
  - bütün yerel dallar ve çekilmiş uzak dallar (`refs/heads`, `refs/remotes`),
  - uzak dallar: yalnız `git ls-remote` (ağ) ile ucu sorulur; ucu yerelde olan dalın ağacına bakılır, olmayanın numarasına
    bakılamaz ve bu söylenir (`git fetch` önerilir). Ağ yoksa uyarılır ve sürülür; sayaç ağ istemez (karar 10 B reddedildi).

Kilit `fcntl.flock`tur; kayıt dosyasını kilit altında oluşturmak çağıranın işidir (`numara_al(..., olustur)`): iki süreç aynı numarayı
alamaz. Git yoksa (depo değil) sayaç yok: çalışma klasöründeki en büyük numara + 1 ve dosya `O_EXCL` ile oluşturulur.
"""
import fcntl
import json
import os
import re
import subprocess
import time

from . import gitio

KILIT_DOSYASI = "beyin-sayac.kilit"
SAYAC_DOSYASI = "beyin-sayac.json"
UZAK_ZAMAN = 4
KILIT_BEKLEME = 15.0
EN_COK_DAL = 400


class SayacHatasi(Exception):
    pass


def ortak_git_dizini(repo):
    """Ortak git klasörü (mutlak) ya da None (git deposu değil)."""
    kod, cikti = gitio.calistir(repo, "rev-parse", "--git-common-dir")
    if kod != 0:
        return None
    yol = cikti.decode("utf-8", "replace").strip()
    if not yol:
        return None
    return os.path.normpath(yol if os.path.isabs(yol) else os.path.join(repo, yol))


def _adlardan(yol, desen):
    try:
        return {int(m.group(1)) for ad in os.listdir(yol) if (m := desen.match(ad))}
    except OSError:
        return set()


def calisma_agaclari(repo):
    """Bu repo ve `git worktree list`teki bütün çalışma ağaçları (mutlak yollar)."""
    kod, cikti = gitio.calistir(repo, "worktree", "list", "--porcelain")
    yollar = [os.path.abspath(repo)]
    if kod == 0:
        for satir in cikti.decode("utf-8", "replace").splitlines():
            if satir.startswith("worktree "):
                yollar.append(satir[len("worktree "):].strip())
    return list(dict.fromkeys(yollar))


def _dal_uclari(repo):
    """Yerel dallar ve çekilmiş uzak dalların uç commit'leri (tekrarsız)."""
    kod, cikti = gitio.calistir(repo, "for-each-ref", "--format=%(objectname)", "refs/heads", "refs/remotes")
    if kod != 0:
        return []
    return list(dict.fromkeys(s for s in cikti.decode("utf-8", "replace").split() if s))[:EN_COK_DAL]


def _agac_numaralari(repo, uclar, klasor, desen):
    """Commit uçlarındaki `klasor` ağaçlarının dosya adlarından numaralar; aynı ağaç bir kez okunur."""
    if not uclar:
        return set()
    girdi = "".join(f"{u}:{klasor}\n" for u in uclar).encode()
    kod, cikti = gitio.calistir(repo, "cat-file", "--batch-check", girdi=girdi)
    if kod != 0:
        return set()
    agaclar = set()
    for satir in cikti.decode("utf-8", "replace").splitlines():
        parca = satir.split()
        if len(parca) == 3 and parca[1] == "tree":
            agaclar.add(parca[0])
    sayilar = set()
    for a in agaclar:
        kod, c = gitio.calistir(repo, "ls-tree", "--name-only", "-z", a)
        if kod == 0:
            sayilar |= {int(m.group(1)) for ad in c.decode("utf-8", "replace").split("\0") if (m := desen.match(ad))}
    return sayilar


def _uzak_sorgu(repo, uyarilar):
    """Uzaklara `ls-remote --heads` (ağ, süre sınırlı): ucu yerelde olan commit'ler döner; olmayan dal ve ağ hatası uyarıya."""
    kod, cikti = gitio.calistir(repo, "remote")
    adlar = cikti.decode("utf-8", "replace").split() if kod == 0 else []
    uclar, eksik = [], []
    for ad in adlar:
        env = {**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_SSH_COMMAND": "ssh -o BatchMode=yes -o ConnectTimeout=3"}
        try:
            s = subprocess.run(["git", "-C", repo, "ls-remote", "--heads", ad], capture_output=True, timeout=UZAK_ZAMAN,
                               env=env, stdin=subprocess.DEVNULL)
        except (OSError, subprocess.SubprocessError):
            uyarilar.append(f"uzak `{ad}` yanıt vermedi (ağ yok ya da yavaş): numaralara yalnız yerel ve çekilmiş dallardan bakıldı")
            continue
        if s.returncode != 0:
            uyarilar.append(f"uzak `{ad}` okunamadı (ağ yok ya da erişim yok): numaralara yalnız yerel ve çekilmiş dallardan bakıldı")
            continue
        for satir in s.stdout.decode("utf-8", "replace").splitlines():
            sha, _, ref = satir.partition("\t")
            if sha:
                uclar.append((sha, ref.replace("refs/heads/", "", 1)))
    if not uclar:
        return []
    kod, cikti = gitio.calistir(repo, "cat-file", "--batch-check", girdi="".join(f"{s}\n" for s, _ in uclar).encode())
    var = set()
    if kod == 0:
        for satir in cikti.decode("utf-8", "replace").splitlines():
            parca = satir.split()
            if len(parca) == 3 and parca[1] == "commit":
                var.add(parca[0])
    for sha, ref in uclar:
        if sha not in var:
            eksik.append(ref)
    if eksik:
        uyarilar.append(f"{len(eksik)} uzak dal çekilmemiş ({', '.join(eksik[:3])}{'…' if len(eksik) > 3 else ''}): "
                        "numaralarına bakılamadı; `git fetch` sonra yeniden dene")
    return [s for s, _ in uclar if s in var]


class _Kilit:
    def __init__(self, yol):
        self.yol, self.fd = yol, None

    def __enter__(self):
        os.makedirs(os.path.dirname(self.yol), exist_ok=True)
        self.fd = os.open(self.yol, os.O_RDWR | os.O_CREAT, 0o644)
        bitis = time.monotonic() + KILIT_BEKLEME
        while True:
            try:
                fcntl.flock(self.fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return self
            except OSError:
                if time.monotonic() > bitis:
                    os.close(self.fd)
                    raise SayacHatasi(f"sayaç kilidi {KILIT_BEKLEME:.0f} sn içinde alınamadı: {self.yol}") from None
                time.sleep(0.02)

    def __exit__(self, *_):
        try:
            fcntl.flock(self.fd, fcntl.LOCK_UN)
        finally:
            os.close(self.fd)


def _oku(yol):
    try:
        with open(yol, encoding="utf-8") as f:
            v = json.load(f)
        return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}


def _yaz(yol, veri):
    gecici = f"{yol}.{os.getpid()}.tmp"
    with open(gecici, "w", encoding="utf-8") as f:
        json.dump(veri, f, ensure_ascii=False, sort_keys=True)
    os.replace(gecici, yol)


def _desen(raf):
    return re.compile(rf"^{re.escape(raf.onek)}-(\d{{4}})-")


def yerel_numaralar(repo, belge, raf):
    """Ağsız kaynaklar: {kaynak adı: en büyük numara} (çalışma ağaçları; yerel ve çekilmiş dallar)."""
    klasor, desen, calisma = f"{belge}/{raf.yol}", _desen(raf), set()
    for kok in calisma_agaclari(repo):
        calisma |= _adlardan(os.path.join(kok, klasor), desen)
    return {"çalışma ağaçları": max(calisma, default=0),
            "yerel ve çekilmiş dallar": max(_agac_numaralari(repo, _dal_uclari(repo), klasor, desen), default=0)}


def uzak_numara(repo, belge, raf, uyarilar):
    """Uzak dalların (ucu yerelde olanların) en büyük numarası; ağ yoksa ya da dal çekilmemişse `uyarilar`a yazılır."""
    yerel_uclar = set(_dal_uclari(repo))
    uzak = [u for u in _uzak_sorgu(repo, uyarilar) if u not in yerel_uclar]
    return max(_agac_numaralari(repo, uzak, f"{belge}/{raf.yol}", _desen(raf)), default=0)


def numara_al(repo, belge, raf, olustur, uyarilar=None):
    """Sıradaki numarayı kilit altında verir ve `olustur(no)` ile kaydı oluşturur; `olustur` bir şey döndürür, o döner.

    `olustur` hata verirse (örn. dosya zaten var) sayaç ilerlemez. Dönüş: `olustur`un sonucu."""
    uyarilar = uyarilar if uyarilar is not None else []
    repo = os.path.abspath(repo)
    ortak = ortak_git_dizini(repo)
    if ortak is None:                                # git deposu değil: sayaç yok, klasördeki en büyük + 1
        no = max(_adlardan(os.path.join(repo, belge, raf.yol), _desen(raf)), default=0) + 1
        return olustur(no)
    anahtar = f"{belge}/{raf.yol}:{raf.onek}"
    uzak = uzak_numara(repo, belge, raf, uyarilar)      # ağ yavaş olabilir: kilidin DIŞINDA; yerel kaynaklar kilit altında okunur
    with _Kilit(os.path.join(ortak, KILIT_DOSYASI)):
        durum = _oku(os.path.join(ortak, SAYAC_DOSYASI))
        no = max([int(durum.get(anahtar, 0) or 0), uzak, *yerel_numaralar(repo, belge, raf).values()]) + 1
        sonuc = olustur(no)
        durum[anahtar] = no
        _yaz(os.path.join(ortak, SAYAC_DOSYASI), durum)
    return sonuc
