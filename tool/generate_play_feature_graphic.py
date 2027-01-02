"""Generate the VTIndex Google Play feature graphic from the app icon."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SCALE = 3
W, H = 1024 * SCALE, 500 * SCALE
FONTS = Path('C:/Windows/Fonts')


def font(name, size):
    return ImageFont.truetype(str(FONTS / name), size * SCALE)


def main():
    base = Image.new('RGB', (W, H))
    pixels = base.load()
    for y in range(H):
        for x in range(W):
            glow = max(0, 1 - (((x / SCALE - 810) / 500) ** 2 + ((y / SCALE - 240) / 380) ** 2) ** 0.5)
            pixels[x, y] = (int(9 + 27 * glow), int(10 + 20 * glow), int(12 + 8 * glow))
    lines = Image.new('RGBA', (W, H))
    draw = ImageDraw.Draw(lines)
    for radius in range(185, 510, 32):
        box = tuple(int(v * SCALE) for v in (812-radius, 250-radius, 812+radius, 250+radius))
        draw.ellipse(box, outline=(198, 158, 67, 32), width=SCALE)
    base = Image.alpha_composite(base.convert('RGBA'), lines)
    icon = Image.open(ROOT / 'web/icons/Icon-512.png').convert('RGBA').resize((340*SCALE, 340*SCALE), Image.Resampling.LANCZOS)
    mask = icon.convert('L').point(lambda p: max(0, min(255, (p-15)*4)))
    icon.putalpha(mask)
    base.alpha_composite(icon, (650*SCALE, 80*SCALE))
    draw = ImageDraw.Draw(base)
    draw.rounded_rectangle((72*SCALE, 151*SCALE, 126*SCALE, 155*SCALE), radius=2*SCALE, fill=(218, 177, 77, 255))
    draw.text((68*SCALE, 175*SCALE), 'VTIndex', font=font('seguisb.ttf', 76), fill=(246, 239, 219, 255))
    draw.text((72*SCALE, 280*SCALE), 'Trading & Client Portal', font=font('segoeui.ttf', 30), fill=(212, 203, 181, 255))
    out = ROOT / 'play_store_assets/feature-graphic.png'
    out.parent.mkdir(parents=True, exist_ok=True)
    base.convert('RGB').resize((1024, 500), Image.Resampling.LANCZOS).save(out, optimize=True)


if __name__ == '__main__':
    main()
