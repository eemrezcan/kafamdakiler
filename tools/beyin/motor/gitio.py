"""Git okuma: taban commit'i, dosya listesi ve içeriği, silinmiş yollar. Yalnız okur; her çağrı süre sınırlıdır.

Git yoksa, repo değilse ya da komut düşerse sonuç `None` / boş döner; taban gerektiren kurallar o zaman atlanır
(kapı bunu raporda söyler), çökmez.
"""
import os
import subprocess

ZAMAN = 20


def _env():
    e = dict(os.environ)
    e.update(GIT_OPTIONAL_LOCKS="0", LC_ALL="C", GIT_TERMINAL_PROMPT="0")
    return e


def calistir(kok, *args, girdi=None, zaman=ZAMAN):
    """(çıkış kodu, stdout baytları); git bulunamaz ya da süre dolarsa (None, b"")."""
    try:
        s = subprocess.run(["git", "--no-optional-locks", "-c", "core.quotepath=off", "-C", kok, *args], input=girdi,
                           capture_output=True, timeout=zaman, env=_env())
        return s.returncode, s.stdout
    except (OSError, subprocess.SubprocessError):
        return None, b""


def _metin(kok, *args):
    kod, cikti = calistir(kok, *args)
    return cikti.decode("utf-8", "replace").strip() if kod == 0 else None


def repo_koku(yol):
    """`yol` bir git çalışma ağacındaysa kökü, değilse None."""
    return _metin(yol, "rev-parse", "--show-toplevel")


def commit_coz(kok, rev):
    return _metin(kok, "rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}")


def dosyalar(kok, rev, onek):
    """`rev` commit'inde `onek/` altındaki dosya yolları (repo köküne göre); okunamazsa None."""
    kod, cikti = calistir(kok, "ls-tree", "-r", "--name-only", "-z", rev, "--", onek)
    if kod != 0:
        return None
    return [p for p in cikti.decode("utf-8", "replace").split("\0") if p]


def icerikler(kok, rev, yollar):
    """{yol: bayt} — tek `cat-file --batch` süreciyle; olmayan yol sonuçta yoktur."""
    if not yollar:
        return {}
    girdi = "".join(f"{rev}:{y}\n" for y in yollar).encode("utf-8")
    kod, cikti = calistir(kok, "cat-file", "--batch", girdi=girdi, zaman=60)
    if kod != 0:
        return {}
    sonuc, i = {}, 0
    for y in yollar:
        son = cikti.find(b"\n", i)
        if son < 0:
            break
        baslik = cikti[i:son].split()
        if len(baslik) == 3 and baslik[1] == b"blob":
            n = int(baslik[2])
            sonuc[y] = cikti[son + 1:son + 1 + n]
            i = son + 1 + n + 1
        else:
            i = son + 1
    return sonuc


def silinmis_yollar(kok, onek):
    """Git geçmişinde herhangi bir commit'te silinmiş (`--diff-filter=D`) `onek/` altındaki yollar."""
    kod, cikti = calistir(kok, "log", "--diff-filter=D", "--name-only", "--format=", "-z", "--", onek, zaman=40)
    if kod != 0:
        return set()
    return {p for p in cikti.decode("utf-8", "replace").split("\0") if p}


def son_degisim_tarihi(kok, yol):
    """Dosyanın son commit tarihi (YYYY-AA-GG) ya da None."""
    return _metin(kok, "log", "-1", "--format=%cs", "--", yol) or None


def nesneler(kok, shalar):
    """{sha: bayt}: tek `cat-file --batch` süreciyle (indeks içeriği için: `ls-files --stage` sha'ları)."""
    shalar = list(dict.fromkeys(shalar))
    if not shalar:
        return {}
    kod, cikti = calistir(kok, "cat-file", "--batch", girdi="".join(f"{s}\n" for s in shalar).encode(), zaman=60)
    if kod != 0:
        return {}
    sonuc, i = {}, 0
    for s in shalar:
        son = cikti.find(b"\n", i)
        if son < 0:
            break
        baslik = cikti[i:son].split()
        if len(baslik) == 3 and baslik[1] == b"blob":
            n = int(baslik[2])
            sonuc[s] = cikti[son + 1:son + 1 + n]
            i = son + 1 + n + 1
        else:
            i = son + 1
    return sonuc


def indeks_girdileri(kok, onek):
    """İndeksteki (staged) `onek` altı dosyalar: {yol: sha}; çakışmalı (stage>0) ve bağ ya da alt modül girdileri atlanır."""
    kod, cikti = calistir(kok, "ls-files", "-z", "--stage", "--", onek)
    if kod != 0:
        return None
    sonuc = {}
    for g in cikti.decode("utf-8", "replace").split("\0"):
        bas, _, yol = g.partition("\t")
        parca = bas.split()
        if len(parca) == 3 and parca[2] == "0" and parca[0] in ("100644", "100755"):
            sonuc[yol] = parca[1]
    return sonuc


def indeks_dosya(kok, yol):
    """İndeksteki tek dosyanın baytları (yoksa None)."""
    kod, cikti = calistir(kok, "cat-file", "blob", f":0:{yol}")
    return cikti if kod == 0 else None


def degisen_yollar_indeks(kok):
    """Commit'e girecek (staged) yollar: ekleme, değişiklik, silme, yeniden adlandırma; okunamazsa None."""
    kod, cikti = calistir(kok, "diff", "--cached", "--name-only", "-z", "--no-renames")
    if kod != 0:
        return None
    return [p for p in cikti.decode("utf-8", "replace").split("\0") if p]


def indeks_eklenen_kod(kok, belge, sinir=8 * 1024 * 1024):
    """Commit'e girecek (staged) KOD değişikliklerinin eklenen satırları (tek metin): belge klasörü, `.beyin.yaml` ve `.md`
    dosyaları hariç. Okunamazsa None. `kodla gelecek` denetimi yalnız bu satırlara bakar."""
    kod, cikti = calistir(kok, "diff", "--cached", "-U0", "--no-color", "--no-ext-diff", "--no-renames", "--",
                          ".", f":(exclude){belge}", ":(exclude).beyin.yaml", ":(exclude)*.md")
    if kod != 0:
        return None
    satirlar = [s[1:] for s in cikti[:sinir].decode("utf-8", "replace").split("\n")
                if s.startswith("+") and not s.startswith("+++")]
    return "\n".join(satirlar)


def en_buyuk_numaralar(kok, onek, desen):
    """HEAD'deki `onek/` yollarında `desen` (grup 1 = sayı) eşleşmelerinin sayıları; yeni numara tabandan küçük çıkmasın."""
    liste = dosyalar(kok, "HEAD", onek) or []
    sayilar = set()
    for y in liste:
        m = desen.match(os.path.basename(y))
        if m:
            sayilar.add(int(m.group(1)))
    return sayilar
