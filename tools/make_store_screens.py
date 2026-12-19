"""Скриншоты Google Play с подписями (P-19) из сырых кадров tools/store_shots.gd.
    python3 tools/make_store_screens.py <папка_сырых_кадров> <store/>
Пишет store/<язык>/phone/N_имя.png — 1080×1920, RGB без прозрачности: подпись сверху,
кадр 900×1600 со скруглёнными углами. Подписи без «лучший», «№1», «скачай» — правила Google Play."""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

RAW, STORE = sys.argv[1], sys.argv[2]
FONT = "assets/fonts/NotoSans-SemiBold.ttf"
LANGS = {"ru": "ru-RU", "az": "az-AZ", "en": "en-US"}
SHOTS = ["1_order", "2_twist", "3_win", "4_house", "5_project", "6_3d"]
CAPTIONS = {
    "ru": ["Клиент приносит желания — ты планируешь квартиру", "Клиент передумал? Переставляй комнаты!",
           "Звёзды за точную планировку", "Заселяй дом этаж за этажом",
           "Нарисуй макет своей квартиры", "Смотри результат в 3D"],
    "en": ["The client brings wishes — you plan the flat", "Client changed their mind? Move the rooms!",
           "Stars for a precise layout", "Fill the house floor by floor",
           "Draw a mock-up of your own flat", "See the result in 3D"],
    "az": ["Müştəri istəklərini gətirir — sən mənzili planlaşdırırsan", "Müştəri fikrini dəyişdi? Otaqların yerini dəyiş!",
           "Dəqiq plana görə ulduzlar", "Evi mərtəbə-mərtəbə məskunlaşdır",
           "Öz mənzilinin maketini çək", "Nəticəyə 3D-də bax"],
}
W, H = 1080, 1920
IX, IY = 90, 290           # кадр 900×1600
BG_TOP, BG_BOT = (28, 54, 82), (12, 26, 40)
TEXT, GOLD = (242, 230, 208), (242, 181, 68)


def background():
    bg = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(BG_TOP[i] * (1 - t) + BG_BOT[i] * t) for i in range(3)))
    grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))  # сетка чертежа, едва заметная
    gd = ImageDraw.Draw(grid)
    for x in range(0, W, 60):
        gd.line([(x, 0), (x, H)], fill=(160, 200, 255, 14))
    for y in range(0, H, 60):
        gd.line([(0, y), (W, y)], fill=(160, 200, 255, 14))
    bg.paste(grid, (0, 0), grid)
    return bg


def wrap(d, text, font, max_w):
    words, lines, cur = text.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if d.textlength(t, font=font) <= max_w:
            cur = t
        else:
            lines.append(cur)
            cur = w
    lines.append(cur)
    return lines


def caption(d, text):
    size = 64
    while True:
        f = ImageFont.truetype(FONT, size)
        lines = wrap(d, text, f, W - 140)
        if len(lines) <= 2 or size <= 40:
            break
        size -= 2
    lh = int(size * 1.25)
    y = (IY - lh * len(lines)) // 2 - 6
    for ln in lines:
        tw = d.textlength(ln, font=f)
        d.text(((W - tw) / 2, y), ln, font=f, fill=TEXT)
        y += lh
    d.rounded_rectangle([W / 2 - 50, IY - 34, W / 2 + 50, IY - 26], radius=4, fill=GOLD)


for lang, folder in LANGS.items():
    out = os.path.join(STORE, folder, "phone")
    os.makedirs(out, exist_ok=True)
    for k, name in enumerate(SHOTS):
        raw = Image.open(os.path.join(RAW, f"{lang}_{name}.png")).convert("RGB")
        assert raw.size == (900, 1600), raw.size
        img = background()
        d = ImageDraw.Draw(img)
        caption(d, CAPTIONS[lang][k])
        mask = Image.new("L", raw.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, 899, 1599], radius=36, fill=255)
        d.rounded_rectangle([IX - 6, IY - 6, IX + 905, IY + 1605], radius=42, fill=(8, 16, 26))
        img.paste(raw, (IX, IY), mask)
        img.save(os.path.join(out, f"{name}.png"))
    print(lang, "ok")
