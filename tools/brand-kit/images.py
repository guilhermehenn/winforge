# As imagens do Brand Kit que saem do navegador (o Chromium do Playwright): as das redes e a folha das cores.
import os

from playwright.sync_api import sync_playwright

from common import BRAND, CORE, GLOW, HEX, SITE, cmyk, contrast, rgb

TAGLINE = {
    "pt": ("Cuide do seu PC com Windows num lugar só.", "Limpa, repara, atualiza e avisa antes do problema."),
    "en": ("Take care of your Windows PC in one place.", "Cleans, repairs, updates and warns you before trouble."),
    "es": ("Cuida tu PC con Windows en un solo lugar.", "Limpia, repara, actualiza y avisa antes del problema."),
}

# As capas mostram só a assinatura e a frase, em duas linhas: no celular, a imagem aparece com um quarto da largura, e
# a linha de baixo das imagens de compartilhamento ficaria com 6 px.
COVER_TITLE = {"pt": "Cuide do seu PC com Windows<br>num lugar só."}

BASE_CSS = f"""
:root {{ --grafite:{HEX['grafite']}; --escuro:{HEX['fundo-escuro']}; --claro:{HEX['fundo-claro']}; --osso:{HEX['osso']};
        --tinta:{HEX['tinta']}; --forja:{HEX['forja']}; --brasa:{HEX['brasa']}; --muted-d:#B6BCBA; --muted-l:#525859;
        --track:#363D3E; }}
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
html, body {{ font-family: "Inter", sans-serif; -webkit-font-smoothing: antialiased; }}
h1, h2, h3, .display {{ font-family: "Inter Display", "Inter", sans-serif; font-weight: 700; letter-spacing: -0.02em; }}
.glow {{ position: absolute; inset: 0; background: {GLOW}; }}
.bars {{ display: flex; gap: 8px; }}
.bars i {{ display: block; width: 48px; height: 10px; border-radius: 4px; background: var(--track); }}
.bars i.on {{ background: var(--forja); }}
"""


def bars(filled=10, width=48, height=10, gap=8):
    items = "".join(f'<i class="{"on" if k < filled else ""}" style="width:{width}px;height:{height}px;'
                    f'border-radius:{max(2, height * 0.4):.0f}px;"></i>' for k in range(10))
    return f'<div class="bars" style="gap:{gap}px">{items}</div>'


def page_html(css, body, w, h, lang="pt-BR"):
    return (f'<!doctype html><html lang="{lang}"><head><meta charset="utf-8"><style>{BASE_CSS}\n'
            f'html,body{{width:{w}px;height:{h}px;overflow:hidden}}{css}</style></head><body>{body}</body></html>')


def social(logo, lang, w, h, kind):
    title, sub = TAGLINE[lang]
    lock = f"file://{logo}/assinatura/winforge-assinatura-fundo-escuro.svg"
    if kind == "og":  # 1200 x 630 e o GitHub (1280 x 640): a assinatura, a frase, a linha e o endereço
        css = f"""body{{background:var(--escuro);color:var(--osso);position:relative}}
        .wrap{{position:absolute;inset:0;padding:{int(h * 0.12)}px {int(w * 0.075)}px;display:flex;flex-direction:column;justify-content:space-between;align-items:flex-start}}
        .wrap .foot{{align-self:stretch}}
        .lock{{height:{int(h * 0.105)}px}}
        h1{{font-size:{int(h * 0.105)}px;line-height:1.08;max-width:{int(w * 0.78)}px}}
        p{{font-size:{int(h * 0.05)}px;color:var(--muted-d);margin-top:{int(h * 0.035)}px}}
        .foot{{display:flex;justify-content:space-between;align-items:center;font-size:{int(h * 0.034)}px;color:var(--muted-d)}}"""
        body = (f'<div class="glow"></div><div class="wrap"><img class="lock" src="{lock}" alt="WinForge">'
                f'<div><h1>{title}</h1><p>{sub}</p></div>'
                f'<div class="foot"><span>{SITE}</span>{bars(10, 34, 7, 6)}</div></div>')
    elif kind == "avatar":  # 1080 x 1080: a bigorna no grafite, dentro do círculo do recorte
        css = "body{background:var(--grafite);display:flex;align-items:center;justify-content:center} img{width:56%}"
        body = f'<img src="file://{logo}/simbolo/winforge-simbolo-fundo-escuro.svg" alt="WinForge">'
    else:  # as capas: o bloco no centro da área que todo aparelho mostra
        cx, cy, lock_h, size, gap = {
            # o perfil do LinkedIn (1584 x 396): a foto cobre o canto de baixo à esquerda, e o celular corta os lados
            "linkedin": (880, 198, 52, 58, 22),
            # o X (1500 x 500): até 60 px em cima e embaixo podem sumir, e a foto fica embaixo à esquerda
            "x": (870, 235, 56, 58, 24),
            # a página do LinkedIn (desenhada em 1512 x 252 e gravada em 4200 x 700): o logo da página fica embaixo à esquerda
            "linkedin-page": (800, 126, 44, 44, 16),
        }[kind]
        text = title if kind == "linkedin-page" else COVER_TITLE.get(lang, title)
        css = f"""body{{background:var(--escuro);color:var(--osso);position:relative}}
        .wrap{{position:absolute;left:{cx}px;top:{cy}px;transform:translate(-50%,-50%);display:flex;flex-direction:column;align-items:center;text-align:center;white-space:nowrap}}
        .lock{{height:{lock_h}px;margin-bottom:{gap}px}} h1{{font-size:{size}px;line-height:1.08}}"""
        body = f'<div class="glow"></div><div class="wrap"><img class="lock" src="{lock}" alt="WinForge"><h1>{text}</h1></div>'
    return page_html(css, body, w, h, {"pt": "pt-BR", "en": "en", "es": "es"}[lang])


def palette_sheet():
    w, h = 1600, 1000
    cards = ""
    for _, n, hx, _ in CORE:
        fg = "#FFFFFF" if contrast("#FFFFFF", hx) >= contrast(HEX["tinta"], hx) else HEX["tinta"]
        r, g, b = rgb(hx)
        c, m, y, k = cmyk(hx)
        cards += (f'<div class="sw" style="background:{hx};color:{fg}"><b>{n}</b><span>{hx}</span>'
                  f'<span>RGB {r} {g} {b}</span><span>CMYK {c} {m} {y} {k} (aprox.)</span></div>')
    st = ""
    for e in BRAND["estado"]:
        st += (f'<div class="st"><span class="dot" style="background:{e["claro"]}"></span><span class="dot" style="background:{e["escuro"]}"></span>'
               f'<b>{e["nome"]}</b><span>{e["claro"]} claro · {e["escuro"]} escuro</span></div>')
    css = """body{background:#F5F6F6;color:#1B1E1F;padding:64px}
    h1{font-size:44px;margin-bottom:8px} .sub{color:#525859;font-size:18px;margin-bottom:36px}
    .grid{display:grid;grid-template-columns:repeat(4,1fr);gap:18px}
    .sw{height:230px;border-radius:14px;padding:22px;display:flex;flex-direction:column;justify-content:flex-end;gap:4px;font-size:15px;
        box-shadow:inset 0 0 0 1px rgba(0,0,0,.08)}
    .sw b{font-size:22px;margin-bottom:6px}
    .stat{display:flex;gap:40px;margin-top:36px}
    .st{display:flex;align-items:center;gap:10px;font-size:16px} .st b{margin-left:6px}
    .dot{width:22px;height:22px;border-radius:50%;display:inline-block;box-shadow:inset 0 0 0 1px rgba(0,0,0,.1)}"""
    body = (f'<h1>As cores do WinForge</h1><div class="sub">O laranja só no que pede ação. O resto é grafite e osso.</div>'
            f'<div class="grid">{cards}</div><div class="stat">{st}</div>')
    return page_html(css, body, w, h)


def build(kit, work):
    logo = os.path.join(kit, "01-logo")
    soc = os.path.join(kit, "05-redes-sociais")
    os.makedirs(soc, exist_ok=True)
    os.makedirs(work, exist_ok=True)
    # nome, HTML, largura e altura da página e a escala (o arquivo sai com a largura x escala)
    jobs = [(f"compartilhamento-site-1200x630-{lang}.png", social(logo, lang, 1200, 630, "og"), 1200, 630, 1)
            for lang in ("pt", "en", "es")]
    jobs += [
        ("github-social-preview-1280x640.png", social(logo, "pt", 1280, 640, "og"), 1280, 640, 1),
        ("linkedin-capa-1584x396.png", social(logo, "pt", 1584, 396, "linkedin"), 1584, 396, 1),
        ("linkedin-capa-pagina-4200x700.png", social(logo, "pt", 1512, 252, "linkedin-page"), 1512, 252, 4200 / 1512),
        ("x-capa-1500x500.png", social(logo, "pt", 1500, 500, "x"), 1500, 500, 1),
        ("perfil-1080x1080.png", social(logo, "pt", 1080, 1080, "avatar"), 1080, 1080, 1),
    ]
    with sync_playwright() as p:
        browser = p.chromium.launch()
        for name, html, w, h, scale in jobs + [("winforge-paleta.png", palette_sheet(), 1600, 1000, 1)]:
            f = os.path.join(work, name + ".html")
            with open(f, "w", encoding="utf-8") as fh:
                fh.write(html)
            pg = browser.new_page(viewport={"width": w, "height": h}, device_scale_factor=scale)
            pg.goto("file://" + f)
            pg.wait_for_timeout(250)
            dest = os.path.join(kit, "02-cores", name) if name == "winforge-paleta.png" else os.path.join(soc, name)
            pg.screenshot(path=dest, full_page=False)
            pg.close()
        browser.close()
