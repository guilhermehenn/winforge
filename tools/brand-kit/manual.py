# O manual da marca do WinForge (PDF, A4 deitado), montado em HTML e impresso pelo Chromium do Playwright.
# A Inter vai para o PDF como TrueType (convertida da OTF aqui): com a OTF, o Chromium grava as letras como Type 3, que
# alguns leitores e gráficas desenham mal. O PDF sai marcado (com a estrutura para leitores de tela), com os marcadores
# das páginas, o título, o autor e o idioma.
import os
import re

import pikepdf
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont, newTable
from playwright.sync_api import sync_playwright

from common import CORE, GLOW, INTER_DIR, SITE, VERSION, VERSION_DATE, cmyk, contrast, rgb
from kit import contrasts
from logos import C, lockup_symbol_svg

TITLE = "WinForge · Manual da marca"

# As fontes do manual: o nome que o CSS usa, o arquivo da Inter e o peso.
FACES = [("WF Inter", "Inter-Regular", 400), ("WF Inter", "Inter-Medium", 500), ("WF Inter", "Inter-SemiBold", 600),
         ("WF Inter", "Inter-Bold", 700), ("WF Inter Display", "InterDisplay-SemiBold", 600),
         ("WF Inter Display", "InterDisplay-Bold", 700)]


def otf_to_ttf(src, dst, max_err=1.0):
    """Os contornos cúbicos da OTF (CFF) viram quadráticos (glyf), com o mesmo nome, as mesmas medidas e o kerning."""
    font = TTFont(src)
    order = font.getGlyphOrder()
    glyph_set = font.getGlyphSet()
    glyf = newTable("glyf")
    glyf.glyphOrder = order
    glyf.glyphs = {}
    for name in order:
        pen = TTGlyphPen(glyph_set)
        glyph_set[name].draw(Cu2QuPen(pen, max_err, reverse_direction=True))
        glyf.glyphs[name] = pen.glyph()
    font["loca"] = newTable("loca")
    font["glyf"] = glyf
    del font["CFF "]
    if "VORG" in font:
        del font["VORG"]
    font["head"].glyphDataFormat = 0
    maxp = font["maxp"]
    maxp.tableVersion = 0x00010000
    for field in ("maxZones", "maxTwilightPoints", "maxStorage", "maxFunctionDefs", "maxInstructionDefs",
                  "maxStackElements", "maxSizeOfInstructions", "maxComponentElements"):
        setattr(maxp, field, 1 if field == "maxZones" else 0)
    post = font["post"]
    post.formatType = 2.0
    post.extraNames = []
    post.mapping = {}
    post.glyphOrder = order
    font.sfntVersion = "\x00\x01\x00\x00"
    font.save(dst)


def font_css(work):
    os.makedirs(os.path.join(work, "fontes"), exist_ok=True)
    rules = []
    for family, name, weight in FACES:
        ttf = os.path.join(work, "fontes", name + ".ttf")
        if not os.path.exists(ttf):
            otf_to_ttf(os.path.join(INTER_DIR, name + ".otf"), ttf)
        rules.append(f'@font-face {{ font-family: "{family}"; font-weight: {weight}; font-style: normal; '
                     f'src: url("file://{ttf}") format("truetype"); }}')
    return "\n".join(rules)


CSS = """
@page { size: 297mm 210mm; margin: 0; }
:root { --grafite:#17191F; --escuro:#171A1C; --claro:#F5F6F6; --osso:#F1EEE7; --tinta:#1B1E1F; --forja:#F49367;
        --brasa:#B9501E; --muted-d:#B6BCBA; --muted-l:#525859; --dim:#5C6465; --line:#DADDDD; --card:#FFFFFF; --track:#DDE1E1; }
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body { font-family: "WF Inter", sans-serif; color: var(--tinta); -webkit-font-smoothing: antialiased; font-size: 13px; }
h1, h2, h3, .display { font-family: "WF Inter Display", "WF Inter", sans-serif; font-weight: 700; letter-spacing: -0.02em; }
.page { width: 297mm; height: 210mm; position: relative; overflow: hidden; page-break-after: always; background: var(--claro); padding: 18mm 20mm 16mm; }
.page.dark { background: var(--escuro); color: var(--osso); }
.label { position: absolute; top: 9mm; left: 20mm; font-size: 10px; letter-spacing: .08em; text-transform: uppercase; color: var(--dim); }
.dark .label { color: var(--muted-d); }
.num { position: absolute; bottom: 9mm; right: 20mm; font-size: 10px; color: var(--dim); }
.dark .num { color: var(--muted-d); }
h2 { font-size: 34px; line-height: 1.1; margin-bottom: 6px; }
.lead { font-size: 15px; line-height: 1.5; color: var(--muted-l); max-width: 165mm; margin-bottom: 9mm; }
.dark .lead { color: var(--muted-d); }
.grid { display: grid; gap: 6mm; }
.g2 { grid-template-columns: 1fr 1fr; } .g3 { grid-template-columns: repeat(3, 1fr); } .g4 { grid-template-columns: repeat(4, 1fr); }
.card { background: var(--card); border-radius: 10px; box-shadow: inset 0 0 0 1px rgba(0,0,0,.08); padding: 7mm; }
.card h3 { font-size: 17px; margin-bottom: 6px; }
.card p, li { font-size: 12.5px; line-height: 1.5; color: var(--muted-l); }
.tile { border-radius: 10px; display: flex; align-items: center; justify-content: center; box-shadow: inset 0 0 0 1px rgba(0,0,0,.06); }
.tile.dark { background: var(--escuro); } .tile.light { background: #FFFFFF; } .tile.brasa { background: var(--brasa); }
.cap { font-size: 11.5px; color: var(--muted-l); margin-top: 3mm; line-height: 1.45; }
.dark .cap { color: var(--muted-d); }
.bars { display: flex; gap: 4px; } .bars i { display: block; width: 22px; height: 5px; border-radius: 2px; background: #363D3E; } .bars i.on { background: var(--forja); }
table { border-collapse: collapse; width: 100%; font-size: 12px; }
td, th { text-align: left; padding: 7px 8px; border-bottom: 1px solid var(--line); vertical-align: top; }
th { font-size: 11px; color: var(--dim); font-weight: 600; text-transform: uppercase; letter-spacing: .05em; }
.dot { display: inline-block; width: 12px; height: 12px; border-radius: 50%; vertical-align: -2px; margin-right: 6px; box-shadow: inset 0 0 0 1px rgba(0,0,0,.12); }
.x { position: absolute; top: 8px; right: 10px; width: 22px; height: 22px; border-radius: 50%; background: #C42B1C; color: #fff;
     font-weight: 700; display: flex; align-items: center; justify-content: center; font-size: 13px; }
.ok { position: absolute; top: 8px; right: 10px; width: 22px; height: 22px; border-radius: 50%; background: #0F7B0F; color: #fff;
     font-weight: 700; display: flex; align-items: center; justify-content: center; font-size: 13px; }
.mono { font-feature-settings: "tnum" 1; font-size: 11.5px; }
"""


def page(n, label, body, dark=False):
    cls = "page dark" if dark else "page"
    lab = f'<div class="label">{label}</div>' if label else ""
    return f'<section class="{cls}">{lab}{body}<div class="num">WinForge · Manual da marca · {n}</div></section>'


def bars(on=10, w=22, h=5, gap=4):
    return ('<div class="bars" style="gap:%dpx">' % gap +
            "".join(f'<i class="{"on" if k < on else ""}" style="width:{w}px;height:{h}px"></i>' for k in range(10)) + "</div>")


def build_html(kit, work, design):
    """O HTML das 15 páginas, com as imagens tiradas do kit montado (kit) e as cores e ícones da janela (design)."""
    L = f"file://{kit}/01-logo"
    ICONS = f"file://{kit}/04-icones-da-interface"
    SOC = f"file://{kit}/05-redes-sociais"
    SITEDIR = f"file://{kit}/06-site"
    ELEM = f"file://{kit}/07-elementos-graficos"
    PALETTE = design["Palettes"]
    RAMP = design["TypeRamp"]
    n_colors = len(PALETTE["Light"])
    n_icons = len(design["Icons"])
    os.makedirs(work, exist_ok=True)
    # um logo errado de propósito, para a página do que não fazer
    with open(os.path.join(work, "errado-face-azul.svg"), "w", encoding="utf-8") as f:
        f.write(lockup_symbol_svg(C["tinta"], C["tinta"], "#2F6FEB"))
    P = []

    # 1. Capa
    P.append(f'''<section class="page dark" style="padding:0">
      <div style="position:absolute;inset:0;background:{GLOW}"></div>
      <div style="position:absolute;left:22mm;top:24mm"><img src="{L}/assinatura/winforge-assinatura-fundo-escuro.svg" style="height:16mm"></div>
      <div style="position:absolute;left:22mm;bottom:30mm">
        <h1 style="font-size:64px;line-height:1.02">Manual da marca</h1>
        <div style="font-size:16px;color:var(--muted-d);margin-top:5mm">Versão {VERSION} · {VERSION_DATE}</div>
      </div>
      <div style="position:absolute;right:22mm;bottom:31mm">{bars(10, 30, 7, 6)}</div>
    </section>''')

    # 2. A marca
    P.append(page(2, "01 · A marca", f'''
      <h2>Cuidado completo, sem sustos e sem truques.</h2>
      <p class="lead">O WinForge cuida de um PC com Windows num lugar só: limpa, repara, atualiza e avisa antes do problema.
      A marca passa o mesmo que o programa: calma, clareza e controle nas mãos de quem usa.</p>
      <div class="grid g3" style="margin-bottom:8mm">
        <div class="card"><h3>Num lugar só</h3><p>Limpeza, reparo do Windows, atualizações, rede, segurança, programas e ajustes,
        nos quatro grupos da janela: Cuidar, Consertar, Proteger e Configurar.</p></div>
        <div class="card"><h3>Avisa antes</h3><p>O monitor na bandeja avisa do disco que pode falhar, da tela azul e da versão nova,
        cada aviso com o botão do que fazer.</p></div>
        <div class="card"><h3>Dá para voltar</h3><p>Um ponto de restauração antes do Otimizar, o valor original de cada ajuste e o
        Histórico de mudanças, com o desfazer onde há volta.</p></div>
      </div>
      <div class="grid g4">
        <div><h3 style="font-size:15px">Calmo</h3><p class="cap">Não assusta para convencer. O tom é o de quem sabe o que está fazendo.</p></div>
        <div><h3 style="font-size:15px">Claro</h3><p class="cap">Palavras do dia a dia e frases curtas. A complexidade fica por trás.</p></div>
        <div><h3 style="font-size:15px">Honesto</h3><p class="cap">Diz o que faz e o que não faz. Nada de promessa de velocidade.</p></div>
        <div><h3 style="font-size:15px">Cuidadoso</h3><p class="cap">Pergunta antes do que tem peso e guarda como as coisas eram.</p></div>
      </div>'''))

    # 3. O logo
    P.append(page(3, "02 · O logo", f'''
      <h2>Três formas, uma bigorna.</h2>
      <p class="lead">A bigorna é o símbolo do WinForge: o lugar onde as coisas são consertadas. A face laranja, em cima à direita,
      é onde o metal é trabalhado, e é a única parte em cor.</p>
      <div class="grid g3">
        <div><div class="tile light" style="height:52mm"><img src="{L}/assinatura/winforge-assinatura-fundo-claro.svg" style="height:9.5mm"></div>
          <p class="cap"><b>Assinatura</b>: a forma principal, a mesma da barra lateral do WinForge. No site, nos materiais e onde
          o nome precisa aparecer.</p></div>
        <div><div class="tile light" style="height:52mm"><img src="{L}/simbolo/winforge-simbolo-fundo-claro.svg" style="height:17mm"></div>
          <p class="cap"><b>Símbolo</b>: quando o nome já está por perto ou o espaço é pequeno, como num rodapé ou num carimbo.</p></div>
        <div><div class="tile light" style="height:52mm"><img src="{L}/icone/winforge-icone.svg" style="height:30mm"></div>
          <p class="cap"><b>Ícone do aplicativo</b>: representa o programa no Windows (a barra de tarefas, o Menu Iniciar, o atalho)
          e no download, no avatar e no favicon. Só ele leva o quadrado grafite.</p></div>
      </div>
      <div class="card" style="margin-top:7mm;display:flex;align-items:center;gap:10mm;padding:5mm 7mm">
        <img src="{L}/assinatura-com-icone/winforge-assinatura-icone-fundo-claro.svg" style="height:12mm">
        <p class="cap" style="margin:0"><b>Assinatura com o ícone</b>, só em fundo claro: quando o ícone do programa precisa aparecer junto
        do nome, como na página de download. Num fundo escuro, o quadrado some: use a assinatura.</p>
      </div>'''))

    # 4. Construção
    P.append(page(4, "02 · O logo", f'''
      <h2>Como a bigorna é feita.</h2>
      <p class="lead">Os traços são os mesmos no ícone, no símbolo e na barra lateral do WinForge (assets/WinForge.svg).
      Use sempre os arquivos do kit: não redesenhe nem converta de uma imagem.</p>
      <div class="grid g2" style="grid-template-columns:1.1fr 1fr;align-items:start">
        <div class="tile light" style="height:105mm;position:relative">
          <img src="{L}/icone/winforge-icone.svg" style="height:86mm">
        </div>
        <div>
          <table>
            <tr><th>Parte</th><th>Medida</th></tr>
            <tr><td>Caixa do ícone</td><td>1024 × 1024</td></tr>
            <tr><td>Quadrado grafite</td><td>960 × 960, com 32 de borda livre em volta</td></tr>
            <tr><td>Cantos do quadrado</td><td>raio 208 (21,7% do lado)</td></tr>
            <tr><td>Bigorna</td><td>90% do desenho original, centrada no quadrado</td></tr>
            <tr><td>Cores</td><td>quadrado #17191F · corpo #F3F5F7 · face #F49367</td></tr>
          </table>
          <div class="card" style="margin-top:6mm">
            <h3>Nos tamanhos pequenos</h3>
            <p>Até 48 px, a face da bigorna teria menos de 1,5 px e sumiria. No ícone do Windows e nos PNG pequenos do kit,
            ela vira uma faixa de 2 px, e o quadrado tem a borda em pixels inteiros, para ficar nítido.</p>
            <div style="display:flex;gap:6mm;align-items:end;margin-top:4mm">
              {''.join(f'<img src="{L}/icone/winforge-icone-{s}.png" style="width:{s*1.0}px;image-rendering:pixelated">' for s in (16, 24, 32, 48))}
            </div>
          </div>
        </div>
      </div>'''))

    # 5. Versões de cor
    P.append(page(5, "03 · Versões de cor", f'''
      <h2>A cor certa para cada fundo.</h2>
      <p class="lead">No fundo claro, o nome e o corpo em tinta, com a face em laranja brasa. No escuro, em osso, com a face em
      laranja forja. A versão de uma cor só serve quando a cor não aparece bem: impressão em uma cor, gravação e fundos coloridos.</p>
      <div class="grid g2">
        <div><div class="tile light" style="height:42mm"><img src="{L}/assinatura/winforge-assinatura-fundo-claro.svg" style="height:12mm"></div><p class="cap">Fundo claro</p></div>
        <div><div class="tile dark" style="height:42mm"><img src="{L}/assinatura/winforge-assinatura-fundo-escuro.svg" style="height:12mm"></div><p class="cap">Fundo escuro</p></div>
        <div><div class="tile light" style="height:42mm"><img src="{L}/assinatura/winforge-assinatura-preto.svg" style="height:12mm"></div><p class="cap">Uma cor: preto</p></div>
        <div><div class="tile brasa" style="height:42mm"><img src="{L}/assinatura/winforge-assinatura-branco.svg" style="height:12mm"></div><p class="cap">Uma cor: branco (num fundo da marca ou numa foto escura)</p></div>
      </div>'''))

    # 6. Área de proteção
    P.append(page(6, "04 · Espaço e tamanho", f'''
      <h2>Espaço em volta e tamanho mínimo.</h2>
      <p class="lead">O logo precisa de ar. Deixe livre, em volta da assinatura, pelo menos a altura das letras maiúsculas do nome
      (x). Em volta do ícone, pelo menos um quarto da largura dele.</p>
      <div class="grid g2" style="grid-template-columns:1.25fr 1fr">
        <div class="tile light" style="height:78mm">
          <div style="position:relative;padding:9mm;outline:1.5px dashed #E9B79E;outline-offset:0">
            <img src="{L}/assinatura/winforge-assinatura-fundo-claro.svg" style="height:16mm;display:block;outline:1px solid rgba(185,80,30,.35)">
            <span style="position:absolute;top:1.5mm;left:50%;font-size:11px;color:var(--brasa);font-weight:700">x</span>
            <span style="position:absolute;bottom:1.5mm;left:50%;font-size:11px;color:var(--brasa);font-weight:700">x</span>
            <span style="position:absolute;left:3mm;top:45%;font-size:11px;color:var(--brasa);font-weight:700">x</span>
            <span style="position:absolute;right:3mm;top:45%;font-size:11px;color:var(--brasa);font-weight:700">x</span>
          </div>
        </div>
        <div>
          <table>
            <tr><th>Forma</th><th>Na tela</th><th>Impresso</th></tr>
            <tr><td>Assinatura</td><td>120 px de largura</td><td>30 mm</td></tr>
            <tr><td>Símbolo</td><td>24 px de largura</td><td>8 mm</td></tr>
            <tr><td>Ícone do aplicativo</td><td>16 px (os PNG do kit)</td><td>10 mm</td></tr>
          </table>
          <p class="cap" style="margin-top:5mm">Abaixo desses tamanhos, use só o símbolo ou o ícone. Para o Windows (atalhos,
          barra de tarefas), use sempre o winforge.ico, que já tem os tamanhos de 16 a 256 px.</p>
        </div>
      </div>'''))

    # 7. O que não fazer
    def bad(content, caption, bg="light"):
        return (f'<div><div class="tile {bg}" style="height:40mm;position:relative;overflow:hidden">{content}<span class="x">×</span></div>'
                f'<p class="cap">{caption}</p></div>')
    lk = f"{L}/assinatura/winforge-assinatura-fundo-claro.svg"
    P.append(page(7, "05 · O que não fazer", f'''
      <h2>O que não fazer.</h2>
      <p class="lead">O logo só funciona se for sempre o mesmo. Use os arquivos do kit como estão.</p>
      <div class="grid g3">
        {bad(f'<img src="{lk}" style="height:10mm;width:72mm">', "Esticar ou achatar.")}
        {bad(f'<img src="file://{work}/errado-face-azul.svg" style="height:10mm">', "Trocar a cor da face ou do corpo.")}
        {bad(f'<img src="{lk}" style="height:10mm;transform:rotate(-12deg)">', "Girar ou inclinar.")}
        {bad(f'<img src="{lk}" style="height:10mm;filter:drop-shadow(3px 4px 3px rgba(0,0,0,.55))">', "Pôr sombra, contorno ou brilho.")}
        {bad(f'<div style="display:flex;align-items:center;gap:4mm"><img src="{L}/simbolo/winforge-simbolo-fundo-claro.svg" style="height:9mm"><span style="font-family:DejaVu Serif,serif;font-size:30px">WinForge</span></div>', "Escrever o nome com outra fonte.")}
        {bad(f'<div style="position:absolute;inset:0;background:repeating-linear-gradient(45deg,#8A9290 0 10px,#C9CFCD 10px 20px)"></div><img src="{lk}" style="height:10mm;position:relative">', "Usar num fundo que tira a leitura.")}
      </div>'''))

    # 8. Cores da marca
    sw = ""
    for i, n, hx, u in CORE:
        fg = "#FFFFFF" if contrast("#FFFFFF", hx) >= contrast("#1B1E1F", hx) else "#1B1E1F"
        r, g, b = rgb(hx); c, m, y, k = cmyk(hx)
        sw += (f'<div><div class="tile" style="height:30mm;background:{hx};color:{fg};align-items:flex-end;justify-content:flex-start;padding:4mm">'
               f'<b style="font-size:14px">{n}</b></div><p class="cap"><span class="mono">{hx}</span><br>RGB {r} {g} {b} · CMYK {c} {m} {y} {k}<br>{u}</p></div>')
    P.append(page(8, "06 · Cores", f'''
      <h2>As cores da marca.</h2>
      <p class="lead">Grafite e osso, com o laranja só no que pede ação: o botão principal, a face da bigorna, um destaque.
      O CMYK é aproximado; para impressão, peça a prova à gráfica.</p>
      <div class="grid g4" style="row-gap:5mm">{sw}</div>'''))

    # 9. Cores da interface e contraste
    keys = [("Window", "Fundo da janela"), ("Sidebar", "Barra lateral"), ("Card", "Cartão"), ("Text", "Texto"),
            ("Muted", "Texto discreto"), ("Accent", "Destaque"), ("AccentText", "Link"), ("Ok", "Tudo certo"),
            ("Warn", "Atenção"), ("Bad", "Problema")]
    rows = "".join(f'<tr><td>{nm}</td><td><span class="dot" style="background:{PALETTE["Light"][k]}"></span><span class="mono">{PALETTE["Light"][k]}</span></td>'
                   f'<td><span class="dot" style="background:{PALETTE["Dark"][k]}"></span><span class="mono">{PALETTE["Dark"][k]}</span></td></tr>' for k, nm in keys)
    crow = "".join(f'<tr><td>{p}</td><td class="mono">{contrast(a, b):.1f}:1</td></tr>'.replace('.', ',', 0) for p, a, b in contrasts(PALETTE))
    crow = crow.replace('.0:1', ',0:1')
    import re as _re
    crow = _re.sub(r'(\d+)\.(\d):1', r'\1,\2:1', crow)
    P.append(page(9, "06 · Cores", f'''
      <h2>As cores da interface.</h2>
      <p class="lead">A janela do WinForge tem um tema claro e um escuro (as {n_colors} cores de cada um estão em winforge-cores.json e
      winforge-cores.css). Todo texto passa de 4,5:1 sobre o fundo, como pede a WCAG 2.2.</p>
      <div class="grid g2" style="align-items:start">
        <table><tr><th>Papel</th><th>Claro</th><th>Escuro</th></tr>{rows}</table>
        <table><tr><th>Par</th><th>Contraste</th></tr>{crow}</table>
      </div>'''))

    # 10. Tipografia
    P.append(page(10, "07 · Tipografia", f'''
      <h2>Tipografia.</h2>
      <p class="lead">Na janela, a fonte do próprio Windows. No site e nos materiais, a Inter, de licença aberta, que está no kit.
      Os títulos em negrito, com as letras um pouco mais juntas; o texto em peso normal.</p>
      <div class="grid g2" style="align-items:start">
        <div class="card">
          <h3>No WinForge: Segoe UI Variable</h3>
          <p>Vem com o Windows 11 (no Windows 10, a Segoe UI). É da Microsoft e não pode ser distribuída: use-a só no programa.
          Os títulos usam a Segoe UI Variable Display em negrito.</p>
          <h3 style="margin-top:6mm">No site e nos materiais: Inter</h3>
          <p>Inter Display Bold nos títulos e no nome do logo; Inter Regular e Medium no texto. Licença SIL Open Font License 1.1
          (03-tipografia/Inter/OFL.txt): pode usar, incorporar no site e distribuir junto.</p>
        </div>
        <div>
          <div style="font-family:'WF Inter Display';font-weight:700;font-size:56px;letter-spacing:-.03em;line-height:1">92 <span style="font-size:24px;color:var(--dim)">/ 100</span></div>
          <p class="cap" style="margin:1mm 0 5mm">Display · {RAMP["Display"]:g} na janela</p>
          <div style="font-family:'WF Inter Display';font-weight:700;font-size:32px;letter-spacing:-.02em;line-height:1.1">Seu PC está em dia.</div>
          <p class="cap" style="margin:1mm 0 5mm">Título grande · {RAMP["TitleLarge"]:g}</p>
          <div style="font-family:'WF Inter Display';font-weight:700;font-size:22px;letter-spacing:-.015em">Liberar espaço</div>
          <p class="cap" style="margin:1mm 0 5mm">Título · {RAMP["Title"]:g} · Subtítulo · {RAMP["Subtitle"]:g}</p>
          <div style="font-size:14px;line-height:1.5;max-width:110mm">Temporários do usuário e do Windows e, se você quiser, a Lixeira.</div>
          <p class="cap" style="margin-top:1mm">Texto · {RAMP["Body"]:g} · Legenda · {RAMP["Caption"]:g}</p>
        </div>
      </div>'''))

    # 11. Ícones
    names = ["home", "gauge", "shield", "wrench", "disk", "pulse", "wifi", "package", "sliders", "palette", "history", "undo",
             "bell", "download", "search", "sparkles", "trash", "rocket", "restore", "lock", "key", "battery", "terminal", "check-circle"]
    grid = "".join(f'<div style="text-align:center"><div class="tile light" style="height:20mm"><img src="{ICONS}/{n}.svg" style="width:9mm"></div>'
                   f'<p class="cap mono" style="margin-top:1.5mm">{n}</p></div>' for n in names)
    P.append(page(11, "08 · Ícones", f'''
      <h2>Ícones de traço.</h2>
      <p class="lead">Os {n_icons} ícones da janela estão no kit, em SVG, numa caixa de 24 × 24, com pontas e cantos arredondados,
      em uma cor só (a do texto, ou o laranja no que pede ação). O traço tem 1,5 px na tela em qualquer tamanho, como na janela:
      os pequenos não ficam finos nem os grandes, grossos. Não misture com ícones cheios ou de outro estilo.</p>
      <div class="grid" style="grid-template-columns:repeat(8,1fr);gap:4mm">{grid}</div>'''))

    # 12. Elementos
    P.append(page(12, "09 · Elementos da marca", f'''
      <h2>Os desenhos que só o WinForge tem.</h2>
      <p class="lead">Vêm da própria janela. Use um por peça, com calma: eles acompanham o conteúdo, não disputam com ele.</p>
      <div class="grid g3">
        <div><div class="tile dark" style="height:46mm;flex-direction:column;gap:4mm">
            <div class="display" style="font-size:40px;color:var(--osso)">92 <span style="font-size:18px;color:var(--muted-d)">/ 100</span></div>
            {bars(9).replace('class="on"', f'class="on" style="background:{PALETTE["Dark"]["Ok"]}"')}</div>
          <p class="cap"><b>Os dez traços</b> da nota de saúde do Início. Na janela, os cheios vêm na cor da nota (verde, amarelo ou
          vermelho); nos materiais, podem vir em laranja forja (07-elementos-graficos).</p></div>
        <div><div class="tile dark" style="height:46mm;position:relative;overflow:hidden;padding:6mm">
            <div style="position:relative;width:100%">
              <img src="{ELEM}/winforge-faixa-inclinada-escuro.svg" style="width:100%;display:block">
              <div class="display" style="position:absolute;right:9%;top:50%;transform:translateY(-50%);font-size:28px;color:var(--osso)">92
                <span style="font-size:13px;color:var(--muted-d)">/ 100</span></div></div></div>
          <p class="cap"><b>A faixa inclinada</b> atrás da nota, com as duas linhas finas, como no cartão do Início. Fundo de
          destaques e de passagens entre partes (07-elementos-graficos, no tema claro e no escuro).</p></div>
        <div><div class="tile dark" style="height:46mm;position:relative;overflow:hidden">
            <div style="position:absolute;inset:0;background:{GLOW}"></div>
            <img src="{L}/simbolo/winforge-simbolo-fundo-escuro.svg" style="height:14mm;position:relative"></div>
          <p class="cap"><b>O brilho da forja</b>: um laranja suave vindo de baixo, à direita, nos fundos escuros. O mesmo do site
          e das imagens das redes (07-elementos-graficos, em SVG e em CSS).</p></div>
      </div>'''))

    # 13. Voz
    P.append(page(13, "10 · Como o WinForge fala", f'''
      <h2>Como o WinForge fala.</h2>
      <p class="lead">Frases curtas, palavras do dia a dia, o verbo no botão. Sem exclamação, sem superlativo e sem susto.
      O que vale para a janela vale para o site, as redes e o suporte.</p>
      <div class="grid g2" style="align-items:start">
        <div class="card" style="position:relative"><span class="ok">✓</span><h3>Diga</h3>
          <ul style="padding-left:5mm;margin-top:2mm">
            <li>Corrige num clique o que é seguro.</li>
            <li>Começa por um ponto de restauração.</li>
            <li>O Histórico de mudanças desfaz o que tem volta.</li>
            <li>Usa as ferramentas do próprio Windows.</li>
            <li>Sem conta e sem telemetria.</li>
            <li>"Programas" (e não "software"); "Limpar agora", "Reparar" no botão.</li>
          </ul></div>
        <div class="card" style="position:relative"><span class="x">×</span><h3>Evite</h3>
          <ul style="padding-left:5mm;margin-top:2mm">
            <li>"Deixa o PC 2x mais rápido": não há medição que sustente.</li>
            <li>"Remove vírus": quem verifica e remove é o Microsoft Defender.</li>
            <li>"Desfaz tudo": limpeza e programas desinstalados não voltam.</li>
            <li>"Assinado digitalmente": os scripts ainda não são.</li>
            <li>Depoimentos, notas ou números de usuários que não existem.</li>
            <li>Alarmes ("Seu PC está em perigo!") e caixa alta em frases.</li>
          </ul></div>
      </div>
      <p class="cap" style="margin-top:6mm"><b>O nome:</b> sempre WinForge, junto, com W e F maiúsculos. Nunca Winforge, WINFORGE ou Win Forge.</p>'''))

    # 14. Aplicações
    P.append(page(14, "11 · Aplicações", f'''
      <h2>Nas redes e no site.</h2>
      <p class="lead" style="margin-bottom:6mm">As imagens prontas estão em 05-redes-sociais; os ícones do site e as linhas do
      &lt;head&gt; (com as da imagem de compartilhamento), em 06-site.</p>
      <div class="grid" style="grid-template-columns:1.25fr 1fr;gap:6mm;align-items:start">
        <div><img src="{SOC}/compartilhamento-site-1200x630-pt.png" style="width:100%;border-radius:8px">
          <p class="cap">Compartilhamento do site, 1200 × 630, em português, inglês e espanhol (a imagem do og:image de cada página).</p></div>
        <div>
          <img src="{SOC}/github-social-preview-1280x640.png" style="width:100%;border-radius:8px">
          <p class="cap">Prévia do repositório no GitHub, 1280 × 640.</p>
          <div style="display:flex;gap:5mm;align-items:center;margin-top:3mm">
            <img src="{SOC}/perfil-1080x1080.png" style="width:18mm;border-radius:50%">
            <img src="{SITEDIR}/apple-touch-icon.png" style="width:13mm;border-radius:3mm">
            <img src="{SITEDIR}/icon-192.png" style="width:13mm">
            <p class="cap" style="margin:0">Foto de perfil (para o recorte redondo), o ícone da tela de início do celular e o do site.</p>
          </div>
        </div>
      </div>
      <div class="grid g3" style="margin-top:5mm;align-items:end">
        <div><img src="{SOC}/linkedin-capa-1584x396.png" style="width:100%;border-radius:6px">
          <p class="cap">Capa do perfil no LinkedIn, 1584 × 396.</p></div>
        <div><img src="{SOC}/x-capa-1500x500.png" style="width:100%;border-radius:6px">
          <p class="cap">Capa do X, 1500 × 500.</p></div>
        <div><img src="{SOC}/linkedin-capa-pagina-4200x700.png" style="width:100%;border-radius:6px">
          <p class="cap">Capa da página da empresa no LinkedIn, 4200 × 700.</p></div>
      </div>
      <p class="cap" style="margin-top:3mm">Nas capas, a assinatura e a frase ficam no meio, longe do canto da foto e das bordas que o
      celular corta. Confira cada uma no celular depois de publicar.</p>'''))

    # 15. Marcas de terceiros e o kit
    P.append(page(15, "12 · O kit", f'''
      <h2>O que está no kit.</h2>
      <div class="grid g2" style="align-items:start;margin-top:6mm">
        <table>
          <tr><th>Pasta</th><th>O que tem</th></tr>
          <tr><td>01-logo</td><td>Assinatura, símbolo, nome e ícone, em SVG e PNG; o winforge.ico do programa</td></tr>
          <tr><td>02-cores</td><td>As cores em JSON, CSS, GIMP/Inkscape (.gpl) e Adobe (.ase), e a folha das cores</td></tr>
          <tr><td>03-tipografia</td><td>A Inter (OTF) e a licença dela</td></tr>
          <tr><td>04-icones-da-interface</td><td>Os {n_icons} ícones da janela, em SVG</td></tr>
          <tr><td>05-redes-sociais</td><td>Compartilhamento do site, GitHub, as capas do LinkedIn (perfil e página) e do X, e a foto de perfil</td></tr>
          <tr><td>06-site</td><td>favicon, ícones do celular, site.webmanifest e as linhas do &lt;head&gt;, com as da imagem de compartilhamento</td></tr>
          <tr><td>07-elementos-graficos</td><td>Os dez traços, a faixa inclinada (tema claro e escuro) e o brilho da forja (SVG e CSS)</td></tr>
        </table>
        <div class="card">
          <h3>Marcas de terceiros</h3>
          <p>Windows, Microsoft Defender e Windows Update são marcas da Microsoft. Use os nomes só para dizer o que o WinForge faz,
          sem o logotipo nem as cores do Windows junto da marca. O WinForge não é um produto da Microsoft.</p>
          <h3 style="margin-top:6mm">Os arquivos-fonte</h3>
          <p>Os SVG do logo e as cores da marca ficam no repositório, na pasta brand/; o kit é montado a partir deles, do ícone e da
          janela pela ferramenta tools/brand-kit. Quando a marca mudar, ela muda ali primeiro.</p>
          <p style="margin-top:6mm"><b>{SITE}</b></p>
        </div>
      </div>'''))

    html = "".join(P)
    return ('<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>' + TITLE + "</title><style>"
            + font_css(work) + CSS + "</style></head><body>" + add_alt(html) + "</body></html>")


# O texto alternativo de cada imagem, pelo arquivo (o PDF marcado leva o texto para os leitores de tela).
ALT = [
    (r"errado-face-azul", "Assinatura do WinForge com a face azul (errado)"),
    (r"assinatura-icone", "Assinatura do WinForge com o ícone"),
    (r"winforge-assinatura", "Assinatura do WinForge"),
    (r"winforge-simbolo", "Símbolo do WinForge: a bigorna"),
    (r"winforge-icone|apple-touch-icon|icon-192", "Ícone do WinForge"),
    (r"compartilhamento-site", "Imagem de compartilhamento do site"),
    (r"github-social-preview", "Prévia do repositório no GitHub"),
    (r"linkedin-capa-pagina", "Capa da página do WinForge no LinkedIn"),
    (r"linkedin-capa", "Capa do perfil no LinkedIn"),
    (r"x-capa", "Capa do X"),
    (r"perfil-1080", "Foto de perfil do WinForge"),
    (r"faixa-inclinada", "A faixa inclinada atrás da nota"),
]


def add_alt(html):
    def one(m):
        tag = m.group(0)
        if " alt=" in tag:
            return tag
        src = re.search(r'src="([^"]+)"', tag).group(1)
        icon = re.search(r"04-icones-da-interface/([a-z0-9-]+)\.svg", src)
        alt = f"Ícone {icon.group(1)}" if icon else next((text for pat, text in ALT if re.search(pat, src)), "")
        return tag[:-1] + f' alt="{alt}">'
    return re.sub(r"<img [^>]*>", one, html)


def build(kit, work, design):
    """Grava o Manual-da-marca-WinForge.pdf no kit."""
    html = build_html(kit, work, design)
    f = os.path.join(work, "manual.html")
    with open(f, "w", encoding="utf-8") as fh:
        fh.write(html)
    out = os.path.join(kit, "Manual-da-marca-WinForge.pdf")
    with sync_playwright() as p:
        browser = p.chromium.launch()
        pg = browser.new_page()
        pg.goto("file://" + f)
        pg.wait_for_timeout(500)
        pg.pdf(path=out, prefer_css_page_size=True, print_background=True, tagged=True, outline=True)
        browser.close()
    # O título, o autor, o assunto e o idioma; o leitor mostra o título no lugar do nome do arquivo.
    with pikepdf.open(out, allow_overwriting_input=True) as pdf:
        with pdf.open_metadata() as meta:
            meta["dc:title"] = TITLE
            meta["dc:creator"] = ["Guilherme Henn"]
            meta["dc:description"] = "As regras de uso da marca WinForge: o logo, as cores, a tipografia, os ícones e o tom."
            meta["dc:language"] = ["pt-BR"]
            meta["pdf:Keywords"] = "WinForge, marca, logo, cores, tipografia, Brand Kit"
        pdf.docinfo["/Title"] = TITLE
        pdf.docinfo["/Author"] = "Guilherme Henn"
        pdf.docinfo["/Subject"] = f"Manual da marca, versão {VERSION} ({VERSION_DATE})"
        pdf.docinfo["/Keywords"] = "WinForge, marca, logo, cores, tipografia, Brand Kit"
        pdf.Root.Lang = pikepdf.String("pt-BR")
        pdf.Root.ViewerPreferences = pikepdf.Dictionary(DisplayDocTitle=True)
        pdf.save(out)
    return out
