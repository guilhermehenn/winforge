# O que as partes do Brand Kit dividem: as pastas, as cores da marca, os dados da janela e as contas de cor.
import json
import os
import re
import shutil
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))

# A Inter (OTF) instalada. Outra pasta: a variável WINFORGE_INTER_DIR.
INTER_DIR = os.environ.get("WINFORGE_INTER_DIR", "/usr/share/fonts/opentype/inter")

VERSION = "1.1"
VERSION_DATE = "dezembro de 2026"
SITE = "usewinforge.com.br"

# O brilho da forja: um laranja suave que vem de baixo, à direita, nos fundos escuros. Um desenho só, usado nas imagens
# das redes, no manual e no arquivo do kit (07-elementos-graficos).
GLOW = "radial-gradient(ellipse 60% 70% at 82% 100%, rgba(244,147,103,.30), rgba(244,147,103,0) 70%)"


def read_text(path):
    with open(path, encoding="utf-8-sig") as f:
        return f.read()


def write_text(path, text, crlf=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = text.replace("\r\n", "\n")
    if crlf:
        data = data.replace("\n", "\r\n")
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(data)
    return path


# ---------------------------------------------------------------------------
# As cores da marca (brand/cores.json, a origem) e as da janela (GuiDesign.psm1, pelo Export-WinForgeDesign.ps1)
# ---------------------------------------------------------------------------

BRAND = json.loads(read_text(os.path.join(REPO, "brand", "cores.json")))
CORE = [(c["id"], c["nome"], c["hex"], c["uso"]) for c in BRAND["marca"]]
HEX = {c["id"]: c["hex"] for c in BRAND["marca"]}


def export_design(dest):
    """O que a janela desenha (cores, ícones, escala de tamanhos e o desenho do ícone), lido do próprio módulo."""
    shell = shutil.which("pwsh") or shutil.which("powershell")
    if not shell:
        raise SystemExit("O PowerShell (pwsh) é necessário para ler as cores e os ícones da janela.")
    script = os.path.join(HERE, "Export-WinForgeDesign.ps1")
    subprocess.run([shell, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script, "-Destination", dest], check=True)
    with open(dest, encoding="utf-8-sig") as f:
        return json.load(f)


# ---------------------------------------------------------------------------
# Contas de cor
# ---------------------------------------------------------------------------

def rgb(hexv):
    h = hexv.lstrip("#")
    if len(h) == 8:  # #AARRGGBB (as linhas translúcidas da janela)
        h = h[2:]
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def cmyk(hexv):
    """Aproximação sem perfil de cor (só para referência; para impressão, a gráfica faz a prova)."""
    r, g, b = [v / 255 for v in rgb(hexv)]
    k = 1 - max(r, g, b)
    if k >= 1:
        return (0, 0, 0, 100)
    c = (1 - r - k) / (1 - k)
    m = (1 - g - k) / (1 - k)
    y = (1 - b - k) / (1 - k)
    return tuple(round(v * 100) for v in (c, m, y, k))


def luminance(hexv):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = rgb(hexv)
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)


def css_color(v):
    """#AARRGGBB (o formato da janela) vira #RRGGBBAA (o do CSS)."""
    h = v.lstrip("#")
    if len(h) == 8:
        return "#" + h[2:] + h[:2]
    return v


def rgba(v):
    """Uma cor da janela como rgba() do CSS, para os traços translúcidos."""
    h = v.lstrip("#")
    if len(h) == 8:
        a = int(h[:2], 16) / 255
        r, g, b = rgb(v)
        return f"rgba({r},{g},{b},{round(a, 3)})"
    return v


# ---------------------------------------------------------------------------
# Os traços da bigorna, lidos de assets/WinForge.svg (a origem do desenho)
# ---------------------------------------------------------------------------

def anvil_paths():
    svg = read_text(os.path.join(REPO, "assets", "WinForge.svg"))
    paths = re.findall(r'<path fill="(#[0-9A-Fa-f]{6})" d="([^"]+)"', svg)
    if len(paths) != 2:
        raise SystemExit("assets/WinForge.svg deveria ter dois traços (a face e o corpo da bigorna).")
    (face_color, face), (body_color, body) = paths
    return face, body
