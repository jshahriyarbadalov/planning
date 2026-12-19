"""Значок «Планировки» для Google Play (P-19): тот же рисунок, что assets/icons/icon_192.png
(план квартиры: стены, четыре комнаты, окно, вход), но вектором (cairo) в любом размере.
    python3 tools/make_store_icon.py 512 store/icon_512.png
Квадрат на всю площадь — Google Play сам скругляет углы. Координаты — в сетке 192."""
import sys
import cairocffi as cairo

S = int(sys.argv[1])
OUT = sys.argv[2]


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


# [x0, y0, x1, y1] включительно, как в icon_192.png
RECTS = [
    ("142a40", 0, 0, 191, 191),    # фон
    ("dde8f3", 26, 26, 166, 166),  # стены
    ("0f2236", 34, 34, 158, 158),  # пол
    ("f3e1a6", 37, 37, 124, 93),   # гостиная
    ("f4c38e", 130, 37, 155, 93),  # кухня
    ("e7d3c1", 37, 99, 62, 155),   # прихожая
    ("c7b8ea", 68, 99, 155, 155),  # спальня
    ("8fd3ff", 52, 26, 102, 34),   # окно
    ("6bd49a", 26, 114, 34, 145),  # вход
]

surf = cairo.ImageSurface(cairo.FORMAT_RGB24, S, S)
cr = cairo.Context(surf)
k = S / 192.0
for col, x0, y0, x1, y1 in RECTS:
    cr.set_source_rgb(*hexc(col))
    cr.rectangle(x0 * k, y0 * k, (x1 - x0 + 1) * k, (y1 - y0 + 1) * k)
    cr.fill()
surf.write_to_png(OUT)
print(OUT, S)
