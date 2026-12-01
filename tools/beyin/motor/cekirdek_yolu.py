"""Beynin ayrıştırıcılarına tek giriş (K-0055/m01, K-0197/m01): motor kayıt okumak için ikinci bir ayrıştırıcı yazmaz.

`ustbilgi` (üst bilgi, düz YAML alt kümesi), `madde` (kayıt gövdesi → madde sözlükleri, atıflar), `kalip` (tür ve durum
tablosu) ve `dil` (harf katlama) `cekirdek` paketindedir. Vault'ta paket `sistem/` altındadır; motor ondan bir üst
klasörde (`sistem/sablonlar/tam/motor`) durduğu için yol buradan bulunur. Repoya kopyalanan motorun (faz 5)
`cekirdek` kopyası `BEYIN_CEKIRDEK` ortam değişkeniyle ya da kendi `sys.path`i ile gelir.
"""
import os
import sys


def _yol_ekle():
    ek = os.environ.get("BEYIN_CEKIRDEK")
    if not ek:
        ek = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    if ek not in sys.path:
        sys.path.insert(0, ek)


try:
    from cekirdek import dil, kalip, madde, ortak, ustbilgi  # noqa: F401
except ImportError:
    _yol_ekle()
    from cekirdek import dil, kalip, madde, ortak, ustbilgi  # noqa: F401,E402
