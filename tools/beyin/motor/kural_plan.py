"""Plan kuralları: P1 hasat (görevi biten plan silinmeden kapanış olmaz, yeni plan açılmaz), P2 silinen planın adı yeniden verilmez.

Görev durumu beyindedir (vault); repoda yalnız planın üst bilgisi vardır: `gorev: <ad>`, `durum: acik | bitti`.
`bitti` görevin kapandığını söyler: plan hasat edilip (bilgi rehbere ve kararlara geçer) silinmelidir. Faz 3'te
`gorev bitir` bu alanı kapıya bağlar.
"""
from . import gitio
from .bulgu import Bulgu


def p1(h):
    """P1: durumu `bitti` olan plan duruyorsa kırmızı; böyle bir plan varken yeni plan (tabanda olmayan) açılamaz."""
    biten = [k for k in h.k.turu("plan") if str(k.alan("durum")).lower() == "bitti"]
    out = [Bulgu("P1", k.yol, 1, f"bağlı görevi ({k.alan('gorev')}) bitmiş plan silinmeden kapanış olmaz: "
                                 "bilgi rehbere ve kararlara hasat edilip dosya silinmeli", kayit=k.ad_kimligi)
           for k in biten]
    if biten and h.t is not None:
        for k in h.k.turu("plan"):
            if k.yol not in h.t.kayitlar and k not in biten:
                out.append(Bulgu("P1", k.yol, 1, f"yeni plan açılamaz: bitmiş plan ({biten[0].yol}) silinmedi ya da görevi "
                                                 "yeniden açılmadı", kayit=k.ad_kimligi))
    return out


def p2(h):
    """P2: git geçmişinde silinmiş bir planın adıyla (yoluyla) yeni plan açılamaz."""
    if h.t is None or not h.repo:
        return []
    out = []
    for raf in h.k.raflar.tura_gore("plan"):
        silinmis = gitio.silinmis_yollar(h.repo, f"{h.k.belge}/{raf.yol}")
        for k in h.k.turu("plan"):
            if k.raf is raf and k.yol not in h.t.kayitlar and k.yol in silinmis:
                out.append(Bulgu("P2", k.yol, 1, "silinmiş bir planın adıyla yeni plan açılamaz: bu ad git geçmişinde "
                                                 "silinmiş (yeni plana başka ad ver)", kayit=k.ad_kimligi))
    return out
