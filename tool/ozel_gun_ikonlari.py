"""Özel gün uygulama ikonlarını normal ikondan üretir (bkz.
lib/services/core/uygulama_ikonu.dart).

Kaynak: ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png
Çıktı:
  - iOS:     ios/Runner/Assets.xcassets/AppIcon<Ad>.appiconset/ (tek 1024 boyut)
  - Android: android/app/src/main/res/mipmap-*/ic_launcher_<ad>.png

Desenler onaylı maketin geçici çizimi; tasarımcının son hâli gelince bu
betiğin yerine o görseller konur (dosya adları aynı kalır).

Çalıştırma (proje kökünden):  python tool/ozel_gun_ikonlari.py
"""

import json
import math
import os

from PIL import Image, ImageDraw

KOK = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KAYNAK = os.path.join(KOK, "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png")
IOS_KATALOG = os.path.join(KOK, "ios/Runner/Assets.xcassets")
ANDROID_RES = os.path.join(KOK, "android/app/src/main/res")
ANDROID_BOYUTLAR = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}

ORNEK = 2048          # kenar yumuşatma için iki kat büyük çizilir
B = ORNEK / 100       # desen koordinatları 0-100 biriminde (maketteki SVG ile aynı)


def p(x, y):
    return (x * B, y * B)


def dondur(nokta, merkez, derece):
    a = math.radians(derece)
    x, y = nokta[0] - merkez[0], nokta[1] - merkez[1]
    return (merkez[0] + x * math.cos(a) - y * math.sin(a),
            merkez[1] + x * math.sin(a) + y * math.cos(a))


def yildiz(merkez, dis, ic_oran=0.382, baslangic=-90):
    noktalar = []
    for i in range(10):
        r = dis if i % 2 == 0 else dis * ic_oran
        a = math.radians(baslangic + i * 36)
        noktalar.append((merkez[0] + r * math.cos(a), merkez[1] + r * math.sin(a)))
    return [p(*n) for n in noktalar]


def daire(c, merkez, r, renk):
    x, y = p(*merkez)
    c.ellipse((x - r * B, y - r * B, x + r * B, y + r * B), fill=renk)


def bant(c, renk):
    c.rectangle((0, 76 * B, ORNEK, ORNEK), fill=renk)


def yilbasi(c, katman):
    # Altın bant (yatay gradyan) + köşelerde ve bantta yıldızlar.
    sol, orta = (184, 134, 11), (230, 190, 69)
    for x in range(ORNEK):
        t = 1 - abs(x / ORNEK * 2 - 1)
        renk = tuple(round(sol[i] + (orta[i] - sol[i]) * t) for i in range(3))
        c.line((x, 76 * B, x, ORNEK), fill=renk)
    altin = (212, 160, 23)
    c.polygon(yildiz((14, 14), 7), fill=altin)
    c.polygon(yildiz((86, 13), 5), fill=altin)
    c.polygon(yildiz((76, 27), 3.5), fill=altin)
    for merkez, r in (((39, 88), 4), ((50, 87.5), 5.5), ((61, 88), 4)):
        c.polygon(yildiz(merkez, r), fill="white")


def bayram(c, katman):
    # Kırmızı bant + ay yıldız (yıldızın bir ucu aya bakar).
    kirmizi = (227, 10, 23)
    bant(c, kirmizi)
    daire(c, (45, 88), 7, "white")
    daire(c, (46.8, 88), 5.6, kirmizi)
    c.polygon(yildiz((55.5, 88), 4.2, baslangic=180), fill="white")


def _bezier(p0, p1, p2, p3, adim=24):
    out = []
    for i in range(1, adim + 1):
        t = i / adim
        u = 1 - t
        out.append((u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
                    u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]))
    return out


def anma(c, katman):
    # Sağ üst köşede siyah kurdele (maketteki yol, 0-100 kutusunda).
    def donustur(n):
        return p(66 + n[0] * 0.30, 3 + n[1] * 0.30)

    dis = [(50, 4)]
    dis += _bezier((50, 4), (34, 4), (28, 20), (36, 36))
    dis += [(16, 84), (30, 90), (50, 52), (70, 90), (84, 84), (64, 36)]
    dis += _bezier((64, 36), (72, 20), (66, 4), (50, 4))
    delik = [(50, 16)]
    delik += _bezier((50, 16), (58, 16), (60, 26), (55, 35))
    delik += [(50, 43), (45, 35)]
    delik += _bezier((45, 35), (40, 26), (42, 16), (50, 16))
    d = ImageDraw.Draw(katman)
    d.polygon([donustur(n) for n in dis], fill=(17, 17, 17, 255))
    d.polygon([donustur(n) for n in delik], fill=(0, 0, 0, 0))


def dogum_gunu(c, katman):
    # Konfeti + parti şapkası (sağ üst).
    for (x, y, r, renk) in ((12, 14, 3.4, "#FE5000"), (26, 8, 2.8, "#2438C8"),
                            (18, 26, 2.5, "#E6BE45"), (22, 86, 3, "#E30A17"),
                            (62, 88, 2.8, "#22A06B"), (90, 90, 3.2, "#E6BE45"),
                            (40, 92, 2.5, "#FE5000")):
        daire(c, (x, y), r, renk)
    for (x, y, aci, renk) in ((36, 13, 30, "#22A06B"), (10, 77, -25, "#2438C8"),
                              (76, 81, 40, "#FE5000")):
        kose = [(x - 3.5, y - 1.6), (x + 3.5, y - 1.6), (x + 3.5, y + 1.6), (x - 3.5, y + 1.6)]
        c.polygon([p(*dondur(k, (x, y), aci)) for k in kose], fill=renk)

    def d(n):
        return p(*dondur(n, (82, 20), 18))

    c.polygon([d((70, 34)), d((82, 4)), d((94, 34))], fill="#2438C8")
    for (x1, x2, y) in ((73.5, 90.5, 25.5), (77, 87, 17)):
        c.line([d((x1, y)), d((x2, y))], fill="#E6BE45", width=round(3 * B))
    x, y = d((82, 4))
    c.ellipse((x - 3.6 * B, y - 3.6 * B, x + 3.6 * B, y + 3.6 * B), fill="#FE5000")


IKONLAR = {
    # yerel ad (Dart UygulamaIkonu.yerelAd): (android dosya eki, çizim)
    "Yilbasi": ("yilbasi", yilbasi),
    "Bayram": ("bayram", bayram),
    "Anma": ("anma", anma),
    "DogumGunu": ("dogum_gunu", dogum_gunu),
}


def uret():
    taban = Image.open(KAYNAK).convert("RGB").resize((ORNEK, ORNEK), Image.LANCZOS)
    for ad, (ek, ciz) in IKONLAR.items():
        gorsel = taban.copy()
        katman = Image.new("RGBA", (ORNEK, ORNEK), (0, 0, 0, 0))
        ciz(ImageDraw.Draw(gorsel), katman)
        gorsel.paste(katman, (0, 0), katman)
        son = gorsel.resize((1024, 1024), Image.LANCZOS)

        klasor = os.path.join(IOS_KATALOG, f"AppIcon{ad}.appiconset")
        os.makedirs(klasor, exist_ok=True)
        dosya = f"AppIcon{ad}-1024.png"
        son.save(os.path.join(klasor, dosya), optimize=True)
        with open(os.path.join(klasor, "Contents.json"), "w", encoding="utf-8") as f:
            json.dump({"images": [{"filename": dosya, "idiom": "universal",
                                   "platform": "ios", "size": "1024x1024"}],
                       "info": {"author": "xcode", "version": 1}}, f, indent=2)
            f.write("\n")

        for yogunluk, boyut in ANDROID_BOYUTLAR.items():
            hedef = os.path.join(ANDROID_RES, f"mipmap-{yogunluk}", f"ic_launcher_{ek}.png")
            son.resize((boyut, boyut), Image.LANCZOS).save(hedef, optimize=True)
        print(ad, "tamam")


if __name__ == "__main__":
    uret()
