# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# O visual da janela do WinForge: as cores dos temas claro e escuro, os ícones (desenhos de traço numa caixa de 24 x 24)
# e a leitura da saída das ações para o resumo da tela de execução. Só dados e lógica, sem WPF: a janela
# (WinForge.Gui.ps1 e gui\MainWindow.*.ps1) monta os controles a partir daqui, e tudo isto pode ser conferido fora do Windows.

# ---------------------------------------------------------------------------
# Temas
# ---------------------------------------------------------------------------

# Cada chave vira um pincel <Chave>Brush nos recursos da janela (o XAML usa os mesmos nomes) e também é usada pelos
# controles que o script monta. O desenho é o do WinForge 4.0: no escuro, um grafite frio (a janela #171A1C, a barra
# lateral um pouco mais clara, #1C2022, e os cartões #202527), o texto num branco quente (#F1EEE7) e a cor de destaque no
# laranja da bigorna do ícone (#F49367, assets\WinForge.svg), com texto escuro por cima, como o Windows faz no modo escuro.
# No claro, o mesmo arranjo em cinzas claros, e o laranja mais escuro (#B9501E), que passa de 4,5:1 com texto branco. O
# verde de "tudo certo" é um verde-menta no escuro (#95D3AE); o aviso fica no amarelo-âmbar, para não se confundir com o
# laranja do destaque.
# Hero e HeroPanel são o cartão da nota de saúde (e o destaque de cada página) e a faixa inclinada atrás da nota; Bar é a
# barra de uso do disco no Início.
# Contraste (WCAG 2.2): todo texto passa de 4,5:1 sobre a janela, a barra lateral, os cartões, o cartão da nota e a faixa
# dele e o fundo dos cartões sob o mouse; contornos que mostram um controle ou um estado (caixa de texto, botão, chave
# desligada, barra de rolagem, foco) e as marcas da nota e da barra do disco passam de 3:1.
# SwitchLine/SwitchKnobOff/SwitchKnobOn desenham a chave liga/desliga (desligada: só o contorno e a bolinha; ligada,
# preenchida na cor de destaque), InputLine é a borda das caixas de texto e ButtonLine a dos botões comuns. Line (o
# contorno dos cartões e os traços entre as linhas) e SidebarLine são translúcidos, como os do Windows 11: preto a 10% no
# claro e branco a 7% no escuro, e acompanham o fundo onde estiverem. Quem precisa de uma cor sólida (a borda da barra de
# título) usa ConvertTo-WinForgeOpaqueColor. Com o contraste alto do Windows ligado, valem as cores do sistema
# (Get-WinForgeHighContrastPalette).
$script:WinForgePalettes = @{
    Light = @{
        Window = "#F5F6F6"; Sidebar = "#EEF0F0"; SidebarLine = "#14000000"; Card = "#FFFFFF"; CardHover = "#F8F9F9"
        Inset = "#F2F4F4"; Line = "#1A000000"; Text = "#1B1E1F"; Muted = "#525859"; Dim = "#5C6465"
        Accent = "#B9501E"; AccentHover = "#A84819"; AccentPressed = "#953F15"; AccentText = "#A5451A"; AccentCard = "#FBEBE2"
        AccentLine = "#E9B79E"; OnAccent = "#FFFFFF"; NavSelected = "#F6E4DA"; NavHover = "#E5E8E8"; Search = "#FAFBFB"
        Ok = "#0F7B0F"; Warn = "#9D5D00"; Bad = "#C42B1C"; OkSoft = "#DFF6DD"; OkLine = "#B5DFB2"
        WarnSoft = "#FFF4CE"; WarnLine = "#EDD28C"; BadSoft = "#FDE7E9"; BadLine = "#F2C2C6"; MutedSoft = "#F1F3F3"
        MutedLine = "#E1E4E4"; Track = "#DDE1E1"; Danger = "#C42B1C"
        DangerSoft = "#FDE7E9"; Thumb = "#848A8B"; ThumbHover = "#666C6D"; SwitchLine = "#848A8B"; SwitchKnobOff = "#525859"
        SwitchKnobOn = "#FFFFFF"; InputLine = "#848A8B"; ButtonLine = "#848A8B"; Hero = "#FFFFFF"; HeroPanel = "#F3F5F5"
        Bar = "#5C6465"
    }
    Dark  = @{
        Window = "#171A1C"; Sidebar = "#1C2022"; SidebarLine = "#12FFFFFF"; Card = "#202527"; CardHover = "#272C2E"
        Inset = "#141719"; Line = "#12FFFFFF"; Text = "#F1EEE7"; Muted = "#B6BCBA"; Dim = "#9AA2A0"
        Accent = "#F49367"; AccentHover = "#F6A47E"; AccentPressed = "#E8875B"; AccentText = "#F6A47F"; AccentCard = "#3A2A22"
        AccentLine = "#7C5140"; OnAccent = "#201D1B"; NavSelected = "#332B27"; NavHover = "#252A2C"; Search = "#22272A"
        Ok = "#95D3AE"; Warn = "#F2C462"; Bad = "#FF99A4"; OkSoft = "#1E2B25"; OkLine = "#355845"
        WarnSoft = "#33291A"; WarnLine = "#66532A"; BadSoft = "#3B2326"; BadLine = "#6E3A40"; MutedSoft = "#2A2F31"
        MutedLine = "#3C4345"; Track = "#363D3E"; Danger = "#FF99A4"
        DangerSoft = "#3B2326"; Thumb = "#8A9290"; ThumbHover = "#B0B7B5"; SwitchLine = "#9AA2A0"; SwitchKnobOff = "#CFD3D1"
        SwitchKnobOn = "#201D1B"; InputLine = "#8A9290"; ButtonLine = "#6E7574"; Hero = "#23292A"; HeroPanel = "#282F2F"
        Bar = "#B7BFBD"
    }
}

# As 16 cores do console (Write-Host -ForegroundColor) em cada tema, nos tons do Windows 11: o verde, o aviso e o
# vermelho são os das cores de estado (Ok, Warn, Bad), os cinzas e o branco são os do texto. "Blue" continua azul: é a
# cor que o programa pediu, e não a do WinForge. No claro, "White" e "Gray" viram tons escuros: texto branco sobre o fundo
# claro dos detalhes técnicos não seria legível. Todas passam de 4,5:1 sobre o fundo dos detalhes técnicos (Inset), o
# cartão e o cartão sob o mouse, nos dois temas.
$script:WinForgeConsolePalettes = @{
    Light = @{
        Black = "#5C6465"; DarkBlue = "#003E92"; DarkGreen = "#0B6A0B"; DarkCyan = "#005B70"; DarkRed = "#A4262C"
        DarkMagenta = "#5C2E91"; DarkYellow = "#835000"; Gray = "#3B3B3B"; DarkGray = "#5C6465"; Blue = "#2B5FD0"
        Green = "#0F7B0F"; Cyan = "#00727A"; Red = "#C42B1C"; Magenta = "#744DA9"; Yellow = "#9D5D00"
        White = "#1B1E1F"
    }
    Dark  = @{
        Black = "#ABB1AF"; DarkBlue = "#6A9BFF"; DarkGreen = "#54B054"; DarkCyan = "#38AFB3"; DarkRed = "#F47C86"
        DarkMagenta = "#B794F6"; DarkYellow = "#F2C462"; Gray = "#D6D6D6"; DarkGray = "#ABB1AF"; Blue = "#7DA8FF"
        Green = "#95D3AE"; Cyan = "#4CC2C4"; Red = "#FF99A4"; Magenta = "#D59DFF"; Yellow = "#FCE100"
        White = "#F1EEE7"
    }
}


# ---------------------------------------------------------------------------
# Ícones
# ---------------------------------------------------------------------------

# Desenho próprio, em traços (comandos M L H V A C Z, separados por espaço; vírgula decimal nunca). A janela desenha
# cada um com pontas e junções arredondadas; "L x y" para um ponto quase igual vira um ponto.
$script:WinForgeIcons = @{
    "home" = "M 3.5 10.5 L 12 3.5 L 20.5 10.5 M 6 8.5 V 19.5 A 1 1 0 0 0 7 20.5 H 10 V 15 H 14 V 20.5 H 17 A 1 1 0 0 0 18 19.5 V 8.5"
    "gauge" = "M 4.6 17.5 A 8.5 8.5 0 1 1 19.4 17.5 M 12 13.5 L 15.8 8.6 M 12 13.5 L 12.01 13.5 M 7.2 12 L 6.2 11.6 M 12 6.5 L 12 5.5 M 16.8 12 L 17.8 11.6"
    "pulse" = "M 3 12.5 H 7 L 9.5 6 L 14 19 L 16.5 12.5 H 21"
    "shield" = "M 12 3.2 L 19.5 6 V 11.5 C 19.5 16 16.4 19.4 12 20.8 C 7.6 19.4 4.5 16 4.5 11.5 V 6 Z M 9 12 L 11.2 14.2 L 15.2 10.2"
    "sparkles" = "M 10.5 3.5 L 12.2 8.3 L 17 10 L 12.2 11.7 L 10.5 16.5 L 8.8 11.7 L 4 10 L 8.8 8.3 Z M 17.5 14.5 L 18.3 16.7 L 20.5 17.5 L 18.3 18.3 L 17.5 20.5 L 16.7 18.3 L 14.5 17.5 L 16.7 16.7 Z"
    "wrench" = "M 14.5 3.8 A 5 5 0 0 0 10.3 10.4 L 4.2 16.5 A 2.1 2.1 0 0 0 7.2 19.5 L 13.3 13.4 A 5 5 0 0 0 19.9 9.2 L 16.6 12.5 L 13.6 11.6 L 12.7 8.6 Z"
    "sync" = "M 19.6 10.5 A 7.8 7.8 0 0 0 5.4 7.4 M 4.5 4 V 8 H 8.5 M 4.4 13.5 A 7.8 7.8 0 0 0 18.6 16.6 M 19.5 20 V 16 H 15.5"
    "apps" = "M 4.5 4.5 H 10 V 10 H 4.5 Z M 14 4.5 H 19.5 V 10 H 14 Z M 4.5 14 H 10 V 19.5 H 4.5 Z M 14 14 H 19.5 V 19.5 H 14 Z"
    "wifi" = "M 2.8 9.2 A 13.5 13.5 0 0 1 21.2 9.2 M 5.8 12.6 A 9 9 0 0 1 18.2 12.6 M 8.9 16 A 4.6 4.6 0 0 1 15.1 16 M 12 19.4 L 12.01 19.4"
    "sliders" = "M 4 7 H 13 M 17 7 H 20 M 4 17 H 7 M 11 17 H 20 M 17 7 A 2 2 0 1 1 13 7 A 2 2 0 1 1 17 7 Z M 11 17 A 2 2 0 1 1 7 17 A 2 2 0 1 1 11 17 Z"
    "info" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 12 11 V 16.5 M 12 7.8 L 12.01 7.8"
    "search" = "M 10.5 16.5 A 6 6 0 1 1 10.5 4.5 A 6 6 0 1 1 10.5 16.5 Z M 15 15 L 19.5 19.5"
    "check" = "M 5 12.5 L 10 17.5 L 19 7"
    "check-circle" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 8.2 12.3 L 10.9 15 L 16 9.4"
    "scan" = "M 4 8.5 V 5.5 A 1.5 1.5 0 0 1 5.5 4 H 8.5 M 15.5 4 H 18.5 A 1.5 1.5 0 0 1 20 5.5 V 8.5 M 20 15.5 V 18.5 A 1.5 1.5 0 0 1 18.5 20 H 15.5 M 8.5 20 H 5.5 A 1.5 1.5 0 0 1 4 18.5 V 15.5 M 8.3 12.2 L 10.8 14.7 L 15.7 9.6"
    "warning" = "M 12 4 L 20.8 19.2 H 3.2 Z M 12 10 V 14 M 12 16.9 L 12.01 16.9"
    "error-circle" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 9 9 L 15 15 M 15 9 L 9 15"
    "minus-circle" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 8.5 12 H 15.5"
    "x" = "M 6.5 6.5 L 17.5 17.5 M 17.5 6.5 L 6.5 17.5"
    "chevron-right" = "M 9.5 6 L 15.5 12 L 9.5 18"
    "chevron-down" = "M 6 9.5 L 12 15.5 L 18 9.5"
    "external" = "M 14 4 H 20 V 10 M 20 4 L 11.5 12.5 M 18 14 V 19 A 1 1 0 0 1 17 20 H 5 A 1 1 0 0 1 4 19 V 7 A 1 1 0 0 1 5 6 H 10"
    "folder" = "M 3.5 7 A 1.5 1.5 0 0 1 5 5.5 H 9.5 L 11.5 7.5 H 19 A 1.5 1.5 0 0 1 20.5 9 V 17.5 A 1.5 1.5 0 0 1 19 19 H 5 A 1.5 1.5 0 0 1 3.5 17.5 Z"
    "copy" = "M 9 8.5 H 18.5 V 20 H 9 Z M 15 8.5 V 4 H 5.5 V 15.5 H 9"
    "download" = "M 12 4 V 15 M 7.5 10.5 L 12 15 L 16.5 10.5 M 5 19.5 H 19"
    "upload" = "M 12 15 V 4 M 7.5 8.5 L 12 4 L 16.5 8.5 M 5 19.5 H 19"
    "refresh" = "M 19.5 12 A 7.5 7.5 0 1 1 17.2 6.6 M 19.5 4 V 8.5 H 15"
    "stop" = "M 7.5 6.5 H 16.5 A 1 1 0 0 1 17.5 7.5 V 16.5 A 1 1 0 0 1 16.5 17.5 H 7.5 A 1 1 0 0 1 6.5 16.5 V 7.5 A 1 1 0 0 1 7.5 6.5 Z"
    "clock" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 12 7.5 V 12 L 15 14"
    "history" = "M 4.3 12 A 7.7 7.7 0 1 0 6.6 6.6 L 4.3 8.9 M 4.3 4.6 V 8.9 H 8.6 M 12 8 V 12 L 14.8 13.8"
    "monitor" = "M 4.5 4.5 H 19.5 A 1 1 0 0 1 20.5 5.5 V 15 A 1 1 0 0 1 19.5 16 H 4.5 A 1 1 0 0 1 3.5 15 V 5.5 A 1 1 0 0 1 4.5 4.5 Z M 8.5 20 H 15.5 M 12 16 V 20"
    "disk" = "M 4 14.5 H 20 V 19 A 1 1 0 0 1 19 20 H 5 A 1 1 0 0 1 4 19 Z M 4 14.5 L 6.3 5.3 A 1 1 0 0 1 7.3 4.5 H 16.7 A 1 1 0 0 1 17.7 5.3 L 20 14.5 M 16.5 17.2 L 16.51 17.2"
    "battery" = "M 4.5 7.5 H 17 A 1 1 0 0 1 18 8.5 V 15.5 A 1 1 0 0 1 17 16.5 H 4.5 A 1 1 0 0 1 3.5 15.5 V 8.5 A 1 1 0 0 1 4.5 7.5 Z M 20.5 10.5 V 13.5 M 6.5 10.5 V 13.5 M 9.5 10.5 V 13.5"
    "user" = "M 12 11.5 A 3.75 3.75 0 1 1 12 4 A 3.75 3.75 0 1 1 12 11.5 Z M 5 20 C 5.8 16.7 8.4 14.8 12 14.8 C 15.6 14.8 18.2 16.7 19 20"
    "calendar" = "M 5.5 6 H 18.5 A 1 1 0 0 1 19.5 7 V 19 A 1 1 0 0 1 18.5 20 H 5.5 A 1 1 0 0 1 4.5 19 V 7 A 1 1 0 0 1 5.5 6 Z M 4.5 10.5 H 19.5 M 8.5 3.8 V 7.5 M 15.5 3.8 V 7.5"
    "power" = "M 12 3.5 V 11 M 7.2 6.4 A 7.5 7.5 0 1 0 16.8 6.4"
    "lock" = "M 6.5 10.5 H 17.5 A 1 1 0 0 1 18.5 11.5 V 19 A 1 1 0 0 1 17.5 20 H 6.5 A 1 1 0 0 1 5.5 19 V 11.5 A 1 1 0 0 1 6.5 10.5 Z M 8.5 10.5 V 7.5 A 3.5 3.5 0 0 1 15.5 7.5 V 10.5"
    "list" = "M 9 6.5 H 20 M 9 12 H 20 M 9 17.5 H 20 M 4.5 6.5 L 4.51 6.5 M 4.5 12 L 4.51 12 M 4.5 17.5 L 4.51 17.5"
    "bolt" = "M 13 3 L 5.5 13.5 H 11.5 L 10.5 21 L 18.5 10.5 H 12.5 Z"
    "package" = "M 12 3.2 L 19.8 7.6 V 16.4 L 12 20.8 L 4.2 16.4 V 7.6 Z M 4.2 7.6 L 12 12 L 19.8 7.6 M 12 12 V 20.8"
    "trash" = "M 4.5 6.5 H 19.5 M 9.5 6.5 V 4.5 H 14.5 V 6.5 M 6.5 6.5 L 7.4 19.1 A 1 1 0 0 0 8.4 20 H 15.6 A 1 1 0 0 0 16.6 19.1 L 17.5 6.5 M 10 10.5 V 16 M 14 10.5 V 16"
    "globe" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 3.5 12 H 20.5 M 12 3.5 C 9.5 6 8.6 9 8.6 12 C 8.6 15 9.5 18 12 20.5 C 14.5 18 15.4 15 15.4 12 C 15.4 9 14.5 6 12 3.5 Z"
    "document" = "M 6.5 3.5 H 14 L 18.5 8 V 19.5 A 1 1 0 0 1 17.5 20.5 H 6.5 A 1 1 0 0 1 5.5 19.5 V 4.5 A 1 1 0 0 1 6.5 3.5 Z M 14 3.5 V 8 H 18.5 M 8.8 12.5 H 15.2 M 8.8 16 H 15.2"
    "cpu" = "M 7.5 7 H 16.5 A 0.5 0.5 0 0 1 17 7.5 V 16.5 A 0.5 0.5 0 0 1 16.5 17 H 7.5 A 0.5 0.5 0 0 1 7 16.5 V 7.5 A 0.5 0.5 0 0 1 7.5 7 Z M 10 10 H 14 V 14 H 10 Z M 10 4 V 7 M 14 4 V 7 M 10 17 V 20 M 14 17 V 20 M 4 10 H 7 M 4 14 H 7 M 17 10 H 20 M 17 14 H 20"
    "undo" = "M 9 14 L 4.5 9.5 L 9 5 M 4.5 9.5 H 14.5 A 5.5 5.5 0 0 1 14.5 20.5 H 11"
    "restore" = "M 4.3 12 A 7.7 7.7 0 1 0 6.6 6.6 L 4.3 8.9 M 4.3 4.6 V 8.9 H 8.6"
    "speed" = "M 4.6 17.5 A 8.5 8.5 0 1 1 19.4 17.5 M 12 13.5 L 15.8 8.6"
    "rocket" = "M 12 3 C 15.6 5.2 16.9 8.9 16.2 13.4 L 14.6 16.2 H 9.4 L 7.8 13.4 C 7.1 8.9 8.4 5.2 12 3 Z M 12 11.2 A 1.8 1.8 0 1 1 12 7.6 A 1.8 1.8 0 1 1 12 11.2 Z M 7.8 13.4 L 5.2 15.8 L 5.6 18.6 L 9.4 16.2 M 16.2 13.4 L 18.8 15.8 L 18.4 18.6 L 14.6 16.2 M 10.6 19.2 L 12 21.2 L 13.4 19.2"
    "link" = "M 10 14 L 14 10 M 8.5 11 L 6.7 12.8 A 3.5 3.5 0 0 0 11.2 17.3 L 13 15.5 M 15.5 13 L 17.3 11.2 A 3.5 3.5 0 0 0 12.8 6.7 L 11 8.5"
    "key" = "M 8 16 A 3.5 3.5 0 1 1 8 9 A 3.5 3.5 0 1 1 8 16 Z M 11.5 12.5 H 20 M 17 12.5 V 15.5 M 20 12.5 V 15"
    "bell" = "M 6 16.5 V 11 A 6 6 0 0 1 18 11 V 16.5 L 19.5 18 H 4.5 Z M 10 20.5 H 14"
    "flag" = "M 6 20.5 V 4 M 6 4.5 H 17.5 L 15.2 8.5 L 17.5 12.5 H 6"
    "terminal" = "M 4.5 4.5 H 19.5 A 1 1 0 0 1 20.5 5.5 V 18.5 A 1 1 0 0 1 19.5 19.5 H 4.5 A 1 1 0 0 1 3.5 18.5 V 5.5 A 1 1 0 0 1 4.5 4.5 Z M 7.5 9 L 10.5 12 L 7.5 15 M 12.5 15 H 16.5"
    "dots" = "M 6 12 L 6.01 12 M 12 12 L 12.01 12 M 18 12 L 18.01 12"
    "palette" = "M 12 3.5 C 7.3 3.5 3.5 7.3 3.5 12 C 3.5 16.7 7.3 20.5 12 20.5 C 13.2 20.5 13.9 19.7 13.9 18.7 C 13.9 17.6 13 17.2 13 16.2 C 13 15.2 13.8 14.5 14.8 14.5 H 16.8 C 18.9 14.5 20.5 12.9 20.5 10.8 C 20.5 6.8 16.7 3.5 12 3.5 Z M 7.8 12.2 L 7.81 12.2 M 9.6 8.2 L 9.61 8.2 M 14.2 7.6 L 14.21 7.6 M 17 10.6 L 17.01 10.6"
    "keyboard" = "M 4.5 6.5 H 19.5 A 1 1 0 0 1 20.5 7.5 V 16.5 A 1 1 0 0 1 19.5 17.5 H 4.5 A 1 1 0 0 1 3.5 16.5 V 7.5 A 1 1 0 0 1 4.5 6.5 Z M 7 10 L 7.01 10 M 10.3 10 L 10.31 10 M 13.7 10 L 13.71 10 M 17 10 L 17.01 10 M 8.5 14 H 15.5"
    "printer" = "M 7 8.5 V 4 H 17 V 8.5 M 7 16 H 5 A 1.5 1.5 0 0 1 3.5 14.5 V 10 A 1.5 1.5 0 0 1 5 8.5 H 19 A 1.5 1.5 0 0 1 20.5 10 V 14.5 A 1.5 1.5 0 0 1 19 16 H 17 M 7 13.5 H 17 V 20 H 7 Z"
    "eraser" = "M 8.5 19.5 L 3.9 14.9 A 1.4 1.4 0 0 1 3.9 12.9 L 12.4 4.4 A 1.4 1.4 0 0 1 14.4 4.4 L 19.6 9.6 A 1.4 1.4 0 0 1 19.6 11.6 L 11.7 19.5 Z M 8.4 8.4 L 15.6 15.6 M 11.7 19.5 H 20"
    "pin" = "M 9 3.8 H 15 M 10 3.8 V 10 L 6.5 13.5 V 15.5 H 17.5 V 13.5 L 14 10 V 3.8 M 12 15.5 V 20.8"
    "database" = "M 12 9 C 7.9 9 4.5 7.9 4.5 6.5 C 4.5 5.1 7.9 4 12 4 C 16.1 4 19.5 5.1 19.5 6.5 C 19.5 7.9 16.1 9 12 9 Z M 4.5 6.5 V 17.5 C 4.5 18.9 7.9 20 12 20 C 16.1 20 19.5 18.9 19.5 17.5 V 6.5 M 4.5 12 C 4.5 13.4 7.9 14.5 12 14.5 C 16.1 14.5 19.5 13.4 19.5 12"
    "document-check" = "M 6.5 3.5 H 14 L 18.5 8 V 19.5 A 1 1 0 0 1 17.5 20.5 H 6.5 A 1 1 0 0 1 5.5 19.5 V 4.5 A 1 1 0 0 1 6.5 3.5 Z M 14 3.5 V 8 H 18.5 M 8.8 14.4 L 11 16.6 L 15.2 12"
    "window" = "M 4.5 5 H 19.5 A 1 1 0 0 1 20.5 6 V 18 A 1 1 0 0 1 19.5 19 H 4.5 A 1 1 0 0 1 3.5 18 V 6 A 1 1 0 0 1 4.5 5 Z M 3.5 9.5 H 20.5 M 6.5 7.3 L 6.51 7.3 M 9.2 7.3 L 9.21 7.3"
    "toolbox" = "M 4.5 8.5 H 19.5 A 1 1 0 0 1 20.5 9.5 V 18 A 1 1 0 0 1 19.5 19 H 4.5 A 1 1 0 0 1 3.5 18 V 9.5 A 1 1 0 0 1 4.5 8.5 Z M 8.5 8.5 V 6 A 1 1 0 0 1 9.5 5 H 14.5 A 1 1 0 0 1 15.5 6 V 8.5 M 3.5 13.5 H 9.5 M 14.5 13.5 H 20.5 M 9.5 12 H 14.5 V 15 H 9.5 Z"
    "chart" = "M 4 20 H 20 M 6.5 16.5 V 11.5 M 12 16.5 V 5 M 17.5 16.5 V 8.5"
    "memory" = "M 4.5 7.5 H 19.5 A 1 1 0 0 1 20.5 8.5 V 15 A 1 1 0 0 1 19.5 16 H 4.5 A 1 1 0 0 1 3.5 15 V 8.5 A 1 1 0 0 1 4.5 7.5 Z M 7.5 10.5 V 13 M 12 10.5 V 13 M 16.5 10.5 V 13 M 6.5 16 V 18.5 M 10.2 16 V 18.5 M 13.8 16 V 18.5 M 17.5 16 V 18.5"
    "layers" = "M 12 4 L 20.5 8.3 L 12 12.6 L 3.5 8.3 Z M 3.5 12.2 L 12 16.5 L 20.5 12.2 M 3.5 16.1 L 12 20.4 L 20.5 16.1"
    "archive" = "M 4.5 5 H 19.5 A 1 1 0 0 1 20.5 6 V 9 H 3.5 V 6 A 1 1 0 0 1 4.5 5 Z M 5 9 V 18 A 1 1 0 0 0 6 19 H 18 A 1 1 0 0 0 19 18 V 9 M 10 12.8 H 14"
    "bag" = "M 5.6 8.5 H 18.4 L 19.5 19.4 A 1 1 0 0 1 18.5 20.5 H 5.5 A 1 1 0 0 1 4.5 19.4 Z M 9 11.5 V 7 A 3 3 0 0 1 15 7 V 11.5"
    "admin" = "M 12 3.2 L 19.5 6 V 11.5 C 19.5 16 16.4 19.4 12 20.8 C 7.6 19.4 4.5 16 4.5 11.5 V 6 Z"
}

# O ícone de cada página, de cada item da navegação e de cada cartão do Início ("fact.<id>"). Item sem ícone próprio usa o
# da página dele.
$script:WinForgeIconNames = @{
    "home" = "home"; "maintenance" = "gauge"; "diagnostics" = "pulse"; "security" = "shield"; "cleanup" = "sparkles"
    "repair" = "wrench"; "updates" = "sync"; "performance" = "rocket"; "software" = "apps"; "network" = "wifi"; "tweaks" = "sliders"; "personalize" = "palette"; "app" = "info"
    "search" = "search"

    "maintenance.recommended" = "gauge"; "maintenance.restore-point" = "flag"; "maintenance.restore" = "history"
    "maintenance.schedule" = "calendar"; "maintenance.history" = "list"
    "maintenance.task-scheduler" = "clock"; "maintenance.checkup" = "scan"; "maintenance.changes" = "undo"

    "diagnostics.about" = "monitor"; "diagnostics.disks" = "disk"; "diagnostics.disk-health" = "pulse"; "diagnostics.battery" = "battery"
    "diagnostics.events" = "warning"; "diagnostics.devices" = "cpu"; "diagnostics.startup" = "clock"
    "diagnostics.pending-reboot" = "power"; "diagnostics.report" = "document"; "diagnostics.device-manager" = "cpu"
    "diagnostics.reliability" = "history"; "diagnostics.windows-support" = "calendar"
    "diagnostics.blue-screens" = "error-circle"; "diagnostics.memory-test" = "memory"

    "security.status" = "shield"; "security.audit" = "list"; "security.signatures" = "download"; "security.scan" = "search"
    "security.full-scan" = "disk"; "security.folder-scan" = "folder"; "security.windows-security" = "shield"; "security.bitlocker-key" = "key"

    "cleanup.quick" = "bolt"; "cleanup.space" = "disk"; "cleanup.custom" = "list"
    "cleanup.recycle-bin" = "trash"; "cleanup.downloads" = "download"
    "cleanup.components" = "layers"; "cleanup.storage" = "sliders"; "cleanup.shortcuts" = "link"; "cleanup.duplicates" = "copy"
    "cleanup.leftovers" = "folder"; "cleanup.registry" = "database"; "cleanup.wipe-free" = "eraser"

    "performance.boost" = "rocket"; "performance.processes" = "chart"; "performance.startup" = "power"; "performance.task-manager" = "chart"

    "repair.dism-sfc" = "wrench"; "repair.dism" = "layers"; "repair.sfc" = "document-check"; "repair.chkdsk" = "disk"
    "repair.device-scan" = "search"; "repair.optimize" = "speed"; "repair.system-restore" = "history"; "repair.recovery" = "restore"
    "repair.print-queue" = "printer"

    "updates.install" = "download"; "updates.winget" = "package"; "updates.windows" = "sync"; "updates.optional" = "list"
    "updates.store" = "bag"; "updates.drivers" = "cpu"; "updates.vendor-tools" = "toolbox"; "updates.repair" = "wrench"
    "updates.winget-hold" = "pin"

    "software.essentials" = "package"; "software.find" = "search"; "software.list" = "list"; "software.uninstall" = "trash"
    "software.installed-apps" = "apps"; "software.programs-features" = "window"; "software.remove-apps" = "minus-circle"
    "software.startup-manager" = "power"; "software.startup" = "power"; "software.features" = "sliders"
    "software.backup" = "upload"; "software.restore" = "download"; "software.winget-repair" = "wrench"

    "network.info" = "info"; "network.ping" = "pulse"; "network.speed" = "speed"; "network.wifi-report" = "document"
    "network.repair" = "wrench"; "network.dns" = "globe"; "network.dns-undo" = "undo"; "network.wifi-password" = "key"
    "network.time" = "clock"

    "tweaks.recommended" = "sparkles"; "tweaks.profiles" = "list"; "tweaks.restore-point" = "flag"; "tweaks.export" = "upload"
    "tweaks.import" = "download"; "tweaks.revert-all" = "undo"; "tweaks.keyboard-language" = "keyboard"; "tweaks.notifications" = "bell"
    "personalize.accent-color" = "palette"; "personalize.lock-screen" = "lock"; "personalize.settings" = "monitor"

    "app.about" = "info"; "app.update" = "download"; "app.shortcut" = "link"; "app.logs" = "folder"
    "app.monitor" = "bell"; "app.catalog" = "refresh"; "app.support" = "archive"; "app.website" = "globe"

    "fact.windows" = "monitor"; "fact.disk" = "disk"; "fact.reboot" = "power"
    "fact.maintenance" = "history"; "fact.security" = "shield"; "fact.battery" = "battery"
}


function Get-WinForgePalette {
    # As cores de um tema (cópia: quem altera não muda a tabela).
    param ([ValidateSet("Light", "Dark")][string]$Name = "Light")

    return $script:WinForgePalettes[$Name].Clone()
}


function Get-WinForgeConsolePalette {
    param ([ValidateSet("Light", "Dark")][string]$Name = "Light")

    return $script:WinForgeConsolePalettes[$Name].Clone()
}


function Get-WinForgeLevelColors {
    # As cores de cada nível de resultado (Ok, Warn, Bad, Muted) num tema: Dot é a cor do texto e do ícone, Back o fundo
    # suave e Line o contorno; Icon é o ícone do resultado.
    param ([Parameter(Mandatory)][hashtable]$Theme)

    return @{
        Ok    = @{ Dot = $Theme.Ok; Back = $Theme.OkSoft; Line = $Theme.OkLine; Icon = "check-circle" }
        Warn  = @{ Dot = $Theme.Warn; Back = $Theme.WarnSoft; Line = $Theme.WarnLine; Icon = "warning" }
        Bad   = @{ Dot = $Theme.Bad; Back = $Theme.BadSoft; Line = $Theme.BadLine; Icon = "error-circle" }
        Muted = @{ Dot = $Theme.Dim; Back = $Theme.MutedSoft; Line = $Theme.MutedLine; Icon = "minus-circle" }
    }
}


function Get-WinForgeHighContrastPalette {
    <#
    As cores da janela com o contraste alto do Windows ligado (Configurações > Acessibilidade > Temas de contraste), nas
    mesmas chaves das paletas. Colors: Window, WindowText, Highlight, HighlightText e HotTrack (a cor dos links), em
    "#RRGGBB". Texto, contornos e cores de estado ficam na cor do texto do sistema (o ícone de cada estado continua dizendo
    qual é); fundos, na da janela; o destaque, na de seleção, com o texto de seleção por cima. Sob o mouse e na página
    aberta o fundo não muda: o contorno na cor de seleção e a barrinha da página mostram o estado.
    #>
    param ([Parameter(Mandatory)][hashtable]$Colors)

    $window = [string]$Colors.Window
    $text = [string]$Colors.WindowText
    $highlight = [string]$Colors.Highlight
    $link = $(if ([string]$Colors.HotTrack) { [string]$Colors.HotTrack } else { $highlight })

    $palette = @{}

    foreach ($key in @($script:WinForgePalettes.Light.Keys)) { $palette[$key] = $text }

    foreach ($key in @("Window", "Sidebar", "Card", "CardHover", "Inset", "AccentCard", "NavSelected", "NavHover", "Search", "OkSoft",
            "WarnSoft", "BadSoft", "MutedSoft", "DangerSoft", "Track", "SwitchKnobOn", "Hero", "HeroPanel")) {
        $palette[$key] = $window
    }

    foreach ($key in @("Accent", "AccentHover", "AccentPressed", "AccentLine", "ThumbHover")) { $palette[$key] = $highlight }

    $palette["OnAccent"] = [string]$Colors.HighlightText
    $palette["AccentText"] = $link

    return $palette
}


function Get-WinForgeHighContrastConsolePalette {
    # As 16 cores dos detalhes técnicos com o contraste alto ligado: todas na cor do texto do sistema.
    param ([Parameter(Mandatory)][string]$Text)

    $palette = @{}

    foreach ($key in @($script:WinForgeConsolePalettes.Light.Keys)) { $palette[$key] = $Text }

    return $palette
}


# A escala de tamanhos do Windows 11 (Fluent 2): legenda, texto, texto grande, subtítulo, título, título grande (o nome
# da página e os números do histórico no Início) e o mostrador (a nota de saúde). Todo texto da janela usa um destes,
# no tamanho do texto escolhido no Windows (Get-WinForgeTypeFactor). Cada tamanho tem a sua entrelinha (12/16, 14/20,
# 18/24, 20/28, 28/36, 40/52 e 68/92).
$script:WinForgeTypeRamp = [ordered]@{ Caption = 12; Body = 14; BodyLarge = 18; Subtitle = 20; Title = 28; TitleLarge = 40; Display = 68 }
$script:WinForgeLineRamp = [ordered]@{ Caption = 16; Body = 20; BodyLarge = 24; Subtitle = 28; Title = 36; TitleLarge = 52; Display = 92 }

# Quanto do tamanho do texto escolhido no Windows vale para cada tamanho: o texto de ler cresce por inteiro, e os títulos,
# que já são grandes, crescem menos, como no próprio Windows ("quanto maior o texto, menos ele é afetado", na documentação
# do TextScaleFactor). A 225%, crescendo por inteiro, o nome da página teria 90 e não caberia na janela.
# Os ícones, as chaves e as caixas de marcar (Icon) crescem um pouco menos que o texto: ao lado dele, parecem do mesmo tamanho.
$script:WinForgeTypeGrowth = @{ Icon = 0.6; Title = 0.7; TitleLarge = 0.45; Display = 0.4 }


function Get-WinForgeTypeFactor {
    # O fator de um tamanho da escala (WinForgeTypeGrowth) para o tamanho do texto do Windows. Fora de 1 a 2,25, 1.
    param ([Parameter(Mandatory)][string]$Name, [double]$Scale = 1.0)

    if ($Scale -lt 1.0 -or $Scale -gt 2.25) { return 1.0 }

    $growth = $(if ($script:WinForgeTypeGrowth.ContainsKey($Name)) { [double]$script:WinForgeTypeGrowth[$Name] } else { 1.0 })
    return (1.0 + (($Scale - 1.0) * $growth))
}


function Get-WinForgeSidebarWidth {
    <#
    A largura da barra lateral para o tamanho do texto do Windows: 248 no normal, até 340 no maior (225%), para o nome das
    páginas caber sem reticências nos três idiomas ("Personalização", "Mantenimiento"). A página fica com o resto.
    #>
    param ([double]$Scale = 1.0)

    if ($Scale -lt 1.0 -or $Scale -gt 2.25) { $Scale = 1.0 }

    return [double][Math]::Round(248.0 + (($Scale - 1.0) * 73.6))
}


function Get-WinForgeTextScale {
    # O fator do tamanho do texto escolhido no Windows (Configurações > Acessibilidade > Tamanho do texto): o valor
    # TextScaleFactor do registro, de 100 a 225. Sem valor, ou fora dessa faixa, 1.
    param ($Value)

    $number = 0.0

    if ($null -eq $Value -or -not [double]::TryParse([string]$Value, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
        return 1.0
    }

    if ($number -lt 100 -or $number -gt 225) { return 1.0 }

    return [Math]::Round($number / 100.0, 2)
}


function Get-WinForgeTypeRamp {
    # Os tamanhos da escala (Caption, Body, BodyLarge, Subtitle, Title, TitleLarge, Display) no tamanho do texto escolhido
    # (Get-WinForgeTypeFactor), em meios pontos.
    param ([double]$Scale = 1.0)

    $ramp = @{}

    foreach ($key in @($script:WinForgeTypeRamp.Keys)) {
        $ramp[$key] = [double]([Math]::Round([double]$script:WinForgeTypeRamp[$key] * (Get-WinForgeTypeFactor -Name $key -Scale $Scale) * 2.0) / 2.0)
    }

    return $ramp
}


function Get-WinForgeLineRamp {
    # As entrelinhas da escala (Caption 16, Body 20...), com o mesmo fator dos tamanhos (Get-WinForgeTypeFactor), em meios
    # pontos.
    param ([double]$Scale = 1.0)

    $ramp = @{}

    foreach ($key in @($script:WinForgeLineRamp.Keys)) {
        $ramp[$key] = [double]([Math]::Round([double]$script:WinForgeLineRamp[$key] * (Get-WinForgeTypeFactor -Name $key -Scale $Scale) * 2.0) / 2.0)
    }

    return $ramp
}


function Convert-WinForgeXamlMotion {
    <#
    O XAML da janela antes de ser montado: com os efeitos de animação do Windows desligados (Animate $false), as transições
    dos botões e da chave (Duration="0:0:0.083") passam a durar zero, e o estado muda na hora. Só essa duração é trocada:
    nenhuma outra animação do XAML (a barra de andamento) usa esse valor.
    #>
    param (
        [Parameter(Mandatory)][AllowEmptyString()][string]$Xaml,
        [bool]$Animate = $true
    )

    if ($Animate) { return $Xaml }

    return $Xaml.Replace('Duration="0:0:0.083"', 'Duration="0:0:0"')
}


function Get-WinForgeThemePreference {
    # O tema escolhido em Sobre o WinForge > Aparência: System (como o Windows, o padrão), Light ou Dark.
    $value = [string](Get-WinForgeSetting -Name "Theme" -Default "System")

    if ($value -eq "Light" -or $value -eq "Dark") { return $value }

    return "System"
}


function Resolve-WinForgeTheme {
    # O tema a usar: o escolhido pela pessoa ou, em "como o Windows", o dos aplicativos do Windows (claro, se não der
    # para saber).
    param (
        [string]$Preference = "System",
        [string]$SystemTheme = "Light"
    )

    if ($Preference -eq "Light" -or $Preference -eq "Dark") { return $Preference }

    if ($SystemTheme -eq "Dark") { return "Dark" }

    return "Light"
}


function ConvertTo-WinForgeOpaqueColor {
    <#
    Uma cor translúcida ("#AARRGGBB", como os contornos Line e SidebarLine) já pintada sobre um fundo sólido ("#RRGGBB"):
    o "#RRGGBB" que aparece na tela. Uma cor já sólida volta como está.
    #>
    param (
        [Parameter(Mandatory)][string]$Hex,
        [Parameter(Mandatory)][string]$Background
    )

    if ($Hex -match '^#[0-9A-Fa-f]{6}$') { return $Hex.ToUpperInvariant() }
    if ($Hex -notmatch '^#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') { throw (Get-WinForgeText 'Cor inválida: {0}' "$Hex") }

    $alpha = [Convert]::ToInt32($Matches[1], 16) / 255.0
    $top = @([Convert]::ToInt32($Matches[2], 16), [Convert]::ToInt32($Matches[3], 16), [Convert]::ToInt32($Matches[4], 16))

    if ($Background -notmatch '^#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') { throw (Get-WinForgeText 'Cor inválida: {0}' "$Background") }

    $bottom = @([Convert]::ToInt32($Matches[1], 16), [Convert]::ToInt32($Matches[2], 16), [Convert]::ToInt32($Matches[3], 16))
    $mixed = for ($i = 0; $i -lt 3; $i++) { [int][Math]::Round($top[$i] * $alpha + $bottom[$i] * (1 - $alpha)) }

    return ("#{0:X2}{1:X2}{2:X2}" -f $mixed[0], $mixed[1], $mixed[2])
}


function ConvertTo-WinForgeColorRef {
    # "#RRGGBB" no formato COLORREF do Windows (0x00BBGGRR), para a cor da barra de título.
    param ([Parameter(Mandatory)][string]$Hex)

    if ($Hex -notmatch '^#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') { throw (Get-WinForgeText 'Cor inválida: {0}' "$Hex") }

    $r = [Convert]::ToInt32($Matches[1], 16)
    $g = [Convert]::ToInt32($Matches[2], 16)
    $b = [Convert]::ToInt32($Matches[3], 16)

    return [int]($r + ($g * 256) + ($b * 65536))
}


function Get-WinForgeIconData {
    # O desenho de um ícone (texto de geometria do WPF). Nome desconhecido vira o de reticências, para nunca faltar ícone.
    param ([Parameter(Mandatory)][string]$Name)

    if ($script:WinForgeIcons.ContainsKey($Name)) { return [string]$script:WinForgeIcons[$Name] }

    return [string]$script:WinForgeIcons["dots"]
}


function Get-WinForgeLogoDrawing {
    # O desenho de assets\WinForge.svg, para a janela desenhar o ícone quando o .ico não está na pasta: o quadrado grafite
    # numa caixa de 1024 e a bigorna (branca, de face laranja), cujos traços o SVG reduz com scale(.9) e desloca com
    # translate(-36 -88). Os traços são os mesmos do SVG, com o L da segunda reta escrito por extenso. A barra lateral
    # desenha a mesma bigorna, sem o quadrado, nas cores do tema (o XAML tem os mesmos traços).
    return [PSCustomObject]@{
        Box        = 1024
        TileColor  = "#17191F"
        TileX      = 32
        TileSize   = 960
        TileRadius = 208
        Scale      = 0.9
        OffsetX    = -36
        OffsetY    = -88
        Parts      = @(
            [PSCustomObject]@{ Color = "#F49367"; Data = "M731 489 L765 458 Q769 454 777 454H965Q975 454 975 464V489Z" },
            [PSCustomObject]@{ Color = "#F3F5F7"; Data = "M242 506H465L469 497Q472 489 481 489H975V564Q975 575 964 575C883 577 800 613 771 671C735 744 782 775 874 795L933 860Q940 877 926 877H386Q370 877 377 861L438 795C513 778 552 752 552 709C552 666 516 633 469 633H439Q432 633 425 629L245 518Q231 508 242 506Z" }
        )
    }
}


function Get-WinForgeIconName {
    # O ícone de uma página, de um item ("pagina.item") ou de um cartão do Início ("fact.<id>"). Um resultado da busca que
    # leva a uma página ("search.page.<página>", ou a uma parte dela) tem o ícone da página; um ajuste
    # ("search.tweak.<página>.<ajuste>"), o da página dele.
    param ([Parameter(Mandatory)][AllowEmptyString()][string]$Id)

    if ($Id.StartsWith("search.page.", [StringComparison]::Ordinal)) { $Id = ($Id.Substring(12) -split '\.', 2)[0] }
    elseif ($Id.StartsWith("search.tweak.", [StringComparison]::Ordinal)) { $Id = ($Id.Substring(13) -split '\.', 2)[0] }

    if ($script:WinForgeIconNames.ContainsKey($Id)) { return [string]$script:WinForgeIconNames[$Id] }

    $page = ($Id -split '\.', 2)[0]

    if ($script:WinForgeIconNames.ContainsKey($page)) { return [string]$script:WinForgeIconNames[$page] }

    return "dots"
}


function Get-WinForgeHealthActionPlan {
    <#
    Os botões da nota de saúde no Início: os dois da nota (Verificar o PC e Otimizar, CardIds) e um por ponto de atenção.
    Um botão por ação: o ponto que se resolve com um dos botões da nota não ganha outro igual na linha dele. E um destaque
    só: sem pontos, o Otimizar; com pontos, o que resolve o mais pesado (o primeiro), que é o da nota quando ele se
    resolve com ela. Devolve PrimaryId (o botão da nota em destaque, ou "" quando o destaque é o da linha do primeiro
    ponto) e Rows (por ponto, na ordem: Button, se a linha tem botão, e Primary, se ele é o destaque).
    #>
    param (
        [object[]]$Issues = @(),
        [string[]]$CardIds = @("maintenance.checkup", "maintenance.recommended")
    )

    $list = @($Issues | Where-Object { $null -ne $_ })
    $primaryId = "maintenance.recommended"

    if ($list.Count -gt 0) {
        $lead = [string]$list[0].Target
        $primaryId = $(if ($lead -in $CardIds) { $lead } else { "" })
    }

    $rows = @(
        for ($i = 0; $i -lt $list.Count; $i++) {
            $button = ([string]$list[$i].Target -notin $CardIds)
            [PSCustomObject]@{ Button = $button; Primary = ($button -and $i -eq 0) }
        }
    )

    return [PSCustomObject]@{ PrimaryId = $primaryId; Rows = $rows }
}


function Get-WinForgeScoreMarks {
    <#
    Os traços embaixo da nota de saúde no Início: quantos dos Count (10) ficam cheios. Um traço a cada 10 pontos
    completos: só a nota 100 enche os dez (uma nota 95 não parece cheia). Sem nota (negativa) ou com 0, nenhum.
    #>
    param (
        [int]$Score,
        [int]$Count = 10
    )

    if ($Count -le 0 -or $Score -le 0) { return 0 }

    return [int][Math]::Floor([Math]::Min(100, $Score) * $Count / 100.0)
}


function Get-WinForgeHomeColumns {
    <#
    As colunas de uma fileira do Início (os cartões de "Seu PC", a linha da última manutenção e do reinício, os números
    do histórico): Count lado a lado quando cada um fica com pelo menos MinWidth (já com o tamanho do texto do Windows);
    senão, um embaixo do outro. Sem largura medida (a tela ainda não tem tamanho), lado a lado.
    #>
    param (
        [double]$Width,
        [int]$Count,
        [double]$MinWidth
    )

    if ($Count -le 1) { return 1 }
    if ([double]::IsNaN($Width) -or $Width -le 0) { return $Count }
    if (($Width / $Count) -ge $MinWidth) { return $Count }

    return 1
}


function Test-WinForgeHeroWide {
    <#
    O cartão da nota de saúde com a nota à direita da frase: só quando a frase e os botões ficam com pelo menos MinText
    (já com o tamanho do texto do Windows) ao lado da nota (ScoreWidth). Senão, a nota desce para baixo dos botões. Sem
    largura medida, ao lado.
    #>
    param (
        [double]$Width,
        [double]$ScoreWidth,
        [double]$MinText
    )

    if ([double]::IsNaN($Width) -or $Width -le 0) { return $true }

    return (($Width - $ScoreWidth) -ge $MinText)
}


function Get-WinForgeHeroBand {
    <#
    A faixa inclinada atrás da nota de saúde, no desenho do cartão (Width x Height, em pixels): um quadrilátero que começa
    no alto em Start (a partir da esquerda), vai até a direita e desce inclinado para a esquerda (Slant: quanto o lado de
    baixo avança), e duas linhas finas: Edge, no lado inclinado, e Trail, paralela a ele, Gap pixels à esquerda. Os pontos
    são pares (X, Y). $null quando a faixa não cabe (cartão sem tamanho, ou Start fora dele).
    #>
    param (
        [double]$Width,
        [double]$Height,
        [double]$Start,
        [double]$Slant,
        [double]$Gap = 12
    )

    if ($Width -le 0 -or $Height -le 0 -or $Start -le 0 -or $Start -ge $Width) { return $null }

    $bottom = [Math]::Max(0.0, $Start - [Math]::Max(0.0, $Slant))

    return [PSCustomObject]@{
        Points = @(@($Start, 0.0), @($Width, 0.0), @($Width, $Height), @($bottom, $Height))
        Edge   = @(@($Start, 0.0), @($bottom, $Height))
        Trail  = @(@([Math]::Max(0.0, $Start - $Gap), 0.0), @([Math]::Max(0.0, $bottom - $Gap), $Height))
    }
}


# ---------------------------------------------------------------------------
# Resumo da execução (o que a tela mostra sem os detalhes técnicos)
# ---------------------------------------------------------------------------

function Get-WinForgeActivityEntry {
    <#
    Uma linha da saída que vale para o resumo da execução: as mensagens de estado do WinForge ("[OK] texto", "[!]",
    "[X]", "[i]", "[..]"), as etapas ("[>] título"), as partes de um fluxo em etapas que não são etapas ("[>>] título",
    Write-WinForgePhase) e as etapas ignoradas de uma tabela de resultados ("[-]"). Devolve Kind (Ok | Warn | Bad | Info |
    Run | Step | Phase | Skip) e o texto sem a marca, ou $null para as demais linhas (tabelas, saída de programas, linhas
    em branco).
    #>
    param ([AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }

    # -cmatch: as marcas são exatamente estas ("[ok]" ou "[I]" não são mensagens do WinForge).
    if ($Text -cnotmatch '^\s*\[(OK|!|X|i|\.\.|>>|>|-)\]\s+(\S.*?)\s*$') { return $null }

    $kind = switch -CaseSensitive ($Matches[1]) {
        "OK" { "Ok" }
        "!" { "Warn" }
        "X" { "Bad" }
        "i" { "Info" }
        ".." { "Run" }
        ">>" { "Phase" }
        ">" { "Step" }
        "-" { "Skip" }
    }

    return [PSCustomObject]@{ Kind = $kind; Text = $Matches[2] }
}


function Get-WinForgeFactEntry {
    <#
    Uma linha "rótulo : valor" do WinForge (Write-WinForgeKeyValue: dois espaços, o rótulo e " : " em cinza-escuro e o
    valor), que entra no resumo da execução como um fato: o espaço livre depois de uma limpeza, a próxima execução de uma
    tarefa, a duração de uma etapa. Colors são as cores dos pedaços da linha, na ordem; a cor separa uma linha do
    WinForge da saída de um programa que por acaso tenha " : " (o ipconfig, por exemplo). Devolve Kind = "Fact", Label,
    Value, Text ("rótulo: valor"), Level (a cor do valor: Green = Ok, Yellow = Warn, Red = Bad, as outras = Normal) e Passing
    (Write-WinForgeKeyValue -Passing: os dois-pontos em cinza-claro), ou $null.
    #>
    param (
        [AllowEmptyString()][string]$Text,
        [string[]]$Colors = @()
    )

    if ([string]::IsNullOrWhiteSpace($Text) -or @($Colors).Count -lt 4) { return $null }
    if ($Colors[1] -ne "DarkGray" -or $Colors[2] -notin @("DarkGray", "Gray")) { return $null }
    if ($Text -notmatch '^  (\S.*?)\s* : (.*\S)\s*$') { return $null }

    $label = $Matches[1].Trim()
    $value = $Matches[2].Trim()

    if ($label.Length -gt 60) { return $null }

    $level = switch ([string]$Colors[3]) { "Green" { "Ok" } "Yellow" { "Warn" } "Red" { "Bad" } default { "Normal" } }

    return [PSCustomObject]@{ Kind = "Fact"; Label = $label; Value = $value; Text = "${label}: $value"; Level = $level; Passing = ($Colors[2] -eq "Gray") }
}


function Test-WinForgeShortOptionList {
    # Uma lista de marcar em que o nome e a descrição de todo item cabem lado a lado, até na janela mais estreita: nomes e
    # descrições curtos, com o texto do Windows no tamanho normal ou um pouco maior. Sem nenhuma descrição, não se aplica.
    param (
        [object[]]$Options = @(),
        [double]$TextScale = 1.0
    )

    if ($TextScale -gt 1.25) { return $false }

    $described = $false

    foreach ($option in $Options) {
        $about = [string]$option.Description
        if ($about.Trim().Length -gt 0) { $described = $true }
        if ($about.Length -gt 24 -or (([string]$option.Label).Length + $about.Length) -gt 60) { return $false }
    }

    return $described
}


function ConvertTo-WinForgePlainSentence {
    # Uma frase sem o que não muda o sentido dela (maiúsculas, espaços repetidos, o ponto final), para comparar.
    param ([AllowEmptyString()][string]$Text)

    return ($Text -replace '\s+', ' ').Trim().TrimEnd(".").ToLowerInvariant()
}


function Get-WinForgeUnsaidText {
    <#
    O que uma linha do resumo (Entry: Kind, Text, Label e Value) diz além da faixa de resultado: as frases dela que não estão
    inteiras no título nem no texto da faixa; "" quando a faixa já diz tudo. Também não diz nada a mais a linha que só manda
    fazer o que o botão do próximo passo faz (Next, o destino dele) e o espaço liberado que está no título.
    #>
    param (
        [Parameter(Mandatory)]$Entry,
        [AllowEmptyString()][string]$Title,
        [AllowEmptyString()][string]$Text,
        [AllowEmptyString()][string]$Next = ""
    )

    $line = [string]$Entry.Text
    $banner = " " + (ConvertTo-WinForgePlainSentence -Text "$Title. $Text") + "."

    if ([string]$Entry.Kind -eq "Fact") {
        $freed = ([string]$Entry.Label -eq (Get-WinForgeText 'Espaço liberado') -and (ConvertTo-WinForgePlainSentence -Text $Title).StartsWith((ConvertTo-WinForgePlainSentence -Text $Entry.Value) + " ", [StringComparison]::Ordinal))
        return $(if ($freed) { "" } else { $line })
    }

    if ([string]$Entry.Kind -notin @("Ok", "Info", "Warn", "Bad")) { return $line }

    if ($Next -and [string]$Entry.Kind -eq "Info") {
        # Com dois destinos, a linha diz mais do que o botão faz. Na lista da auditoria ("O que fazer: Use..."), cada ponto tem
        # o conselho dele, e o do botão continua ao lado dos outros.
        $reference = Find-WinForgeNavReference -Text $line
        $listed = $line.StartsWith(((Get-WinForgeText 'O que fazer: {0}.' "") -split ':')[0] + ":", [System.StringComparison]::Ordinal)

        if ($null -ne $reference -and [string]$reference.ItemId -eq $Next -and -not $listed -and $null -eq (Find-WinForgeNavReference -Text $line.Substring($reference.Start + $reference.Length))) { return "" }
    }

    # A frase tem de estar inteira na faixa, entre pontos ou vírgulas: "Rede reparada" não está dita em "Nenhuma rede reparada".
    $unsaid = @([regex]::Split($line, '(?<=[.!?])\s+') | Where-Object { $_.Trim() -and $banner -notmatch ('(?<=(?:^|[.,;:!?])\s*)' + [regex]::Escape((ConvertTo-WinForgePlainSentence -Text $_)) + '(?=[.,;:])') })

    return ($unsaid -join " ")
}


function Select-WinForgeResultLine {
    <#
    O resumo de uma ação que terminou: o texto de cada linha de Entries, na ordem, ou $null para a que sai. Saem as linhas de
    passagem (Passing, Write-WinForgeStatus -Passing) e as de andamento, o que a faixa de resultado já diz
    (Get-WinForgeUnsaidText), o que só explicava a pergunta cancelada e o título de seção que ficou sem nada. View é o de
    Get-WinForgeRunView. Os detalhes técnicos têm todas as linhas.
    Um fato de passagem (Write-WinForgeKeyValue -Passing) é o estado de antes: numa ação cancelada, ou que não achou o que
    fazer, ele continua valendo, e fica.
    #>
    param (
        [AllowEmptyCollection()][object[]]$Entries,
        [Parameter(Mandatory)]$View
    )

    $good = ([string]$View.Level -in @("Ok", "Muted") -and $View.ShowBanner)
    $undone = ($View.Canceled -and @($Entries | Where-Object { [string]$_.Kind -in @("Ok", "Bad") }).Count -eq 0)

    $lines = @(foreach ($entry in $Entries) {
            $kind = [string]$entry.Kind

            if ($entry.Passing -and $(if ($kind -eq "Fact") { [string]$View.Level -ne "Muted" } else { $kind -ne "Ok" -or $good })) { $null }
            elseif ($View.Interrupted) { [string]$entry.Text }
            elseif ($kind -eq "Run") { $null }
            elseif ($undone -and $kind -in @("Info", "Warn")) { $null }
            elseif (-not $View.ShowBanner) { [string]$entry.Text }
            else {
                $text = Get-WinForgeUnsaidText -Entry $entry -Title $View.BannerTitle -Text $View.ResultText -Next $View.Next
                if ($text) { $text } else { $null }
            }
        })

    # Um título de seção ou de parte fica enquanto alguma linha dele fica; o que já não tinha linhas no resumo fica quando o
    # que ele tem está nos detalhes (uma tabela: Uncovered mudou), e sai quando logo depois vem outro título.
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ([string]$Entries[$i].Kind -notin @("Section", "Phase")) { continue }

        $last = $i
        while ($last + 1 -lt $lines.Count -and [string]$Entries[$last + 1].Kind -notin @("Section", "Step", "Phase")) { $last++ }

        if ($last -gt $i) {
            if (@($lines[($i + 1)..$last] | Where-Object { $null -ne $_ }).Count -eq 0) { $lines[$i] = $null }
        }
        elseif ($i + 1 -lt $lines.Count -and $Entries[$i].Uncovered -eq $Entries[$i + 1].Uncovered) { $lines[$i] = $null }
    }

    return , $lines
}


function Get-WinForgeOverallProgress {
    <#
    O andamento da execução inteira, em porcentagem (com uma casa), na etapa Index de Total: as etapas anteriores já
    feitas mais Fraction (de 0 a 1) da etapa atual, que a ferramenta da vez informa. A barra de uma execução de 22 etapas
    não volta a zero a cada etapa. 0 sem etapas.
    #>
    param (
        [int]$Index,
        [int]$Total,
        [double]$Fraction = 0.0
    )

    if ($Total -le 0) { return 0.0 }
    if ([double]::IsNaN($Fraction) -or [double]::IsInfinity($Fraction)) { $Fraction = 0.0 }

    $part = [Math]::Max(0.0, [Math]::Min(1.0, $Fraction))
    $done = [Math]::Max(0, [Math]::Min($Total, $Index - 1))

    return [Math]::Min(100.0, [Math]::Round(100.0 * ($done + $part) / $Total, 1))
}


function Get-WinForgeSummaryLayout {
    <#
    As alturas do resumo e do cartão dele na tela de execução, para os detalhes técnicos caberem inteiros embaixo:
    SummaryMaxHeight, do topo do resumo até o cartão dos detalhes, menos o que fica embaixo dele no cartão do resultado (20
    de margem interna, 1 de borda), o espaço entre os cartões (14) e 2 de folga; e CardMaxHeight, sem limite.
    Usual: a altura de sempre do resumo, o máximo quando ele não é o conteúdo da tela (-Expanded) e a que vale antes de a
    tela ter tamanho. Quando não sobram nem 96 para o resumo (janela baixa, texto grande), ele fica inteiro e quem rola é o
    cartão, com o desfecho junto. HeroTop e SummaryTop: onde o cartão e o resumo começam, medidos do alto da tela.
    #>
    param (
        [double]$ViewHeight,
        [double]$HeroTop,
        [double]$SummaryTop,
        [double]$SummaryHeight,
        [double]$DetailsHeight,
        [double]$Usual = 232,
        [switch]$Expanded
    )

    $free = [double]::PositiveInfinity
    $room = $ViewHeight - $SummaryTop - $DetailsHeight - 37

    if ([double]::IsNaN($room) -or [double]::IsInfinity($room) -or $ViewHeight -le 0) {
        return [PSCustomObject]@{ SummaryMaxHeight = $Usual; CardMaxHeight = $free }
    }

    if ($room -lt [Math]::Min(96.0, $SummaryHeight)) {
        $card = [Math]::Floor($ViewHeight - $HeroTop - $DetailsHeight - 58)
        return [PSCustomObject]@{ SummaryMaxHeight = $free; CardMaxHeight = [Math]::Max(72.0, $card) }
    }

    $summary = $(if ($Expanded) { $room } else { [Math]::Min($Usual, $room) })
    return [PSCustomObject]@{ SummaryMaxHeight = [Math]::Max(96.0, [Math]::Floor($summary)); CardMaxHeight = $free }
}


function Test-WinForgeRuleLine {
    # A linha de traços que o WinForge desenha embaixo do título de uma seção.
    param ([AllowEmptyString()][string]$Text)

    return ($Text -match ('^\s*[' + [char]0x2500 + [char]0x2501 + '\-=]{4,}\s*$'))
}


function Get-WinForgeSectionTitle {
    <#
    O título de uma seção (Write-WinForgeSection): dois espaços e o texto em ciano, numa linha curta. Só é confirmado como
    seção quando a linha seguinte é a de traços (Test-WinForgeRuleLine). Devolve o título ou $null.
    #>
    param (
        [AllowEmptyString()][string]$Text,
        [string]$Color = ""
    )

    if ($Color -ne "Cyan") { return $null }

    if ($Text -notmatch '^ {1,4}(\S.*?)\s*$') { return $null }

    $title = $Matches[1]

    if ($title.StartsWith("[", [StringComparison]::Ordinal) -or $title.Length -gt 90) { return $null }

    return $title
}


function Get-WinForgeMessagePlan {
    <#
    O desenho de uma mensagem da janela (Show-GuiMessage): o ícone, a cor dele e os botões, da
    esquerda para a direita, em duas colunas de mesma largura, como nas caixas de diálogo do Windows 11 (o OK sozinho fica
    na coluna da direita). Cada botão tem Answer (OK, Yes ou No), Text, Kind (Primary, Secondary ou Danger) e Icon.
    - Buttons: OK ou YesNo. Default: a resposta que começa com o foco (o Enter), Yes ou No.
    - YesText e NoText: o verbo de cada botão ("Fechar mesmo assim", "Continuar"); sem eles, Sim e Não.
    - Danger: o Sim interrompe ou perde algo (parar a ação, fechar no meio dela): o botão de perigo, como nas perguntas que
      apagam sem volta. O destaque fica com a resposta padrão, quando ela não é a de perigo.
    - Icon: Information e Question levam o "i" (o Windows não recomenda o ponto de interrogação), Warning o aviso e Error
      o erro.
    Devolve Icon, IconColor (a chave da paleta), Buttons, DefaultAnswer e CancelAnswer (a resposta do Esc e do X da
    barra de título: o Não numa pergunta, o OK numa mensagem).
    #>
    param (
        [ValidateSet("OK", "YesNo")][string]$Buttons = "OK",
        [ValidateSet("Information", "Warning", "Error", "Question")][string]$Icon = "Information",
        [ValidateSet("Yes", "No")][string]$Default = "No",
        [string]$YesText = "",
        [string]$NoText = "",
        [string]$YesIcon = "",
        [switch]$Danger
    )

    $glyph = switch ($Icon) {
        "Warning" { @{ Name = "warning"; Color = "Warn" } }
        "Error" { @{ Name = "error-circle"; Color = "Bad" } }
        # A informação fica na cor discreta: o laranja do destaque, ao lado do vermelho de erro, parecia um alerta.
        default { @{ Name = "info"; Color = "Muted" } }
    }

    if ($Buttons -eq "OK") {
        return [PSCustomObject]@{
            Icon          = $glyph.Name
            IconColor     = $glyph.Color
            Buttons       = @([PSCustomObject]@{ Answer = "OK"; Text = (Get-WinForgeText 'OK'); Kind = "Primary"; Icon = "" })
            DefaultAnswer = "OK"
            CancelAnswer  = "OK"
        }
    }

    $yesKind = $(if ($Danger) { "Danger" } elseif ($Default -eq "Yes") { "Primary" } else { "Secondary" })
    $noKind = $(if ($Default -eq "No") { "Primary" } else { "Secondary" })

    return [PSCustomObject]@{
        Icon          = $glyph.Name
        IconColor     = $glyph.Color
        Buttons       = @(
            [PSCustomObject]@{ Answer = "Yes"; Text = $(if ($YesText) { $YesText } else { Get-WinForgeText 'Sim' }); Kind = $yesKind; Icon = $YesIcon }
            [PSCustomObject]@{ Answer = "No"; Text = $(if ($NoText) { $NoText } else { Get-WinForgeText 'Não' }); Kind = $noKind; Icon = "" }
        )
        DefaultAnswer = $Default
        CancelAnswer  = "No"
    }
}


Export-ModuleMember -Function *
