# Os arquivos do Brand Kit que não saem do navegador: os logos, o ícone, as cores, a fonte, os ícones da interface, os
# arquivos do site e os elementos gráficos. As imagens das redes, a folha das cores e o manual saem de images.py e
# manual.py.
import json
import os
import shutil
import struct
import subprocess

from common import (BRAND, CORE, GLOW, HEX, INTER_DIR, REPO, SITE, VERSION, contrast, css_color, cmyk, read_text, rgb,
                    rgba, write_text)
from glyphs import ANVIL_BOX, anvil
from icon import build_ico, frame as ico_frame
from logos import C, icon_svg, svg

FONTS = ["Inter-Regular", "Inter-Medium", "Inter-SemiBold", "Inter-Bold", "InterDisplay-SemiBold", "InterDisplay-Bold"]

# As formas do logo: a pasta do kit e a largura do PNG de cada uma.
LOGO_FORMS = {
    "assinatura-icone": ("assinatura-com-icone", 2400),
    "assinatura": ("assinatura", 2400),
    "simbolo": ("simbolo", 1600),
    "nome": ("nome", 2400),
}

# Os pares de contraste que o manual e o JSON mostram (texto, fundo).
def contrasts(palette):
    return [
        ("Texto branco no laranja brasa (botão no claro)", "#FFFFFF", HEX["brasa"]),
        ("Texto escuro no laranja forja (botão no escuro)", palette["Dark"]["OnAccent"], HEX["forja"]),
        ("Tinta no fundo claro", HEX["tinta"], HEX["fundo-claro"]),
        ("Osso no fundo escuro", HEX["osso"], HEX["fundo-escuro"]),
        (f"Link no claro ({palette['Light']['AccentText']}) no fundo claro", palette["Light"]["AccentText"], HEX["fundo-claro"]),
        ("Laranja forja no fundo escuro", HEX["forja"], HEX["fundo-escuro"]),
        ("Laranja forja no grafite do ícone", HEX["forja"], HEX["grafite"]),
    ]


def png_from_svg(svg_path, out_path, width):
    subprocess.run(["rsvg-convert", "-w", str(width), svg_path, "-o", out_path], check=True)


def kebab(name):
    out = ""
    for ch in name:
        if ch.isupper() and out:
            out += "-"
        out += ch.lower()
    return out


# ---------------------------------------------------------------------------
# 02-cores
# ---------------------------------------------------------------------------

def colors_json(palette):
    data = {
        "nome": "WinForge",
        "versao": VERSION,
        "observacao": "CMYK aproximado, sem perfil de cor. As cores da interface vêm de modules/GuiDesign.psm1; "
                      "as com 8 dígitos (#AARRGGBB) são as linhas translúcidas da janela.",
        "marca": [{"id": i, "nome": n, "hex": h, "rgb": list(rgb(h)), "cmyk_aproximado": list(cmyk(h)), "uso": u}
                  for i, n, h, u in CORE],
        "estado": BRAND["estado"],
        "contraste_wcag": [{"par": p, "texto": a, "fundo": b, "razao": round(contrast(a, b), 2)}
                           for p, a, b in contrasts(palette)],
        "interface": {"claro": palette["Light"], "escuro": palette["Dark"]},
    }
    return json.dumps(data, ensure_ascii=False, indent=2) + "\n"


def colors_css(palette):
    """As variáveis de brand/cores.css, com os mesmos nomes, e as da interface nos dois temas."""
    lines = [f"/* As cores do WinForge (Brand Kit {VERSION}). As da marca e as de estado têm os mesmos nomes de",
             "   brand/cores.css; as da interface seguem o tema claro e o escuro, como na janela (modules/GuiDesign.psm1). */",
             ":root {"]
    for i, n, h, _ in CORE:
        lines.append(f"  --wf-{i}: {h}; /* {n} */")
    lines.append("")
    for e in BRAND["estado"]:
        lines.append(f"  --wf-{e['id']}-claro: {e['claro']}; /* {e['nome']}, no tema claro */")
        lines.append(f"  --wf-{e['id']}-escuro: {e['escuro']}; /* {e['nome']}, no tema escuro */")
    lines.append("")
    lines.append("  /* A interface no tema claro (padrão) */")
    for k in sorted(palette["Light"]):
        lines.append(f"  --wf-ui-{kebab(k)}: {css_color(palette['Light'][k])};")
    lines.append("}")
    lines.append("")
    lines.append("@media (prefers-color-scheme: dark) {")
    lines.append("  :root {")
    for k in sorted(palette["Dark"]):
        lines.append(f"    --wf-ui-{kebab(k)}: {css_color(palette['Dark'][k])};")
    lines.append("  }")
    lines.append("}")
    return "\n".join(lines) + "\n"


def gpl():
    lines = ["GIMP Palette", "Name: WinForge", "Columns: 4", "#"]
    for _, n, h, _ in CORE:
        r, g, b = rgb(h)
        lines.append(f"{r:3d} {g:3d} {b:3d}\t{n} ({h})")
    for e in BRAND["estado"]:
        for tema in ("claro", "escuro"):
            r, g, b = rgb(e[tema])
            lines.append(f"{r:3d} {g:3d} {b:3d}\t{e['nome']}, tema {tema} ({e[tema]})")
    return "\n".join(lines) + "\n"


def ase():
    """Adobe Swatch Exchange (1.0): um grupo "WinForge" com as cores da marca e as de estado, em RGB."""
    def block(btype, payload):
        return struct.pack(">HI", btype, len(payload)) + payload

    def name_bytes(s):
        return struct.pack(">H", len(s) + 1) + (s + "\0").encode("utf-16-be")

    blocks = [block(0xC001, name_bytes("WinForge"))]
    entries = [(n, h) for _, n, h, _ in CORE]
    entries += [(f"{e['nome']} (claro)", e["claro"]) for e in BRAND["estado"]]
    entries += [(f"{e['nome']} (escuro)", e["escuro"]) for e in BRAND["estado"]]
    for n, h in entries:
        r, g, b = [v / 255 for v in rgb(h)]
        blocks.append(block(0x0001, name_bytes(n) + b"RGB " + struct.pack(">fff", r, g, b) + struct.pack(">H", 2)))
    blocks.append(block(0xC002, b""))
    return b"ASEF" + struct.pack(">HHI", 1, 0, len(blocks)) + b"".join(blocks)


# ---------------------------------------------------------------------------
# 04-icones-da-interface
# ---------------------------------------------------------------------------

def interface_icon(d):
    """Um ícone de traço da janela. Na janela, o traço tem 1,5 px na tela em qualquer tamanho (New-GuiIcon); no SVG, o
    vector-effect faz o mesmo nos navegadores. Num programa que o ignore, o traço é de 1,5 na caixa de 24 (1,5 px em 24 px)."""
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" '
            'stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">\n'
            f'  <path d="{d}" vector-effect="non-scaling-stroke"/>\n</svg>\n')


# ---------------------------------------------------------------------------
# 06-site
# ---------------------------------------------------------------------------

OG_ALT = {
    "pt": "WinForge: cuide do seu PC com Windows num lugar só.",
    "en": "WinForge: take care of your Windows PC in one place.",
    "es": "WinForge: cuida tu PC con Windows en un solo lugar.",
}


def head_html():
    base = f"https://{SITE}"
    og = []
    for lang, path in (("pt", "/"), ("en", "/en/"), ("es", "/es/")):
        og.append(f"<!-- Em {path}: -->")
        og.append(f'<meta property="og:image" content="{base}/compartilhamento-site-1200x630-{lang}.png">')
        og.append('<meta property="og:image:width" content="1200">')
        og.append('<meta property="og:image:height" content="630">')
        og.append(f'<meta property="og:image:alt" content="{OG_ALT[lang]}">')
        og.append("")
    return ("<!-- Os ícones do site: copie os arquivos desta pasta para a raiz do site e estas linhas para o <head> de cada página. -->\n"
            '<link rel="icon" href="/favicon.ico" sizes="32x32">\n'
            '<link rel="icon" href="/favicon.svg" type="image/svg+xml">\n'
            '<link rel="apple-touch-icon" href="/apple-touch-icon.png">\n'
            '<link rel="manifest" href="/site.webmanifest">\n'
            f'<meta name="theme-color" content="{HEX["fundo-escuro"]}">\n'
            "\n"
            "<!-- A imagem de compartilhamento (05-redes-sociais): copie as três para a raiz do site e use, em cada página,\n"
            "     as linhas do idioma dela, junto do og:title, og:description e og:url que o site já tiver. -->\n"
            + "\n".join(og[:-1]) + "\n"
            '<meta name="twitter:card" content="summary_large_image">\n')


def site_icon(size, frac):
    """O quadro inteiro em grafite (o sistema arredonda os cantos) e a bigorna no centro, com 'frac' da largura."""
    sym_w = size * frac
    bx0, by0, bx1, by1 = ANVIL_BOX
    h = sym_w * (by1 - by0) / (bx1 - bx0)
    s = sym_w / (bx1 - bx0)
    x0 = (size - sym_w) / 2
    y0 = (size - h) / 2
    face, bd = anvil(s, x0 - bx0 * s, y0 - by0 * s)
    return svg(size, size, f'  <rect width="{size}" height="{size}" fill="{C["grafite"]}"/>\n'
                           f'  <path fill="{C["forja"]}" d="{face}"/>\n  <path fill="{C["bigorna"]}" d="{bd}"/>\n')


# ---------------------------------------------------------------------------
# 07-elementos-graficos
# ---------------------------------------------------------------------------

def ten_bars_svg(filled=8, color=None, empty=None):
    """Os dez traços da nota de saúde do Início, no dobro da janela (5 px de altura, cantos de 2 e 4 px entre eles): na
    janela, os cheios vêm na cor da nota e os vazios no trilho; aqui, no laranja forja, para os materiais da marca."""
    color = color or HEX["forja"]
    empty = empty or "#363D3E"
    w, h, gap = 48, 10, 8
    parts = "".join(f'  <rect x="{i * (w + gap)}" width="{w}" height="{h}" rx="4" fill="{color if i < filled else empty}"/>\n'
                    for i in range(10))
    return svg(10 * w + 9 * gap, h, parts, title="WinForge: os dez traços da nota")


def hero_band(width, height, start, slant, gap=12):
    """Os pontos da faixa inclinada, pela mesma regra de Get-WinForgeHeroBand (GuiDesign.psm1)."""
    bottom = max(0.0, start - max(0.0, slant))
    return {
        "points": [(start, 0.0), (width, 0.0), (width, height), (bottom, height)],
        "edge": ((start, 0.0), (bottom, height)),
        "trail": ((max(0.0, start - gap), 0.0), (max(0.0, bottom - gap), height)),
    }


def hero_band_svg(theme, palette, width=880, height=200):
    """A faixa inclinada atrás da nota, como no cartão da nota do Início (Update-GuiHeroBand): começa 216 + 45% de 216 px
    antes da borda de dentro (28 px), desce com 0,9 da altura e tem as duas linhas finas a 12 px uma da outra."""
    p = palette[theme]
    score, inset = 216, 28
    start = width - inset - score - round(0.45 * score)
    band = hero_band(width, height, start, round(0.9 * height))
    pts = " ".join(f"{x:g},{y:g}" for x, y in band["points"])
    line = rgba(p["Line"])
    (ex1, ey1), (ex2, ey2) = band["edge"]
    (tx1, ty1), (tx2, ty2) = band["trail"]
    body = (f'  <defs><clipPath id="cartao"><rect width="{width}" height="{height}" rx="8"/></clipPath></defs>\n'
            f'  <g clip-path="url(#cartao)">\n'
            f'    <rect width="{width}" height="{height}" fill="{p["Hero"]}"/>\n'
            f'    <polygon points="{pts}" fill="{p["HeroPanel"]}"/>\n'
            f'    <line x1="{ex1:g}" y1="{ey1:g}" x2="{ex2:g}" y2="{ey2:g}" stroke="{line}" stroke-width="1"/>\n'
            f'    <line x1="{tx1:g}" y1="{ty1:g}" x2="{tx2:g}" y2="{ty2:g}" stroke="{line}" stroke-width="1"/>\n'
            f'  </g>\n'
            f'  <rect x=".5" y=".5" width="{width - 1}" height="{height - 1}" rx="7.5" fill="none" stroke="{line}"/>\n')
    nome = "escuro" if theme == "Dark" else "claro"
    return svg(width, height, body, title=f"WinForge: a faixa inclinada, no tema {nome}")


def glow_svg(width=1920, height=1080):
    """O brilho da forja num fundo escuro: a elipse do GLOW (60% x 70%, no ponto 82% x 100%, do laranja forja a 30% até
    sumir a 70% do raio)."""
    r, g, b = rgb(HEX["forja"])
    cx, cy, rx, ry = 0.82 * width, height, 0.60 * width, 0.70 * height
    body = (f'  <defs><radialGradient id="brilho" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" '
            f'gradientTransform="translate({cx:g} {cy:g}) scale({rx:g} {ry:g})">\n'
            f'    <stop offset="0" stop-color="rgb({r},{g},{b})" stop-opacity=".3"/>\n'
            f'    <stop offset=".7" stop-color="rgb({r},{g},{b})" stop-opacity="0"/>\n'
            f'  </radialGradient></defs>\n'
            f'  <rect width="{width}" height="{height}" fill="{HEX["fundo-escuro"]}"/>\n'
            f'  <rect width="{width}" height="{height}" fill="url(#brilho)"/>\n')
    return svg(width, height, body, title="WinForge: o brilho da forja")


def glow_css():
    return (f"/* O brilho da forja (Brand Kit {VERSION}): um laranja suave vindo de baixo, à direita, só em fundos escuros.\n"
            "   É o mesmo das imagens das redes e do manual. */\n"
            ":root {\n"
            f"  --wf-brilho-da-forja: {GLOW};\n"
            "}\n\n"
            ".wf-brilho-da-forja {\n"
            f"  background-color: {HEX['fundo-escuro']};\n"
            "  background-image: var(--wf-brilho-da-forja);\n"
            "}\n")


# ---------------------------------------------------------------------------
# Montagem
# ---------------------------------------------------------------------------

def build(kit, design):
    palette = design["Palettes"]
    if os.path.isdir(kit):
        shutil.rmtree(kit)
    os.makedirs(kit)
    out = lambda *p: os.path.join(kit, *p)

    # 01-logo: os SVG de brand/logo/ (a origem), com o PNG de cada um, e o ícone
    logo_dir = os.path.join(REPO, "brand", "logo")
    for name in sorted(os.listdir(logo_dir)):
        if not name.endswith(".svg"):
            continue
        base = name[:-4]
        form = next(k for k in LOGO_FORMS if base.startswith(k + "-"))
        folder, width = LOGO_FORMS[form]
        dest = write_text(out("01-logo", folder, f"winforge-{base}.svg"), read_text(os.path.join(logo_dir, name)))
        png_from_svg(dest, dest[:-4] + ".png", width)

    write_text(out("01-logo", "icone", "winforge-icone.svg"), icon_svg())
    write_text(out("01-logo", "icone", "winforge-icone-sem-margem.svg"), icon_svg(full=True))
    for s in (16, 24, 32, 48, 64, 128, 256):
        ico_frame(s).save(out("01-logo", "icone", f"winforge-icone-{s}.png"))  # os pequenos com a face de 2 px, como no .ico
    for s in (512, 1024):
        png_from_svg(out("01-logo", "icone", "winforge-icone.svg"), out("01-logo", "icone", f"winforge-icone-{s}.png"), s)
    shutil.copy(os.path.join(REPO, "assets", "WinForge.ico"), out("01-logo", "icone", "winforge.ico"))

    # 02-cores (a folha das cores sai de images.py)
    write_text(out("02-cores", "winforge-cores.json"), colors_json(palette))
    write_text(out("02-cores", "winforge-cores.css"), colors_css(palette))
    write_text(out("02-cores", "winforge-cores.gpl"), gpl())
    with open(out("02-cores", "winforge-cores.ase"), "wb") as f:
        f.write(ase())

    # 03-tipografia
    os.makedirs(out("03-tipografia", "Inter"))
    for name in FONTS:
        shutil.copy(os.path.join(INTER_DIR, f"{name}.otf"), out("03-tipografia", "Inter"))
    write_text(out("03-tipografia", "Inter", "OFL.txt"),
               "Copyright (c) 2016-2023 The Inter Project Authors (https://github.com/rsms/inter)\n\n"
               "This Font Software is licensed under the SIL Open Font License, Version 1.1.\n"
               "This license is copied below, and is also available with a FAQ at: https://openfontlicense.org\n\n"
               + read_text(os.path.join(os.path.dirname(__file__), "ofl.txt")))

    # 04-icones-da-interface
    for name, d in sorted(design["Icons"].items()):
        write_text(out("04-icones-da-interface", f"{name}.svg"), interface_icon(d))

    # 06-site
    os.makedirs(out("06-site"), exist_ok=True)
    build_ico(out("06-site", "favicon.ico"), [(s, ico_frame(s)) for s in (16, 32, 48)])
    write_text(out("06-site", "favicon.svg"), icon_svg())
    for name, size, frac in (("apple-touch-icon.png", 180, 0.62), ("icon-maskable-512.png", 512, 0.56)):
        tmp = write_text(out("06-site", "_tmp.svg"), site_icon(size, frac))
        png_from_svg(tmp, out("06-site", name), size)
        os.remove(tmp)
    for s in (192, 512):
        png_from_svg(out("06-site", "favicon.svg"), out("06-site", f"icon-{s}.png"), s)
    write_text(out("06-site", "site.webmanifest"), json.dumps({
        "name": "WinForge",
        "short_name": "WinForge",
        "icons": [
            {"src": "/icon-192.png", "sizes": "192x192", "type": "image/png"},
            {"src": "/icon-512.png", "sizes": "512x512", "type": "image/png"},
            {"src": "/icon-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"},
        ],
        "theme_color": HEX["fundo-escuro"],
        "background_color": HEX["fundo-escuro"],
        "display": "browser",
    }, ensure_ascii=False, indent=2) + "\n")
    write_text(out("06-site", "no-head-do-site.html"), head_html())

    # 07-elementos-graficos
    write_text(out("07-elementos-graficos", "winforge-dez-tracos.svg"), ten_bars_svg(empty=palette["Dark"]["Track"]))
    write_text(out("07-elementos-graficos", "winforge-faixa-inclinada-escuro.svg"), hero_band_svg("Dark", palette))
    write_text(out("07-elementos-graficos", "winforge-faixa-inclinada-claro.svg"), hero_band_svg("Light", palette))
    write_text(out("07-elementos-graficos", "winforge-brilho-da-forja.svg"), glow_svg())
    write_text(out("07-elementos-graficos", "winforge-brilho-da-forja.css"), glow_css())
