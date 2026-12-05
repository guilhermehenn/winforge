# Changelog

O que mudou em cada versão publicada do WinForge. O detalhe de cada build está no [histórico de builds](https://github.com/guilhermehenn/winforge/blob/main/docs/historico-de-builds.md).

## 4.5 — 05/12/2026

A 4.5 revisa cada tela da 4.0 pelo desenho, pela integração com o Windows, pela segurança e pelo código. O WinForge fica mais seguro quando roda como Administrador, não para quando o Windows demora a responder e diz com mais clareza o que aconteceu e o que fazer.

- **Mais seguro como Administrador:** as senhas do Wi-Fi, o pacote de suporte e o backup do DNS ficam em pastas e chaves que só os Administradores alteram; o que o WinForge abre ou apaga como Administrador vem das pastas que o próprio Windows informa, e não de variáveis que qualquer programa da conta pode trocar.
- **Não fica parado:** o WMI, os logs do Windows, o Windows Defender, o winget, a rede e o Windows Update têm prazo; sem resposta, a tela diz o que houve, em vez de esperar sem fim.
- **Com a conta de outro Administrador:** as pastas, as Configurações, os atalhos, o backup e os ajustes exportados são os de quem usa o PC.
- **Auditoria de segurança mais completa:** as exclusões arriscadas do antivírus, pela lista da Microsoft.
- **Telas mais claras:** as faixas dizem o motivo e o próximo passo, com o botão certo; o texto grande, o teclado, o Narrador e a busca (com acentos, hífens e a correção de digitação) funcionam melhor.
- **Atualização mais segura:** a versão nova é conferida de novo e preparada numa pasta que só o Administrador altera antes de ser instalada.

## 4.0 — 22/11/2026

A 4.0 é a versão para divulgar: o WinForge passa a se instalar, a se atualizar com um clique e a se desinstalar como um programa do Windows, e **avisa antes do problema**.

- **Instalar com dois cliques:** o **WinForge-Setup.cmd** instala em Arquivos de Programas, cria o atalho e entra em **Configurações > Aplicativos**, de onde se desinstala.
- **Atualizar com um clique:** **Sobre o WinForge > Verificar nova versão** instala a versão nova sozinho; se algo falhar no meio, os arquivos anteriores voltam.
- **Avisa antes do problema:** o monitor avisa quando o disco dá sinais de falha, as telas azuis vêm com a causa provável, e o teste de memória do Windows é agendado e lido pelo WinForge.
- **Guarda o que importa:** a chave de recuperação do BitLocker e a senha do Wi-Fi, sem passar pelo log.
- **Visual novo:** a fonte do Windows 11, o laranja da bigorna do ícone, títulos grandes em negrito, as páginas em listas e a barra lateral em grupos; o Início com a nota em destaque; a janela segue o contraste alto e o tamanho do texto do Windows.
- **Três idiomas:** português, inglês e espanhol, seguindo o idioma do Windows.

## 3.69 — 15/11/2026

- **Verificar o PC:** armazenamento, proteção, atualizações e outros pontos de atenção num lugar só, com a correção dos itens marcados.
- **Otimizar:** a manutenção reorganizada em etapas de segurança, atualização, limpeza e reparo.
- **Desempenho:** os programas que mais usam recursos, a inicialização e a liberação de memória.
- **Segurança:** a auditoria da proteção do Windows.
- **Atualizações:** atualizações do Windows e de drivers pela janela do WinForge.
- **Limpeza:** uso do espaço, arquivos duplicados, atalhos quebrados e restos de programas.
- **Histórico de mudanças:** o que foi alterado, com desfazer onde há suporte.
- **Monitor na bandeja:** avisos de pouco espaço, problemas de proteção e manutenção pendente.
- **Rede:** relatório do Wi-Fi e troca e volta do DNS.
- **Backup antes de formatar:** programas, drivers, ajustes e, se escolhido, redes Wi-Fi.
- **Nova versão e dados online:** consulta de versões novas do WinForge e atualização do catálogo de programas.

## 3.6 — 15/10/2026

- Manutenção recomendada e reparo do Windows melhorados, com nova verificação depois das tentativas de reparo do DISM e do SFC.
- Teste de velocidade da internet sem informações duplicadas.
- Funções internas obsoletas removidas e código reorganizado.

## 2.0 — 19/07/2026

- Manutenção recomendada revisada e novo menu de reparo (CHKDSK, DISM e SFC).
- Atualização seletiva de programas pelo winget, com vários IDs de uma vez.
- Otimização e desfragmentação de unidades.
- Limpeza de arquivos melhorada.
- Novo menu de personalização do Windows.
- Menu do terminal reorganizado e correções de estabilidade.

## 1.0 — 05/07/2026

Primeira versão pública: instalar, atualizar, listar e desinstalar programas pelo winget, limpar arquivos temporários, diagnóstico do Windows, informações do computador e manutenção recomendada.
