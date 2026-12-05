# Monta o Brand Kit do WinForge (a pasta e o WinForge-Brand-Kit.zip) a partir de brand/, de assets/ e da janela.
# Uso: python build.py [--saida PASTA]   (padrão: dist/, na pasta do repositório, fora do git)
import argparse
import os
import shutil
import tempfile
import zipfile

import images
import kit
import manual
from common import REPO, SITE, VERSION, VERSION_DATE, export_design, write_text


def readme(design):
    n_icons = len(design["Icons"])
    return f"""WinForge · Brand Kit (kit de marca) · versão {VERSION} · {VERSION_DATE}

Os arquivos da marca do WinForge, prontos para usar no site, nas redes, em apresentações e em materiais
impressos. As regras de uso estão no Manual-da-marca-WinForge.pdf: leia antes de usar o logo.

O QUE TEM EM CADA PASTA

01-logo
  assinatura             A bigorna e o nome: a forma principal (fundo claro, fundo escuro, preto e branco).
  assinatura-com-icone   O ícone do programa ao lado do nome, só para fundo claro.
  simbolo                A bigorna sozinha.
  nome                   O nome WinForge sozinho, em contornos (não precisa da fonte).
  icone                  O ícone do programa: SVG, PNG de 16 a 1024 px e o winforge.ico do Windows.
02-cores                 As cores em JSON, CSS, GIMP/Inkscape (.gpl) e Adobe (.ase), e a folha das cores (PNG).
03-tipografia            A fonte Inter (OTF), com a licença SIL Open Font License 1.1 (OFL.txt).
04-icones-da-interface   Os {n_icons} ícones de traço da janela do WinForge, em SVG (24 x 24). Como na janela, o
                         traço tem 1,5 px na tela em qualquer tamanho.
05-redes-sociais         Compartilhamento do site (pt, en, es), prévia do GitHub, capas do LinkedIn (perfil e
                         página da empresa) e do X, e foto de perfil.
06-site                  favicon.ico, favicon.svg, os ícones do celular, o site.webmanifest e as linhas para o
                         <head> do site, com as da imagem de compartilhamento (no-head-do-site.html).
07-elementos-graficos    Os dez traços da nota de saúde, a faixa inclinada (tema claro e escuro) e o brilho
                         da forja (SVG e CSS).

QUAL ARQUIVO USAR

  No site e em documentos ......... SVG (fica nítido em qualquer tamanho).
  Em redes, slides e e-mail ....... PNG (fundo transparente).
  Em atalhos e no Windows ......... 01-logo/icone/winforge.ico.
  Fundo claro ..................... arquivos "fundo-claro"; fundo escuro: "fundo-escuro".
  Impressão em uma cor ............ arquivos "preto" ou "branco".
  Capas das redes ................. depois de publicar, confira no celular: cada aparelho corta as bordas
                                    de um jeito.

O ESSENCIAL

  - O nome é sempre WinForge: junto, com W e F maiúsculos.
  - Não estique, não gire, não troque as cores e não ponha sombra no logo.
  - O laranja só no que pede ação. O resto é grafite e osso.
  - Windows, Microsoft Defender e Windows Update são marcas da Microsoft: use os nomes só para dizer o
    que o WinForge faz, sem o logotipo do Windows. O WinForge não é um produto da Microsoft.

O QUE MUDOU NA {VERSION}

  - Os ícones da interface ficam com o traço de 1,5 px em qualquer tamanho, como na janela (antes, o
    traço afinava nos pequenos e engrossava nos grandes).
  - As capas do LinkedIn e do X com a frase maior, no meio, longe das bordas que o celular corta. A capa
    da página da empresa no LinkedIn é nova.
  - A faixa inclinada e o brilho da forja viraram arquivos, e o brilho é um só nas imagens e no manual.
  - As linhas do <head> trazem as da imagem de compartilhamento de cada idioma.
  - O CSS das cores traz também as de estado, com os mesmos nomes de brand/cores.css.
  - O manual com a Inter embutida do jeito que as gráficas pedem, os marcadores das páginas e o texto
    das imagens para leitores de tela.

{SITE}
"""


def make_zip(folder, dest):
    """O zip com a pasta WinForge-Brand-Kit dentro, em ordem, com as pastas."""
    root = os.path.dirname(folder)
    entries = []
    for base, dirs, files in os.walk(folder):
        dirs.sort()
        entries.append(base)
        entries += [os.path.join(base, f) for f in sorted(files)]
    if os.path.exists(dest):
        os.remove(dest)
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for path in entries:
            arc = os.path.relpath(path, root).replace(os.sep, "/")
            if os.path.isdir(path):
                z.write(path, arc + "/")
            else:
                z.write(path, arc)
    return dest


def main():
    parser = argparse.ArgumentParser(description="Monta o Brand Kit do WinForge.")
    parser.add_argument("--saida", default=os.path.join(REPO, "dist"), help="a pasta onde gravar o kit e o zip")
    args = parser.parse_args()

    out = os.path.abspath(args.saida)
    folder = os.path.join(out, "WinForge-Brand-Kit")
    with tempfile.TemporaryDirectory(prefix="winforge-brand-kit-") as work:
        design = export_design(os.path.join(work, "design.json"))
        kit.build(folder, design)
        images.build(folder, os.path.join(work, "html"))
        manual.build(folder, os.path.join(work, "manual"), design)
    leia = os.path.join(folder, "LEIA-ME.txt")
    write_text(leia, readme(design), crlf=True)
    with open(leia, "r+b") as f:  # com a marca de UTF-8, para os acentos em qualquer editor do Windows
        data = f.read()
        f.seek(0)
        f.write(b"\xef\xbb\xbf" + data)
    shutil.rmtree(os.path.join(out, "__pycache__"), ignore_errors=True)
    dest = make_zip(folder, os.path.join(out, "WinForge-Brand-Kit.zip"))
    count = sum(len(files) for _, _, files in os.walk(folder))
    print(f"ok: {count} arquivos em {folder}")
    print(f"ok: {dest}")


if __name__ == "__main__":
    main()
