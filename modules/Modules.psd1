# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# Lista dos módulos do WinForge. Os pontos de entrada (WinForge.Console.ps1, WinForge.Gui.ps1 e
# WinForge.Setup.ps1) e as ações que rodam dentro da janela leem este arquivo; assim a lista existe em um lugar só.
#
#   Common  - tudo o que as ações usam (importado em todos os contextos)
#   Console - menus de texto (apenas WinForge.Console.ps1)
#   Gui     - ponte entre a janela e as ações (apenas WinForge.Gui.ps1, na thread da janela)
#   Setup   - a janela do instalador (apenas WinForge.Setup.ps1; sem eles, o instalador segue no console)
@{
    Common  = @(
        'Core',
        'Console',
        'Shortcuts',
        'Shell',
        'Launcher',
        'AppUpdate',
        'Install',
        'Cleanup',
        'CleanupTools',
        'Repair',
        'Software',
        'Network',
        'NetworkTools',
        'Diagnostics',
        'WindowsUpdate',
        'Startup',
        'Hardware',
        'Security',
        'Reports',
        'Tweaks',
        'Backup',
        'WindowsFeatures',
        'PreinstalledApps',
        'Maintenance',
        'Schedule',
        'Catalog',
        'Journal',
        'WindowsSupport',
        'RegistryCleaner',
        'Performance',
        'Drivers',
        'Checkup',
        'Agent',
        'Navigation',
        'Home'
    )

    Console = @(
        'Menus'
    )

    Gui     = @(
        'GuiHost',
        'GuiDesign'
    )

    Setup   = @(
        'GuiDesign',
        'SetupWindow'
    )
}
