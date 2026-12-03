"""Kapı bulgusu: hangi kural, hangi dosya ve satır, ne söylüyor."""
from dataclasses import dataclass
from typing import Optional

RET, UYARI = "ret", "uyari"


@dataclass(frozen=True)
class Bulgu:
    kural: str
    yol: str                       # repo köküne göre
    satir: int
    mesaj: str
    seviye: str = RET
    kayit: Optional[str] = None    # kayıt kimliği (muaf listesi için), ör. K-0060
    madde: Optional[str] = None    # madde atfı, ör. K-0060/m01

    def metin(self):
        isaret = "" if self.seviye == RET else " (uyarı)"
        return f"{self.kural} {self.yol}:{self.satir}{isaret} {self.mesaj}"

    def sozluk(self):
        return {"kural": self.kural, "yol": self.yol, "satir": self.satir, "mesaj": self.mesaj,
                "seviye": self.seviye, "kayit": self.kayit, "madde": self.madde}


def sirala(bulgular):
    return sorted(bulgular, key=lambda b: (b.yol, b.satir, b.kural, b.mesaj))
