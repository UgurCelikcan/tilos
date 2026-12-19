#!/usr/bin/env python3
"""TILOS masaüstü duvar kâğıdını üretir: Ege'de bir Tilos gecesi (özgün çizim).

Çıktı: packages/tilos-desktop/duvar-kagidi.png (1920x1080, PNG).
Kullanım: python3 uret.py [çıktı-yolu]

Her çalıştırmada aynı görüntü çıkar (sabit tohum). Gerekli: numpy ve Pillow.
Görüntü başka bir kaynaktan kopyalanmaz; tüm şekiller bu betikte üretilir.
Ortada ve üst kısımda pencere ve metin okunsun diye merkez koyu ve sakin tutulur.
"""
import os
import sys

import numpy as np
from PIL import Image

W, H = 1920, 1080
SEED = 20261219
HORIZON = 742  # deniz çizgisi (piksel)

# Palet: #1E2330 zemin, #61AFEF ve #56B6C2 ışık tonları.
ZEMIN = np.array([30, 35, 48]) / 255.0
GOK_UST = np.array([12, 15, 23]) / 255.0
GOK_UFUK = np.array([36, 43, 60]) / 255.0
MAVI = np.array([97, 175, 239]) / 255.0
TURKUAZ = np.array([86, 182, 194]) / 255.0
ISIK_SARI = np.array([229, 192, 123]) / 255.0


def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def fbm_hat(rng, genislik, oktav, taban, genlik):
    """Yatay bir sırt çizgisi (1B gürültü). Her oktav yarı uzunlukta, yarı genlikte."""
    x = np.arange(genislik, dtype=float)
    toplam = np.zeros(genislik)
    for k in range(oktav):
        aralik = taban / (2 ** k)
        noktalar = rng.uniform(-1.0, 1.0, int(genislik / aralik) + 3)
        pozisyon = x / aralik
        i = np.floor(pozisyon).astype(int)
        t = smooth(pozisyon - i)
        toplam += (noktalar[i] * (1 - t) + noktalar[i + 1] * t) * (genlik / (2 ** k))
    return toplam


def kenar(y, sirt, genislik_px=1.6):
    """Piksel y'si sırtın altındaysa 1, üstündeyse 0; kenarda yumuşak geçiş."""
    return np.clip((y - sirt) / genislik_px + 0.5, 0.0, 1.0)


def main():
    rng = np.random.default_rng(SEED)
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    y_norm = yy / H

    # 1) Gökyüzü: üstte koyu, ufukta #1E2330'a yakın, hafif mavi bir hava tabakası.
    gok_t = smooth(np.clip(y_norm / (HORIZON / H), 0.0, 1.0))
    img = GOK_UST[None, None, :] * (1 - gok_t[..., None]) + GOK_UFUK[None, None, :] * gok_t[..., None]

    # 2) Ay: sağ üstte, merkezden uzakta. Yumuşak hale ve diskin kendisi.
    ay_x, ay_y, ay_r = 1468.0, 318.0, 74.0
    mesafe = np.hypot(xx - ay_x, yy - ay_y)
    hale_genis = np.exp(-(mesafe / 330.0) ** 1.6)
    hale_dar = np.exp(-(mesafe / 120.0) ** 2.0)
    hale_renk = MAVI * 0.55 + TURKUAZ * 0.45
    img += hale_genis[..., None] * hale_renk[None, None, :] * 0.13
    img += hale_dar[..., None] * hale_renk[None, None, :] * 0.14
    disk = np.clip((ay_r - mesafe) / 1.2 + 0.5, 0.0, 1.0)
    # Ay diski: merkezden kenara doğru hafif kararan, mavimsi bir yüzey.
    ay_renk = np.array([170, 200, 232]) / 255.0
    ay_kenar = np.clip(mesafe / ay_r, 0.0, 1.0)
    ay_dolgu = ay_renk[None, None, :] * (1.0 - 0.30 * ay_kenar[..., None] ** 2) \
        + 0.10 * np.exp(-((mesafe / (ay_r * 0.55)) ** 2))[..., None] * np.array([1.0, 1.0, 1.0])[None, None, :]
    img = img * (1 - disk[..., None]) + ay_dolgu * disk[..., None]

    # 3) Yıldızlar: sabit konumlar; merkez ve ufuk yakını boş bırakılır.
    yildiz_sayisi = 260
    for _ in range(yildiz_sayisi):
        sx = rng.uniform(0, W)
        sy = rng.uniform(0, HORIZON - 120) * rng.uniform(0.15, 1.0) ** 0.6
        if abs(sx - W / 2) < 430 and abs(sy - H * 0.36) < 230:
            continue
        if np.hypot(sx - ay_x, sy - ay_y) < 130:
            continue
        parlaklik = rng.uniform(0.25, 0.85) ** 1.8
        boyut = rng.uniform(0.55, 1.25)
        renk = MAVI * 0.4 + np.ones(3) * 0.6 if rng.random() < 0.3 else np.ones(3)
        x0, x1 = int(sx) - 3, int(sx) + 4
        y0, y1 = int(sy) - 3, int(sy) + 4
        if x0 < 0 or y0 < 0 or x1 > W or y1 > H:
            continue
        py, px = np.mgrid[y0:y1, x0:x1].astype(float)
        yildiz = np.exp(-(((px - sx) ** 2 + (py - sy) ** 2) / (2 * boyut ** 2))) * parlaklik
        img[y0:y1, x0:x1] += yildiz[..., None] * renk[None, None, :] * 0.85

    # 4) Uzak dağlar: ufka yakın, havaya karışmış (sis).
    uzak = HORIZON - 70 + fbm_hat(rng, W, 5, 520, 62)
    uzak_renk = np.array([44, 52, 72]) / 255.0
    m = kenar(yy, uzak)
    sis = np.clip((HORIZON - yy) / 120.0, 0.0, 1.0) * 0.20
    uzak_dolgu = uzak_renk[None, None, :] * (1 - sis[..., None]) + GOK_UFUK[None, None, :] * sis[..., None]
    img = img * (1 - m[..., None]) + uzak_dolgu * m[..., None]

    # 5) Ay ışığı kenarı: dağ sırtlarının üst kenarı mavi ile hafifçe parlar.
    kenar_isik = np.exp(-np.clip(yy - uzak, 0, None) / 5.0) * (yy >= uzak - 2)
    img += (kenar_isik * m * hale_genis * 0.9)[..., None] * MAVI[None, None, :] * 0.10

    # 6) Orta dağlar ve Tilos'un yüksek kısmı (daha koyu, sol tarafta daha yüksek).
    orta = HORIZON - 40 + fbm_hat(rng, W, 6, 300, 48) - 32 * np.exp(-((xx - 360) / 420) ** 2)
    orta_renk = np.array([30, 37, 52]) / 255.0
    m2 = kenar(yy, orta)
    img = img * (1 - m2[..., None]) + orta_renk[None, None, :] * m2[..., None]
    img += (np.exp(-np.clip(yy - orta, 0, None) / 4.0) * m2 * hale_genis * 0.7)[..., None] * TURKUAZ[None, None, :] * 0.08

    # 7) Deniz: deniz çizgisinden aşağı, ufukta açık, aşağıda koyu.
    deniz = yy >= HORIZON
    derinlik = np.clip((yy - HORIZON) / (H - HORIZON), 0.0, 1.0)
    deniz_renk = (np.array([33, 41, 58]) / 255.0)[None, None, :] * (1 - derinlik[..., None]) \
        + (np.array([12, 15, 23]) / 255.0)[None, None, :] * derinlik[..., None]
    img = np.where(deniz[..., None], deniz_renk, img)

    # 8) Ay yansıması: deniz üzerinde dikey bir ışık sütunu, yatay dalga çizgileriyle.
    dalga = rng.uniform(0.0, 1.0, H)
    dalga_p = np.convolve(dalga, np.ones(3) / 3.0, mode="same")
    satir = np.clip(yy - HORIZON, 0, None)
    yansima_gen = np.exp(-((xx - ay_x) / (38.0 + satir * 0.22)) ** 2)
    yansima_siddet = np.exp(-satir / 360.0)
    cizgi = 0.55 + 0.45 * np.sin(satir * 0.85 + 6.0 * dalga_p[np.clip(yy.astype(int), 0, H - 1)])
    yansima = yansima_gen * yansima_siddet * np.clip(cizgi, 0, 1) * deniz
    img += yansima[..., None] * MAVI[None, None, :] * 0.55
    img += (yansima_gen * yansima_siddet * deniz * 0.5)[..., None] * ISIK_SARI[None, None, :] * 0.02

    # Ufuk ışıltısı: deniz çizgisinde ince bir mavi çizgi.
    ufuk = np.exp(-((yy - HORIZON) / 2.2) ** 2) * np.exp(-((xx - ay_x) / 760.0) ** 2) * 0.28
    img += ufuk[..., None] * MAVI[None, None, :] * 0.6

    # 9) Yakın ada: solda, deniz ön planında bir kütle ve bir iki küçük ışık (Tilos köyü).
    # Ada, sol alttan yükselir ve sağa doğru yumuşakça alçalıp denize karışır.
    ada_zarf = np.exp(-((xx - 330.0) / 430.0) ** 2)
    yakin = 1120 - 330 * ada_zarf + fbm_hat(rng, W, 5, 240, 70) * ada_zarf
    yakin = np.where(xx < 1000, yakin, np.maximum(yakin, 1080 + 0.0 * xx))
    m3 = kenar(yy, yakin, 1.3)
    ada_renk = np.array([18, 22, 32]) / 255.0
    img = img * (1 - m3[..., None]) + ada_renk[None, None, :] * m3[..., None]
    kenar_ada = np.exp(-np.clip(yy - yakin, 0, None) / 3.5) * m3 * hale_genis
    img += kenar_ada[..., None] * TURKUAZ[None, None, :] * 0.10

    for (ix, iy) in [(395, 905), (430, 918), (468, 934), (512, 947), (560, 962)]:
        d = np.hypot(xx - ix, yy - iy)
        isik = np.exp(-(d / 3.2) ** 2) * (yakin[iy, ix] - iy > 0)
        img += isik[..., None] * ISIK_SARI[None, None, :] * 0.8

    # 10) Köşe karartması: kenarlar merkezden daha koyu.
    nx = (xx - W / 2) / (W / 2)
    ny = (yy - H * 0.42) / (H / 2)
    r2 = nx * nx * 0.9 + ny * ny * 1.1
    vinyet = np.clip(1.0 - 0.42 * np.clip(r2 - 0.12, 0, None), 0.45, 1.0)
    img *= vinyet[..., None]

    # 11) Hafif gürültü (bantlanmayı önlemek için) ve 8 bit'e çevirme.
    gurultu = rng.uniform(-0.5, 0.5, (H, W, 1)) / 255.0 * 1.6
    img = np.clip(img + gurultu, 0.0, 1.0)
    cikti = (img * 255.0 + 0.5).astype(np.uint8)

    hedef = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "packages", "tilos-desktop", "duvar-kagidi.png")
    hedef = os.path.normpath(hedef)
    os.makedirs(os.path.dirname(hedef), exist_ok=True)
    Image.fromarray(cikti, "RGB").save(hedef, "PNG", optimize=True)
    print(f"yazıldı: {hedef} ({W}x{H}, {os.path.getsize(hedef)} bayt)")


if __name__ == "__main__":
    main()
