# Os arquivos de logo da marca (SVG), todos em contornos. Sem argumentos, regrava brand/logo/ (quando o desenho mudar);
# o Brand Kit copia os arquivos de brand/logo/, que são a origem.
import os
import sys

from common import HEX, REPO, write_text
from glyphs import ANVIL_BOX, anvil, wordmark

C = {
    "grafite": HEX["grafite"],   # o quadrado do ícone
    "bigorna": HEX["bigorna"],   # o corpo da bigorna no ícone
    "forja": HEX["forja"],       # a face da bigorna; o destaque no tema escuro
    "brasa": HEX["brasa"],       # o destaque no tema claro (texto branco por cima passa de 4,5:1)
    "osso": HEX["osso"],         # o texto no tema escuro
    "tinta": HEX["tinta"],       # o texto no tema claro
    "branco": "#FFFFFF",
    "preto": "#000000",
}


def fmt(v):
    return (f"{v:.2f}").rstrip("0").rstrip(".")


def svg(w, h, body, title="WinForge", desc=None):
    d = f"\n  <desc>{desc}</desc>" if desc else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{fmt(w)}" height="{fmt(h)}" viewBox="0 0 {fmt(w)} {fmt(h)}" '
            f'role="img" aria-label="{title}">\n  <title>{title}</title>{d}\n{body}</svg>\n')


ICON_DESC = "Bigorna branca com a face laranja sobre um quadrado grafite de cantos arredondados."


def icon(size=1024.0, margin=32.0):
    """O ícone do aplicativo: o quadrado grafite de cantos arredondados e a bigorna. margin: a borda transparente."""
    k = size / 1024
    tile = (size - 2 * margin * k)
    face, body = anvil(k)
    rect = (f'  <rect x="{fmt(margin * k)}" y="{fmt(margin * k)}" width="{fmt(tile)}" height="{fmt(tile)}" '
            f'rx="{fmt(208 * k)}" fill="{C["grafite"]}"/>\n')
    return rect + f'  <path fill="{C["forja"]}" d="{face}"/>\n  <path fill="{C["bigorna"]}" d="{body}"/>\n'


def icon_svg(full=False):
    """full: sem a borda transparente (o quadrado ocupa a caixa toda), para usar ao lado do nome."""
    if not full:
        return svg(1024, 1024, icon(), desc=ICON_DESC)
    body = f'  <rect width="960" height="960" rx="208" fill="{C["grafite"]}"/>\n'
    face, bd = anvil(1.0, -32, -32)
    body += f'  <path fill="{C["forja"]}" d="{face}"/>\n  <path fill="{C["bigorna"]}" d="{bd}"/>\n'
    return svg(960, 960, body, desc=ICON_DESC)


def symbol_paths(height, x0, y0, body_color, face_color):
    """A bigorna sozinha, com a altura dada, com o canto de cima à esquerda em (x0, y0)."""
    bx0, by0, bx1, by1 = ANVIL_BOX
    s = height / (by1 - by0)
    face, body = anvil(s, x0 - bx0 * s, y0 - by0 * s)
    return (f'  <path fill="{face_color}" d="{face}"/>\n  <path fill="{body_color}" d="{body}"/>\n', (bx1 - bx0) * s)


def symbol_svg(body_color, face_color, height=380.0):
    bx0, by0, bx1, by1 = ANVIL_BOX
    w = (bx1 - bx0) * height / (by1 - by0)
    paths, _ = symbol_paths(height, 0, 0, body_color, face_color)
    return svg(w, height, paths)


def wordmark_svg(color, size=200.0):
    d, w, cap = wordmark(size=size)
    desc = 0.24 * size  # a descida do g na Inter Display Bold fica perto de 0,24 em
    body = f'  <path fill="{color}" transform="translate(0 {fmt(cap)})" d="{d}"/>\n'
    return svg(w, cap + desc, body)


def lockup_symbol_svg(text_color, body_color, face_color, size=200.0):
    """A assinatura como na barra lateral do WinForge: a bigorna com 0,86 do tamanho da fonte, um espaço de 0,36 em e o
    nome em negrito; a bigorna centrada na altura das maiúsculas."""
    d, w, cap = wordmark(size=size)
    sym_h = size * 0.86
    bx0, by0, bx1, by1 = ANVIL_BOX
    sym_w = (bx1 - bx0) * sym_h / (by1 - by0)
    gap = 0.36 * size
    desc = 0.24 * size
    baseline = (sym_h + cap) / 2 if sym_h > cap else cap
    sym_y = baseline - cap / 2 - sym_h / 2
    paths, _ = symbol_paths(sym_h, 0, sym_y, body_color, face_color)
    text = f'  <path fill="{text_color}" transform="translate({fmt(sym_w + gap)} {fmt(baseline)})" d="{d}"/>\n'
    h = max(sym_y + sym_h, baseline + desc)
    return svg(sym_w + gap + w, h, paths + text)


def lockup_icon_svg(text_color, size=200.0):
    """O ícone do aplicativo ao lado do nome: o quadrado com 1,9 vez a altura das maiúsculas, centrado nelas."""
    d, w, cap = wordmark(size=size)
    ih = cap * 1.9
    gap = ih * 0.32
    k = ih / 960
    face, bd = anvil(k, -32 * k, -32 * k)
    desc = 0.24 * size
    baseline = ih / 2 + cap / 2
    body = (f'  <rect width="{fmt(ih)}" height="{fmt(ih)}" rx="{fmt(208 * k)}" fill="{C["grafite"]}"/>\n'
            f'  <path fill="{C["forja"]}" d="{face}"/>\n  <path fill="{C["bigorna"]}" d="{bd}"/>\n'
            f'  <path fill="{text_color}" transform="translate({fmt(ih + gap)} {fmt(baseline)})" d="{d}"/>\n')
    return svg(ih + gap + w, max(ih, baseline + desc), body)


def brand_logos():
    """Os 13 logos de brand/logo/, pelo nome do arquivo (sem .svg)."""
    return {
        "assinatura-fundo-claro": lockup_symbol_svg(C["tinta"], C["tinta"], C["brasa"]),
        "assinatura-fundo-escuro": lockup_symbol_svg(C["osso"], C["osso"], C["forja"]),
        "assinatura-preto": lockup_symbol_svg(C["preto"], C["preto"], C["preto"]),
        "assinatura-branco": lockup_symbol_svg(C["branco"], C["branco"], C["branco"]),
        "assinatura-icone-fundo-claro": lockup_icon_svg(C["tinta"]),
        "simbolo-fundo-claro": symbol_svg(C["tinta"], C["brasa"]),
        "simbolo-fundo-escuro": symbol_svg(C["bigorna"], C["forja"]),
        "simbolo-preto": symbol_svg(C["preto"], C["preto"]),
        "simbolo-branco": symbol_svg(C["branco"], C["branco"]),
        "nome-fundo-claro": wordmark_svg(C["tinta"]),
        "nome-fundo-escuro": wordmark_svg(C["osso"]),
        "nome-preto": wordmark_svg(C["preto"]),
        "nome-branco": wordmark_svg(C["branco"]),
    }


if __name__ == "__main__":
    dest = sys.argv[1] if len(sys.argv) > 1 else os.path.join(REPO, "brand", "logo")
    for name, text in brand_logos().items():
        write_text(os.path.join(dest, name + ".svg"), text, crlf=True)
    print("ok", dest)
