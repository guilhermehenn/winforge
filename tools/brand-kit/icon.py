# O ícone do Windows (assets/WinForge.ico) e os PNG do ícone, a partir do desenho de assets/WinForge.svg, em 10 tamanhos:
# - a borda transparente em pixels inteiros (32/1024 do quadro, arredondada para baixo), para o quadrado ter a borda nítida;
# - até 48 px, a face laranja vira uma faixa de 2 px no alto do lado direito da bigorna (no desenho, ela teria menos
#   de 1,5 px e sumiria); de 64 px para cima, o desenho é o do SVG, sem mudança.
# Até 48 px os quadros são BMP de 32 bits (o que o Windows lê em toda parte); de 64 para cima, PNG.
# Uso: python icon.py <arquivo.ico>   (sem argumento, regrava assets/WinForge.ico)
import io
import math
import os
import struct
import subprocess
import sys

import numpy as np
from PIL import Image

from common import HEX, REPO, rgb
from glyphs import BODY_D, FACE_D

SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
TILE, FACE, BODY = rgb(HEX["grafite"]), rgb(HEX["forja"]), rgb(HEX["bigorna"])


def _svg_layer(margin, what):
    """Uma camada do ícone (o quadrado, a bigorna inteira ou só a face), em branco, para medir a cobertura."""
    size = 1024 - 2 * margin
    rx, k = 208 / 960 * size, size / 960
    t = f"translate({margin} {margin}) scale({k}) translate(-32 -32) translate(-36 -88) scale(.9)"
    if what == "tile":
        body = f'<rect x="{margin}" y="{margin}" width="{size}" height="{size}" rx="{rx:.3f}" fill="#fff"/>'
    elif what == "anvil":
        body = f'<g transform="{t}"><path fill="#fff" d="{FACE_D}"/><path fill="#fff" d="{BODY_D}"/></g>'
    else:
        body = f'<g transform="{t}"><path fill="#fff" d="{FACE_D}"/></g>'
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{body}</svg>'


def _coverage(svgtext, n):
    out = subprocess.run(["rsvg-convert", "-w", str(n), "-h", str(n)], input=svgtext.encode(), capture_output=True,
                         check=True).stdout
    return np.asarray(Image.open(io.BytesIO(out)).convert("RGBA"), dtype=np.float64)[:, :, 3] / 255.0


def frame(px, ss=16):
    """O ícone em px x px, desenhado 16 vezes maior e reduzido (a média de cada bloco), com a regra dos tamanhos pequenos."""
    margin_px = math.floor(px * 32 / 1024)
    face_rows = 2 if px <= 48 else None
    n = px * ss
    margin = margin_px / px * 1024
    tile = _coverage(_svg_layer(margin, "tile"), n)
    anvil = _coverage(_svg_layer(margin, "anvil"), n)
    face = _coverage(_svg_layer(margin, "face"), n)
    color = np.zeros((n, n, 3))
    color[:] = BODY
    if face_rows:
        rows = np.where(face.max(axis=1) > 0.5)[0]
        cols = np.where(face.max(axis=0) > 0.5)[0]
        start = math.floor(rows.min() / ss + 0.25)
        band = np.zeros((n, n), dtype=bool)
        band[start * ss:(start + face_rows) * ss, cols.min():] = True
        color[band] = FACE
    else:
        color = color * (1 - face[..., None]) + np.array(FACE, float) * face[..., None]
    a = anvil[..., None]
    rgb_ = color * a + np.array(TILE, float) * (1 - a)
    alpha = np.maximum(tile, anvil)
    pre = (rgb_ * alpha[..., None]).reshape(px, ss, px, ss, 3).mean(axis=(1, 3))
    al = alpha.reshape(px, ss, px, ss).mean(axis=(1, 3))
    out = np.where(al[..., None] > 0, pre / np.maximum(al[..., None], 1e-9), 0)
    img = np.dstack([np.clip(out, 0, 255), np.clip(al * 255, 0, 255)]).round().astype(np.uint8)
    return Image.fromarray(img, "RGBA")


def _bmp_entry(im):
    w, h = im.size
    px = np.asarray(im, dtype=np.uint8)
    bgra = px[:, :, [2, 1, 0, 3]][::-1]  # de baixo para cima
    header = struct.pack("<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, w * h * 4, 0, 0, 0, 0)
    row_bytes = ((w + 31) // 32) * 4
    mask = bytearray()
    for y in range(h - 1, -1, -1):
        row = bytearray(row_bytes)
        for x in range(w):
            if px[y, x, 3] == 0:
                row[x // 8] |= 0x80 >> (x % 8)
        mask += row
    return header + bgra.tobytes() + bytes(mask)


def _png_entry(im):
    b = io.BytesIO()
    im.save(b, "PNG", optimize=True)
    return b.getvalue()


def build_ico(path, frames):
    blobs = [(s, _bmp_entry(im) if s <= 48 else _png_entry(im)) for s, im in frames]
    out = bytearray(struct.pack("<HHH", 0, 1, len(blobs)))
    off = 6 + 16 * len(blobs)
    for s, b in blobs:
        out += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(b), off)
        off += len(b)
    for _, b in blobs:
        out += b
    with open(path, "wb") as f:
        f.write(bytes(out))


if __name__ == "__main__":
    dest = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "assets", "WinForge.ico")
    build_ico(dest, [(s, frame(s)) for s in SIZES])
    print("ok", dest)
