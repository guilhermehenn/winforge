# O nome "WinForge" em contornos (Inter Display Bold, SIL OFL 1.1), com o kerning do GPOS, e os traços da bigorna com a
# transformação do ícone aplicada (sem <g transform>), para os arquivos da marca.
import os
import re

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

from common import INTER_DIR, anvil_paths

FONT = os.path.join(INTER_DIR, "InterDisplay-Bold.otf")


def _pair_adjust(gpos, left, right):
    """O ajuste horizontal (XAdvance do primeiro glifo) do kerning entre dois glifos, pelas lookups do recurso kern."""
    total = 0
    lookup_ids = set()
    for fr in gpos.FeatureList.FeatureRecord:
        if fr.FeatureTag == "kern":
            lookup_ids.update(fr.Feature.LookupListIndex)
    for li in sorted(lookup_ids):
        lookup = gpos.LookupList.Lookup[li]
        for st in lookup.SubTable:
            if lookup.LookupType == 9:
                st = st.ExtSubTable
            if getattr(st, "LookupType", 2) != 2 and lookup.LookupType not in (2, 9):
                continue
            cov = st.Coverage.glyphs
            if left not in cov:
                continue
            if st.Format == 1:
                ps = st.PairSet[cov.index(left)]
                for rec in ps.PairValueRecord:
                    if rec.SecondGlyph == right and rec.Value1 is not None:
                        total += getattr(rec.Value1, "XAdvance", 0) or 0
                        return total
            elif st.Format == 2:
                c1 = st.ClassDef1.classDefs.get(left, 0)
                c2 = st.ClassDef2.classDefs.get(right, 0)
                rec = st.Class1Record[c1].Class2Record[c2]
                if rec.Value1 is not None:
                    v = getattr(rec.Value1, "XAdvance", 0) or 0
                    if v:
                        return total + v
    return total


def wordmark(text="WinForge", size=100.0, tracking=-0.01):
    """Devolve (d, largura, altura das maiúsculas) com o texto em contornos, em px, para a fonte em 'size' px.
    A origem é a linha de base no x = 0; y cresce para baixo (SVG)."""
    f = TTFont(FONT)
    upm = f["head"].unitsPerEm
    gs = f.getGlyphSet()
    cmap = f.getBestCmap()
    gpos = f["GPOS"].table
    names = [cmap[ord(c)] for c in text]
    scale = size / upm
    x = 0.0
    pen = SVGPathPen(gs)
    for i, g in enumerate(names):
        tp = TransformPen(pen, (scale, 0, 0, -scale, x, 0))
        gs[g].draw(tp)
        adv = gs[g].width
        if i + 1 < len(names):
            adv += _pair_adjust(gpos, g, names[i + 1])
            adv += tracking * upm
        x += adv * scale
    cap = f["OS/2"].sCapHeight * scale
    return pen.getCommands(), x, cap


# A bigorna: os traços de assets/WinForge.svg e a transformação dela no ícone, scale(.9) e translate(-36 -88).
FACE_D, BODY_D = anvil_paths()


def transform_path(d, sx, tx, ty, nd=2):
    """Aplica x' = sx*x + tx, y' = sx*y + ty a um caminho só com comandos absolutos (M L H V Q C Z)."""
    tokens = re.findall(r"[MLHVQCZ]|-?\d+(?:\.\d+)?", d)
    out = []
    cmd = None
    i = 0

    def fmt(v):
        return (f"{v:.{nd}f}").rstrip("0").rstrip(".")

    while i < len(tokens):
        t = tokens[i]
        if t.isalpha():
            cmd = t
            out.append(t)
            i += 1
            continue
        if cmd in ("M", "L"):
            x, y = float(tokens[i]), float(tokens[i + 1])
            i += 2
            out.append(f"{fmt(sx * x + tx)} {fmt(sx * y + ty)}")
            if cmd == "M":
                cmd = "L"
        elif cmd == "H":
            out.append(fmt(sx * float(t) + tx))
            i += 1
        elif cmd == "V":
            out.append(fmt(sx * float(t) + ty))
            i += 1
        elif cmd in ("Q", "C"):
            n = 4 if cmd == "Q" else 6
            vals = [float(v) for v in tokens[i:i + n]]
            i += n
            out.append(" ".join(f"{fmt(sx * vals[k] + tx)} {fmt(sx * vals[k + 1] + ty)}" for k in range(0, n, 2)))
        else:
            raise ValueError(cmd)
    s = " ".join(out)
    return re.sub(r" ?([MLHVQCZ]) ?", r"\1", s)


def anvil(scale=1.0, tx=0.0, ty=0.0):
    """Os dois traços da bigorna no sistema do ícone de 1024 (com o scale(.9) translate(-36 -88) do SVG aplicados),
    depois escalados e deslocados."""
    s = 0.9 * scale
    return (transform_path(FACE_D, s, (-36) * scale + tx, (-88) * scale + ty),
            transform_path(BODY_D, s, (-36) * scale + tx, (-88) * scale + ty))


# A caixa da bigorna no ícone de 1024: x de 0.9*242-36 a 0.9*975-36; y de 0.9*454-88 a 0.9*877-88.
ANVIL_BOX = (0.9 * 242 - 36, 0.9 * 454 - 88, 0.9 * 975 - 36, 0.9 * 877 - 88)
