#!/usr/bin/env python3
"""Menghasilkan aset branding Ncode (ikon Android + splash + logo in-app).

Jalankan dari root project:
    python3 tool/branding/make_branding.py

Butuh Pillow. Hasil ditulis ke:
    android_res/             -> di-merge ke android/app/src/main/res oleh CI
    assets/branding/logo.png -> logo untuk halaman Tentang

Skrip ini deterministik: tidak ada unduhan, hanya bentuk vektor sederhana
yang digambar manual supaya hasilnya konsisten di semua densitas.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
RES_OUT = ROOT / "android_res"
LOGO_OUT = ROOT / "assets" / "branding" / "logo.png"

# Palet brand (selaras dengan AppTheme.seed = #3B82F6).
BLUE_LIGHT = (59, 130, 246)
BLUE_DEEP = (29, 78, 216)
CYAN = (34, 211, 238)
WHITE = (255, 255, 255)
SPLASH_BG = "#0B1220"

SS = 4  # supersampling untuk tepi halus

# Geometri huruf N + kursor dalam ruang 1024, lalu diskalakan.
LEFT_X = 300
RIGHT_X = 640
TOP_Y = 300
BOT_Y = 724
STROKE = 112
DOT = (720, 626, 816, 724)
DOT_RADIUS = 28
MARK_BOX = (LEFT_X - STROKE / 2, TOP_Y - STROKE / 2, 816, BOT_Y + STROKE / 2)
MARK_CX = (MARK_BOX[0] + MARK_BOX[2]) / 2
MARK_CY = (MARK_BOX[1] + MARK_BOX[3]) / 2
MARK_W = MARK_BOX[2] - MARK_BOX[0]


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def gradient(size: int) -> Image.Image:
    """Gradien diagonal biru -> cyan."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            if t < 0.55:
                k = t / 0.55
                r = lerp(BLUE_DEEP[0], BLUE_LIGHT[0], k)
                g = lerp(BLUE_DEEP[1], BLUE_LIGHT[1], k)
                b = lerp(BLUE_DEEP[2], BLUE_LIGHT[2], k)
            else:
                k = (t - 0.55) / 0.45
                r = lerp(BLUE_LIGHT[0], 6, k)
                g = lerp(BLUE_LIGHT[1], 182, k)
                b = lerp(BLUE_LIGHT[2], 212, k)
            px[x, y] = (round(r), round(g), round(b))
    return img


def thick_line(draw: ImageDraw.ImageDraw, pts, width, fill):
    """Garis tebal dengan ujung & sambungan membulat."""
    draw.line(pts, fill=fill, width=width, joint="curve")
    r = width / 2
    for x, y in (pts[0], pts[-1]):
        draw.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def draw_mark(size: int, content: float) -> Image.Image:
    """Huruf N tebal + kursor cyan pada kanvas transparan.

    `content` = lebar mark relatif terhadap kanvas (0..1).
    """
    s = size * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    u = (content * s) / MARK_W

    def p(x, y):
        return ((x - MARK_CX) * u + s / 2, (y - MARK_CY) * u + s / 2)

    thick_line(
        d,
        [p(LEFT_X, BOT_Y), p(LEFT_X, TOP_Y), p(RIGHT_X, BOT_Y), p(RIGHT_X, TOP_Y)],
        round(STROKE * u),
        WHITE,
    )
    x0, y0, x1, y1 = DOT
    d.rounded_rectangle(
        (*p(x0, y0), *p(x1, y1)), radius=round(DOT_RADIUS * u), fill=CYAN
    )
    return img.resize((size, size), Image.LANCZOS)


def app_icon(size: int, round_mask: bool) -> Image.Image:
    """Ikon legacy: latar gradien penuh + huruf N."""
    big = size * SS
    bg = gradient(big).convert("RGBA")
    mask = Image.new("L", (big, big), 0)
    md = ImageDraw.Draw(mask)
    if round_mask:
        md.ellipse((0, 0, big - 1, big - 1), fill=255)
    else:
        md.rounded_rectangle((0, 0, big - 1, big - 1), radius=int(big * 0.22), fill=255)
    bg.putalpha(mask)
    bg.alpha_composite(draw_mark(big, content=0.62))
    return bg.resize((size, size), Image.LANCZOS)


def splash_logo(width: int, height: int) -> Image.Image:
    """Logo splash: huruf N + kata 'Ncode' + 'NUSACODE'."""
    s = SS
    W, H = width * s, height * s
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    mark_size = int(H * 0.44)
    mark = draw_mark(mark_size, content=0.92)
    img.alpha_composite(mark, ((W - mark_size) // 2, int(H * 0.02)))

    font_dir = Path("/usr/share/fonts/truetype/liberation")
    bold = font_dir / "LiberationSans-Bold.ttf"
    if not bold.exists():
        bold = Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")

    font_title = ImageFont.truetype(str(bold), int(W * 0.21))
    d.text((W / 2, H * 0.63), "Ncode", font=font_title, fill=WHITE, anchor="mm")

    # Label brand dengan jarak antar huruf.
    label_size = int(W * 0.068)
    font_label = ImageFont.truetype(str(bold), label_size)
    label = "NUSACODE"
    tracking = label_size * 0.45
    widths = [d.textlength(ch, font=font_label) for ch in label]
    total = sum(widths) + tracking * (len(label) - 1)
    lx = (W - total) / 2
    ly = H * 0.80
    for ch, cw in zip(label, widths):
        d.text((lx, ly), ch, font=font_label, fill=CYAN)
        lx += cw + tracking

    return img.resize((width, height), Image.LANCZOS)


def write(path: Path, img: Image.Image) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG", optimize=True)
    print("tulis", path.relative_to(ROOT))


DENSITIES = {
    "mdpi": 1.0,
    "hdpi": 1.5,
    "xhdpi": 2.0,
    "xxhdpi": 3.0,
    "xxxhdpi": 4.0,
}


def main() -> None:
    # 1. Ikon legacy (48dp) + varian bulat.
    for name, scale in DENSITIES.items():
        px = round(48 * scale)
        write(
            RES_OUT / f"mipmap-{name}" / "ic_launcher.png",
            app_icon(px, round_mask=False),
        )
        write(
            RES_OUT / f"mipmap-{name}" / "ic_launcher_round.png",
            app_icon(px, round_mask=True),
        )

        # 2. Layer depan adaptive icon (108dp, isi di dalam safe zone).
        fg_px = round(108 * scale)
        write(
            RES_OUT / f"mipmap-{name}" / "ic_launcher_foreground.png",
            draw_mark(fg_px, content=0.56),
        )

    adaptive = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"""
    for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
        path = RES_OUT / "mipmap-anydpi-v26" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(adaptive, encoding="utf-8")
        print("tulis", path.relative_to(ROOT))

    # 3. Latar adaptive icon: gradien diagonal.
    drawable = RES_OUT / "drawable" / "ic_launcher_background.xml"
    drawable.parent.mkdir(parents=True, exist_ok=True)
    drawable.write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="315"
        android:startColor="#3B82F6"
        android:centerColor="#2563EB"
        android:endColor="#06B6D4"
        android:type="linear" />
</shape>
""",
        encoding="utf-8",
    )
    print("tulis", drawable.relative_to(ROOT))

    # 4. Splash screen: latar gelap + logo.
    for name, scale in DENSITIES.items():
        write(
            RES_OUT / f"drawable-{name}" / "splash_logo.png",
            splash_logo(round(220 * scale), round(170 * scale)),
        )

    launch = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item android:gravity="center">
        <bitmap android:src="@drawable/splash_logo" android:gravity="center" />
    </item>
</layer-list>
"""
    for folder in ("drawable", "drawable-v21"):
        path = RES_OUT / folder / "launch_background.xml"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(launch, encoding="utf-8")
        print("tulis", path.relative_to(ROOT))

    colors = RES_OUT / "values" / "colors.xml"
    colors.parent.mkdir(parents=True, exist_ok=True)
    colors.write_text(
        f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_background">{SPLASH_BG}</color>
</resources>
""",
        encoding="utf-8",
    )
    print("tulis", colors.relative_to(ROOT))

    # 5. Logo untuk halaman Tentang di aplikasi.
    write(LOGO_OUT, app_icon(512, round_mask=False))


if __name__ == "__main__":
    main()
