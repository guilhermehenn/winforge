# A marca do WinForge

O logo, as cores, as fontes e as regras de uso, num lugar só. Os arquivos desta pasta são a origem: o Brand Kit (os PNG, o ícone em todos os tamanhos, as imagens das redes, os ícones do site, os elementos gráficos e o manual da marca em PDF) é montado a partir deles, do ícone e da janela pela ferramenta [`tools/brand-kit`](../tools/brand-kit/README.md), e entregue à parte. Esta pasta não vai no zip do WinForge.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="logo/assinatura-fundo-escuro.svg">
    <img src="logo/assinatura-fundo-claro.svg" width="320" alt="WinForge: a bigorna com a face laranja e o nome">
  </picture>
</p>

## O logo

A bigorna é o símbolo do WinForge: o lugar onde as coisas são consertadas. A face, em cima à direita, é onde o metal é trabalhado, e é a única parte em cor.

| Forma | Arquivos | Quando usar |
|---|---|---|
| **Assinatura** (a bigorna e o nome) | `logo/assinatura-fundo-claro.svg`, `-fundo-escuro`, `-preto`, `-branco` | A forma principal, a mesma da barra lateral do WinForge: no site, nos materiais e onde o nome precisa aparecer |
| **Símbolo** (a bigorna sozinha) | `logo/simbolo-*.svg` | Quando o nome já está por perto ou o espaço é pequeno |
| **Nome** | `logo/nome-*.svg` | Quando a bigorna já aparece na mesma peça |
| **Assinatura com o ícone** | `logo/assinatura-icone-fundo-claro.svg` | Só em fundo claro, quando o ícone do programa precisa aparecer junto do nome (a página de download) |
| **Ícone do aplicativo** | [`../assets/WinForge.svg`](../assets/WinForge.svg) e `../assets/WinForge.ico` | O programa no Windows (a barra de tarefas, o Menu Iniciar, o atalho), o download, o avatar e o favicon. Só ele leva o quadrado grafite |

- **Os traços da bigorna** são os mesmos em `assets/WinForge.svg`, em `Get-WinForgeLogoDrawing` (`GuiDesign.psm1`) e no logotipo da barra lateral (`gui/MainWindow.xaml`). Mudou um, mudam os outros.
- **O nome** está em contornos (Inter Display Bold), e os arquivos não dependem da fonte.
- **O ícone do Windows** (`assets/WinForge.ico`) tem 10 tamanhos, de 16 a 256 px. Até 48 px, a face, que teria menos de 1,5 px, vira uma faixa de 2 px, e o quadrado tem a borda em pixels inteiros, para ficar nítido; de 64 px para cima, é o desenho do SVG.
- **As cores certas para cada fundo:** no claro, a tinta, com a face em laranja brasa; no escuro, o osso, com a face em laranja forja. As versões de uma cor só (preto e branco) são para quando a cor não aparece bem: impressão em uma cor, gravação e fundos coloridos.

**Espaço e tamanho mínimo:** em volta da assinatura, deixe livre pelo menos a altura das maiúsculas do nome; em volta do ícone, um quarto da largura dele. Na tela, a assinatura com pelo menos 120 px de largura, o símbolo com 24 px e o ícone com 16 px; impressos, 30 mm, 8 mm e 10 mm.

**O que não fazer:** esticar, girar, trocar as cores, pôr sombra ou contorno, escrever o nome com outra fonte ou usar o logo num fundo que tira a leitura.

## As cores

As da marca estão em [`cores.json`](cores.json) e [`cores.css`](cores.css). As da janela, nos temas claro e escuro, ficam em `modules/GuiDesign.psm1` (`Get-WinForgePalette`), que é a origem delas.

| Cor | Hex | Uso |
|---|---|---|
| Grafite | `#17191F` | O quadrado do ícone e os fundos escuros da marca |
| Branco bigorna | `#F3F5F7` | O corpo da bigorna no ícone |
| Laranja forja | `#F49367` | A face da bigorna e o destaque no fundo escuro, com texto escuro por cima (7,4:1) |
| Laranja brasa | `#B9501E` | O destaque no fundo claro, com texto branco por cima (5,0:1) |
| Osso | `#F1EEE7` | O texto e o nome no fundo escuro |
| Tinta | `#1B1E1F` | O texto e o nome no fundo claro |
| Fundo claro | `#F5F6F6` | O fundo das páginas e da janela no tema claro |
| Fundo escuro | `#171A1C` | O fundo das páginas e da janela no tema escuro |

O laranja só no que pede ação: o botão principal, a face da bigorna, um destaque. O resto é grafite e osso. As cores de estado (tudo certo, atenção e problema) são as da janela e não entram em peças da marca.

## As fontes

- **No WinForge:** a Segoe UI Variable, que vem com o Windows 11 (no Windows 10, a Segoe UI), e a Segoe UI Variable Display em negrito nos títulos. É da Microsoft e não pode ser distribuída: só no programa.
- **No site e nos materiais:** a [Inter](https://github.com/rsms/inter) (SIL Open Font License 1.1). Inter Display Bold nos títulos e no nome; Inter Regular e Medium no texto.

## Os ícones da interface

Os 58 ícones da janela são desenhos de traço numa caixa de 24 x 24, com pontas e cantos arredondados, em uma cor só (`$script:WinForgeIcons`, em `GuiDesign.psm1`). O traço tem 1,5 px na tela em qualquer tamanho: a janela o ajusta ao tamanho do ícone (`New-GuiIcon`), e os SVG do Brand Kit fazem o mesmo nos navegadores (`vector-effect`). O Brand Kit os traz em SVG, para o site e os materiais usarem os mesmos.

## Os elementos gráficos

Os dez traços da nota de saúde, a faixa inclinada atrás da nota e o brilho da forja, um laranja suave que vem de baixo, à direita, só em fundos escuros. Os três estão no Brand Kit (`07-elementos-graficos`), e o brilho é um só, nas imagens das redes, no manual e no site: `radial-gradient(ellipse 60% 70% at 82% 100%, rgba(244,147,103,.30), rgba(244,147,103,0) 70%)` sobre o fundo escuro.

## Como o WinForge fala

Frases curtas, palavras do dia a dia, "programas" (e não "software") e o verbo no botão ("Limpar agora", "Reparar"). Sem exclamação, sem superlativo e sem susto. O site e as redes não prometem velocidade, não dizem que o WinForge remove vírus (quem verifica é o Microsoft Defender) nem que ele "desfaz tudo", e não usam depoimentos ou números que não existem.

O nome é sempre **WinForge**: junto, com W e F maiúsculos.

## Marcas de terceiros

Windows, Microsoft Defender e Windows Update são marcas da Microsoft. Use os nomes só para dizer o que o WinForge faz, sem o logotipo nem as cores do Windows junto da marca.
