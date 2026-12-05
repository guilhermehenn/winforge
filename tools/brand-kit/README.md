# O Brand Kit do WinForge

Monta o `WinForge-Brand-Kit.zip`: o logo em SVG e PNG, o ícone em todos os tamanhos, as cores, a fonte, os ícones da interface, as imagens das redes, os ícones do site, os elementos gráficos e o manual da marca em PDF. Nada daqui vai no zip do WinForge.

## De onde vem cada coisa

| No kit | A origem |
|---|---|
| O logo (assinatura, símbolo e nome) | `brand/logo/*.svg`, copiados como estão |
| As cores da marca e as de estado | `brand/cores.json` |
| O ícone do programa | `assets/WinForge.svg` (o desenho) e `assets/WinForge.ico` (copiado) |
| As cores da janela, os ícones de traço e a escala de tamanhos | `modules/GuiDesign.psm1`, lidos por `Export-WinForgeDesign.ps1` |
| A fonte | a Inter instalada no sistema (OTF) |

Por isso o kit não guarda cópias: quando uma cor ou um ícone muda na janela, basta montar o kit de novo.

## Como montar

Precisa de Python 3 com os pacotes de `requirements.txt` (`fonttools`, `Pillow`, `numpy`, `pikepdf` e `playwright`) e o Chromium do Playwright, do `rsvg-convert` (librsvg), do PowerShell (`pwsh`) e da Inter em OTF (no Linux, o pacote `fonts-inter`; noutra pasta, a variável `WINFORGE_INTER_DIR`).

```bash
python -m pip install -r tools/brand-kit/requirements.txt
python -m playwright install chromium

python tools/brand-kit/build.py              # grava dist/WinForge-Brand-Kit/ e dist/WinForge-Brand-Kit.zip
python tools/brand-kit/build.py --saida PASTA
```

A versão e a data do kit ficam em `common.py` (`VERSION` e `VERSION_DATE`).

## Quando o desenho muda

- **O logo:** `python tools/brand-kit/logos.py` regrava os 13 arquivos de `brand/logo/` a partir dos traços de `assets/WinForge.svg` e do nome em Inter Display Bold.
- **O ícone do programa:** `python tools/brand-kit/icon.py` regrava `assets/WinForge.ico` (10 tamanhos; até 48 px, a face laranja numa faixa de 2 px e a borda do quadrado em pixels inteiros).

Os dois saem iguais, byte a byte, aos arquivos de hoje: rodar sem mudar o desenho não muda nada.

## Os arquivos

| Arquivo | O que faz |
|---|---|
| `build.py` | Monta tudo, escreve o `LEIA-ME.txt` e o zip |
| `common.py` | As pastas, a versão, as cores da marca, o brilho da forja e as contas de cor e de contraste |
| `Export-WinForgeDesign.ps1` | Grava em JSON o que a janela desenha |
| `glyphs.py` | O nome em contornos e os traços da bigorna |
| `logos.py` | Os SVG do logo e do ícone |
| `icon.py` | O `.ico` e os PNG do ícone |
| `kit.py` | Os logos, as cores, a fonte, os ícones da interface, os arquivos do site e os elementos gráficos |
| `images.py` | As imagens das redes e a folha das cores, pelo Chromium |
| `manual.py` | O manual da marca em PDF, pelo Chromium |
| `ofl.txt` | O texto da licença da Inter (SIL Open Font License 1.1), que vai junto da fonte |
| `requirements.txt` | Os pacotes de Python que o kit usa |
