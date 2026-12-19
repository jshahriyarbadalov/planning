"""Баннер Google Play 1024×500 (P-19): слева значок, название и строка, справа — план
квартиры из скриншота заказа (кадр 900×1600 из tools/store_shots.gd).
    python3 tools/make_store_banner.py <кадр_заказа.png> <значок_512.png> <выход.png> ru|az|en
RGB без прозрачности (требование Google Play)."""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

shot, icon_p, out, lang = sys.argv[1:5]
TITLE = {"ru": "Планировка", "az": "Layihələndirmə", "en": "Floor Plan"}[lang]
LINE = {"ru": "Клиент приносит желания — ты планируешь квартиру",
        "az": "Müştəri istəklərini gətirir — sən mənzili planlaşdırırsan",
        "en": "The client brings wishes — you plan the flat"}[lang]
W, H = 1024, 500
FONT = "assets/fonts/NotoSans-SemiBold.ttf"
TEXT, DIM, GOLD = (242, 230, 208), (159, 182, 204), (242, 181, 68)

bg = Image.new("RGB", (W, H))
d = ImageDraw.Draw(bg)
for x in range(W):
    t = x / W
    d.line([(x, 0), (x, H)], fill=(int(28 * (1 - t) + 14 * t), int(54 * (1 - t) + 30 * t), int(82 * (1 - t) + 46 * t)))
# план справа: поле заказа из кадра 900×1600 (поле — y 330…1130)
g = Image.open(shot).convert("RGB")
board = g.crop((40, 330, 860, 1130))
board = board.resize((int(board.width * (H - 30) / board.height), H - 30), Image.LANCZOS)
bx = W - board.width - 10
fade = Image.new("L", board.size, 255)
fd = ImageDraw.Draw(fade)
for x in range(120):
    fd.line([(x, 0), (x, board.height)], fill=int(255 * x / 120))
bg.paste(board, (bx, 15), fade)
# значок с тенью
ic = Image.open(icon_p).convert("RGBA").resize((168, 168), Image.LANCZOS)
m = Image.new("L", ic.size, 0)
ImageDraw.Draw(m).rounded_rectangle([0, 0, 167, 167], radius=36, fill=255)
sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
ImageDraw.Draw(sh).rounded_rectangle([58, 66, 230, 238], radius=38, fill=(0, 0, 0, 150))
sh = sh.filter(ImageFilter.GaussianBlur(10))
bg.paste(sh, (0, 0), sh)
bg.paste(ic, (54, 58), m)
d = ImageDraw.Draw(bg)
d.text((56, 258), "МАСТЕР" if lang == "ru" else ("USTA" if lang == "az" else "MASTER"), font=ImageFont.truetype(FONT, 26), fill=GOLD)
size = 76
while True:
    f = ImageFont.truetype(FONT, size)
    if d.textlength(TITLE, font=f) <= 500 or size <= 44:
        break
    size -= 2
d.text((52, 290), TITLE, font=f, fill=TEXT)
fl = ImageFont.truetype(FONT, 26)
words, lines, cur = LINE.split(), [], ""
for w in words:
    t = (cur + " " + w).strip()
    if d.textlength(t, font=fl) <= 470:
        cur = t
    else:
        lines.append(cur)
        cur = w
lines.append(cur)
y = 300 + size + 10
for ln in lines:
    d.text((56, y), ln, font=fl, fill=DIM)
    y += 34
bg.save(out)
print(out)
