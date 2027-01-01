# Changelog

O que mudou em cada versão do WinForge. O detalhe de cada build está no [histórico de builds](https://github.com/guilhermehenn/winforge/blob/main/docs/historico-de-builds.md).

## 6.0.2 — 01/01/2027

A 6.0.2 corrige cinco problemas que apareceram no uso: o Otimizar que não voltava depois de desinstalar um jogo da Steam, a mesma atualização oferecida para sempre, o ajuste dos Widgets, que não pegava, os Detalhes técnicos vazios e a duração que contava a espera pela sua resposta. E Limpar o registro está de volta.

- **Desinstalar um jogo da Steam não prende mais o WinForge:** o pedido vai direto para a Steam, e o WinForge segue assim que o jogo sai do PC, com a Steam aberta ou não. Antes, com ela fechada, ele esperava a Steam inteira fechar. Ela também não abre mais como Administrador. O mesmo no Ubisoft Connect.
- **Nenhum instalador segura o Otimizar:** se um instalador ou desinstalador fica aberto ou parado, o WinForge percebe, segue para o próximo e diz o que houve. Vale para instalar, atualizar e desinstalar programas, para os navegadores, para a restauração do backup e para Remover aplicativos do Windows.
- **Atualizado só quando a versão muda:** depois de atualizar, o WinForge confere a versão instalada. Se o instalador termina e ela continua a mesma, como acontece com o Logitech G HUB, ele diz isso em vez de "atualizado".
- **A atualização que não pega não volta toda vez:** ela sai do Otimizar, de Atualizar todos, do Verificar o PC e do monitor, com uma linha que diz por quê. Em Atualizar programas > Escolher quais atualizar, dá para tentar de novo; e, quando sai outra versão, ela volta sozinha.
- **Os Detalhes técnicos não ficam mais vazios:** durante Reparar o Windows, a ferramenta do Windows escrevia dezenas de linhas em branco, que empurravam o texto para fora do painel. Elas não aparecem mais, aqui e em todas as ações, e o progresso fica numa linha só, também em Procurar erros no disco. Enquanto uma ação ainda não escreveu nada, o painel diz isso.
- **Limpar o registro voltou:** em Limpeza > Limpar o registro e, desmarcado, no Verificar o PC. Tira só referências a programas e arquivos que não existem mais, com backup, e o Histórico de mudanças desfaz tudo. Não deixa o PC mais rápido, e por isso não entra no Otimizar.
- **Desativar os Widgets saiu:** o Windows 11 recusa essa mudança de qualquer programa, e o ajuste voltava desmarcado toda vez. Para tirar o botão deles, use Configurações > Personalização > Barra de tarefas. Num PC em que ele já está em uso, a chave continua lá, para desfazer.
- **O que o Windows recusa não é recomendado de novo:** um ajuste que ele não deixa mudar neste PC sai das listas.
- **O andamento sem o 0% parado:** com um programa só, a barra mostra que algo está andando. E o WinForge pisca na barra de tarefas quando espera uma resposta com outra janela na frente.
- **A duração do Otimizar é a do trabalho:** o resumo, o histórico e o relatório não contam mais o tempo esperando a sua resposta. Antes, uma pergunta respondida horas depois virava horas de otimização.

## 6.0.1 — 26/12/2026

A 6.0.1 faz menos trabalho ao abrir, não deixa a janela parada à espera do Windows, termina cada ação com um resultado mais curto, fecha uma brecha de segurança e deixa o monitor e a atualização mais confiáveis.

- **Menos trabalho ao abrir:** há uma compilação a menos antes de a janela aparecer, e os textos em inglês e em espanhol são lidos mais rápido.
- **Sem paradas depois de abrir:** Ajustes do Windows, a busca, Sobre o WinForge e os atalhos usam o que o Início já leu do Windows; antes, cada um perguntava de novo, com a janela parada até a resposta.
- **A Proteção do Sistema com prazo:** ligá-la para criar um ponto de restauração não espera mais sem fim por um Windows travado.
- **O resultado diz cada coisa uma vez:** o que explicava a pergunta ("leva de 10 a 30 minutos") sai quando a ação termina, o resumo não repete a faixa do resultado, e o estado de antes ("Aberto agora: Não") sai quando a ação o mudou. Os detalhes técnicos continuam com tudo.
- **O relógio espera por você:** o tempo de uma ação não conta enquanto ela espera a sua resposta, e a duração aparece com a unidade ("1min 05s").
- **O texto grande do Windows chega aos ícones:** os ícones, as chaves e as caixas de marcar crescem com ele, na janela e no instalador.
- **Mais itens à vista:** em Desinstalar programas, o nome e a versão ficam numa linha só; e, numa janela baixa, a barra lateral mostra mais páginas.
- **O relatório começa pelo que importa:** os pontos graves e de atenção em cores, a segurança antes dos eventos e a lista dos ajustes no fim, em duas colunas.
- **O menu de texto em colunas:** as descrições alinhadas também no console de 80 colunas, e os valores longos com recuo.
- **Palavras do dia a dia:** "serviço de impressão" no lugar de "Spooler", e as pastas pessoais com o nome que o Explorador mostra (Imagens, e não Pictures).
- **Os avisos do monitor mais curtos,** cada um com o próprio título.
- **Mais seguro como Administrador:** o WinForge só carrega os módulos do Windows das pastas que só um Administrador muda. Antes, um programa comum podia deixar um módulo falso na pasta Documentos, e o WinForge o carregaria. Isso também faz o WinForge abrir direito a partir do PowerShell 7.
- **A atualização termina sozinha depois de uma queda de energia:** se o PC desligar no meio da troca dos arquivos, o WinForge a termina na próxima vez que você o abrir.
- **As chaves num PC de empresa:** quando uma política decide uma opção (o ID de publicidade, as notificações, o Sensor de Armazenamento e outras sete), a chave mostra o que vale de verdade, fica desligada e diz por quê; antes, ela mudava um valor que o Windows ignora.
- **O agendamento de GPU só com um driver que o aceita,** como nas Configurações do Windows.
- **A Proteção de Administrador do Windows 11:** com ela ligada, os avisos dizem o que acontece e como usar a sua conta.
- **Avisos mais exatos:** a auditoria diz quando a troca dos certificados da Inicialização segura parou num erro, e o ponto de restauração criado diz que o Windows 11 mais novo o guarda por até 60 dias.
- **A atualização espera um arquivo em uso:** quando o antivírus, o backup ou o OneDrive segura um arquivo do WinForge, ela tenta de novo por alguns segundos. Se não der, nada muda, e a mensagem diz isso; antes, ela dizia que alguns arquivos não tinham voltado.
- **O monitor não perde um aviso:** ele avisa da primeira tela azul do PC (antes, só da segunda em diante); ao abrir de novo, lê outra vez o que já pedia atenção, em vez de dizer "nada pedindo atenção"; o que acontece durante uma pausa aparece quando ela termina; e um aviso não se repete depois de resolvido.
- **Um Windows travado não segura a verificação:** quando o Windows para de responder, a verificação rápida termina em uns 2 minutos, e o relatório, em uns 3; antes, eram 8 e 10.
- **Gerenciar inicialização e a Auditoria de segurança mais firmes:** um valor estragado por outro programa no registro não derruba mais a tela. Com o endereço da pasta Downloads estragado, vale a pasta padrão. Em Gerenciar inicialização, uma única sobra de programa desinstalado aparece no resumo.
- **A busca mais certeira:** com uma letra a menos ("reprar o windows"), ela acha Reparar o Windows; "a internet não funciona" leva a Reparar a rede, "site não abre", ao teste da conexão, e "limpar o computador", à Limpeza rápida.
- **Certo em qualquer região do Windows:** num Windows em turco, o WinForge reconhece as peças pelo nome (antes, não oferecia a ferramenta de drivers da Intel); num em húngaro ou em tcheco, a busca acha as páginas enquanto você digita.
- **Os dados do Windows em dia:** o aviso de atualizações de segurança atrasadas passa a contar as de novembro de 2026.
- **A pergunta inteira à vista** numa tela pequena com o texto do Windows muito grande.

## 6.0 — 24/12/2026

A 6.0 arruma o desenho do WinForge de ponta a ponta, tira as siglas dos nomes, deixa as mensagens de erro mais claras e duas telas mais rápidas, e perde as duas ações que não deixavam o PC mais rápido.

- **A barra lateral inteira à vista:** todas as páginas cabem na janela no tamanho padrão, sem rolar.
- **Nomes que dizem o que a ação faz:** Procurar erros no disco, Verificar os arquivos do Windows, Testar a conexão, Atualizar o antivírus... A ferramenta (DISM, SFC, CHKDSK, winget) fica na dica, e a busca continua achando pelos nomes antigos. Os resultados do reparo também falam sem as siglas.
- **O texto grande do Windows cabe em toda a janela:** os nomes aparecem inteiros nos três idiomas, até 225%.
- **Um sentido para cada ícone:** onze desenhos novos (a impressora, a memória, a Microsoft Store e outros).
- **O resultado mais direto:** sem o desfecho repetido, sem os avisos que já foram respondidos e com o verbo em cada botão.
- **O menu de texto como a janela:** as páginas nos mesmos grupos e na mesma ordem (os números mudaram), e as descrições alinhadas num console largo.
- **O monitor mostra que algo pede atenção:** um ponto âmbar no ícone da bandeja, até o problema passar.
- **O motivo de um erro no idioma da tela:** quando o Windows recusa uma mudança, a mensagem sai em português, inglês ou espanhol em todas as telas; antes, algumas terminavam em inglês, ou com dois pontos finais.
- **As chaves batem com as Configurações do Windows:** desativar a personalização da digitação, os resultados da web na busca do Iniciar e os pedidos de opinião também aparece desativado nas Configurações; e desativar os recentes do Explorador tira também a seção Recomendado do Windows 11.
- **Sem promessa a mais:** Liberar memória e Limpar o registro saíram, porque não deixavam o PC mais rápido: o Windows já libera a memória quando ela falta, e a Microsoft não dá suporte a limpadores de registro. O Histórico de mudanças continua desfazendo as limpezas do registro já feitas. Acelerar agora apaga os temporários e mostra os programas que mais pesam, com o botão para fechá-los.
- **Cada opção só onde vale:** as dicas da tela de bloqueio avisam quando o Destaque do Windows as mantém; e o agendamento de GPU só aparece no Windows que tem o recurso.
- **As perguntas cabem em qualquer janela:** a lista mostra pelo menos duas linhas ou, quando nem isso cabe, a pergunta rola. As respostas ficam sempre à vista, também num notebook pequeno com o texto do Windows em 225%. E a janela não trava mais refazendo o tamanho da pergunta.
- **Parar não deixa nada pela metade:** o que já mudou entra no Histórico de mudanças, com o desfazer, e os serviços desligados pelo reparo voltam a ligar, seja qual for o instante do Parar ou do fechar. Fechar no meio de uma ação não trava mais a janela: ela fecha sozinha quando a ação termina de parar.
- **Toda chave entra no Histórico:** também a que já estava mudada fora do WinForge; usar a chave de novo, ou desfazer, devolve exatamente o que havia. Uma chave só passa por cima de uma política da empresa depois de perguntar, e os recomendados, os perfis e a importação a deixam como está.
- **O que mudou, à vista:** os detalhes técnicos de um ajuste mostram cada valor do registro que mudou, com o de antes e o de agora.
- **Não espera sem fim:** o BitLocker, o antivírus, os aplicativos da Microsoft Store e o ponto de restauração têm prazo; com o Windows travado, a tela diz o que houve. A página Desempenho e o Parar respondem mesmo com o Windows ocupado.
- **Auditoria de segurança mais fiel:** ela diz se a Inicialização segura já tem os certificados novos (os antigos venceram em 2026), e o Windows Defender desativado, sem outro antivírus, aparece como desligado, e não como sem leitura.
- **O desfazer não deixa rastro:** as chaves de registro vazias, a marca do Gerenciador de Tarefas e o backup de uma troca de DNS que não valeu saem junto.
- **A busca entende o jeito de falar:** "o windows não atualiza", "o wifi não funciona", "programas que abrem sozinhos", "demora para ligar" ou "mudar o idioma" acham a ação certa, nos três idiomas.
- **Mais rápido:** a lista de Desinstalar programas aparece antes, e Encontrar arquivos duplicados compara os arquivos em menos tempo, com os mesmos resultados.

## 5.0.2 — 18/12/2026

A 5.0.2 deixa o WinForge mais firme onde ele já estava: instalar e atualizar, a janela, o menu de texto e o Histórico de mudanças.

- **A atualização que falha no meio volta inteira:** com o disco cheio no meio da troca, os arquivos voltam todos ao que eram, também o que ficou pela metade; antes, um arquivo cortado podia impedir a versão de antes de abrir.
- **Instalar e abrir em mais lugares:** o instalador e o menu de texto funcionam numa unidade de rede mapeada; aberto por um programa de 32 bits, o WinForge roda em 64 bits; a desinstalação não deixa a marca do monitor no Gerenciador de Tarefas; a cópia da versão de antes sai depois de instalar; a atualização pela janela leva uns 2 segundos a menos; e o log do instalador diz o que foi feito.
- **A janela reabre inteira na tela:** num notebook de tela baixa, depois de usar um monitor maior ou com o arranjo dos monitores trocado, ela volta inteira para o monitor que tem a maior parte dela, acima da barra de tarefas.
- **O Histórico de mudanças na ordem certa:** as mudanças ficam na ordem em que foram feitas, também com o relógio do PC errado, e a mudança que não consegue entrar nele é avisada.
- **O menu de texto em consoles estreitos:** cabe de 40 colunas em diante e fica alinhado no console de 80 colunas.
- **Mais firme:** Remover atalhos quebrados não entra em atalhos de pasta do Menu Iniciar; Trocar o servidor DNS e os desfazer desistem em 60 segundos quando o Windows não responde; um `settings.json` estragado volta da cópia anterior; e o Pacote de suporte leva o log de hoje, mesmo depois de um tempo com o relógio adiantado.
- **O desenho:** a mesma ação com o mesmo ícone em todas as telas; o Esvaziar vermelho na pergunta da Lixeira do Otimizar; as mensagens, o instalador e o relatório sem erro técnico cru; os resumos da Rede e da Personalização mais curtos; na barra lateral com o texto grande, o nome que não cabe termina em reticências, com o nome inteiro na dica; o relatório nas cores do WinForge; e o ícone da bandeja nítido.

## 5.0.1 — 10/12/2026

Corrige a janela do instalador, que não abria no Windows na 5.0.

- **A janela do instalador abre:** na 5.0, instalar, atualizar e desinstalar caíam nas perguntas do console, porque o Windows recusava as cores do tema da janela. Agora a janela abre; se um dia não abrir, o motivo fica no log.

## 5.0 — 10/12/2026

A 5.0 cuida do primeiro contato com o WinForge e do uso de todo mês: instalar, atualizar e desinstalar ganham uma janela no desenho dele, no lugar das perguntas de sim ou não no console, e o Otimizar ganha três níveis, do rápido ao completo.

- **Instalar numa janela:** o que vai acontecer, a pasta e o atalho na Área de Trabalho numa caixa; cada passo aparece enquanto acontece, e o fim diz onde o WinForge ficou, com "Abrir o WinForge agora".
- **Desinstalar numa janela:** o que sai do PC, os dados numa caixa desmarcada e, no fim, o que saiu e o que ficou.
- **Atualizar com um clique, com o andamento:** uma janela pequena enquanto os arquivos são trocados.
- **No jeito do Windows:** o tema claro ou escuro, o contraste alto e o tamanho do texto do Windows, com o teclado e o Narrador.
- **Otimizar em três níveis:** a Rápida (alguns minutos, sem perguntas), a Recomendada (a rotina do mês: proteção, atualizações e limpeza, já marcada) e a Completa (também repara o Windows e o disco e revisa com você programas, inicialização e ajustes, como antes).
- **Início mais claro:** depois de uma otimização rápida, a última manutenção diz isso (a rápida não conta como a do mês); com o WinForge aberto sem Administrador, os botões que pedem Administrador mostram o escudo.
- **Manutenção mais clara:** a limpeza que roda sozinha todo mês se chama Manutenção agendada em todo lugar, também no Início e no instalador; o Histórico de manutenções diz quando houve uma otimização rápida depois da última manutenção; e ligar a Proteção do Sistema para criar um ponto de restauração passa a constar no Histórico de mudanças.
- **Limpeza mais segura:** o que a Limpeza apaga como Administrador (a Temp do Windows, os relatórios de erro, o cache da Otimização de Entrega e os despejos de memória) vem das pastas que o próprio Windows informa, e não das variáveis de ambiente da conta, que qualquer programa troca; Limpar o registro e Remover atalhos quebrados param, com o motivo, quando essas variáveis apontam para outro lugar; e o que sai da pasta Downloads passa a constar no Histórico de mudanças.
- **Inicialização mais confiável:** com as variáveis de ambiente da conta trocadas, Gerenciar inicialização não oferece mais para remover, como sobra de programa desinstalado, um item do próprio Windows, e diz por quê; o conselho "do Windows; melhor deixar ligado" vem da pasta que o Windows informa; o número do que abre com o Windows é o mesmo do Verificar o PC e do Gerenciador de Tarefas, com as tarefas agendadas numa linha à parte; e parar no meio deixa no Histórico de mudanças, com o desfazer, o que já tinha mudado.
- **Reparo no disco do Windows:** Verificar o sistema de arquivos (CHKDSK), o reparo do disco agendado e Otimizar a unidade agem sempre no disco que o próprio Windows informa, e não no que uma variável de ambiente da conta aponta (o mesmo na etapa da unidade do Otimizar e em Limpeza > Apagar o espaço livre); e o reparo do disco agendado no fim do Otimizar passa a constar no Histórico de mudanças, como quando o Reparo o agenda.
- **Diagnóstico mais fiel ao PC:** buscar "tela preta" ou "reinício inesperado" leva a Telas azuis e a Eventos críticos (no Windows 11 mais novo, a tela do erro é preta); e Sobre este PC, Discos e espaço livre e o relatório mostram o nome do PC, a conta e o disco do Windows como o próprio Windows os informa, e não como uma variável de ambiente da conta aponta.
- **Rede mais cuidadosa:** com o PC usado pela Área de Trabalho Remota, o reparo de rede do Otimizar não derruba a conexão, também quando a sessão começou no próprio PC; com o Windows sem responder sobre os adaptadores de rede, Trocar o servidor DNS e Desfazer a troca de DNS dizem isso, em vez de mandar ligar o Wi-Fi ou o cabo; e parar no meio o reparo de rede, a troca de DNS ou o acerto do relógio deixa no Histórico de mudanças o que já tinha mudado.
- **Segurança com uma segunda chance:** na Chave de recuperação do BitLocker, a pasta digitada que não existe é perguntada de novo, com o motivo, como já acontecia na Verificar uma pasta; e, quando o caminho não serve nem na terceira vez, a faixa das duas telas diz o motivo e oferece "Tentar de novo".
- **Atualizações com o que mudou à vista:** parar no meio Manter programas na versão atual, Atualizar programas (também na etapa do Otimizar) ou Corrigir o Windows Update deixa no Histórico de mudanças o que já tinha mudado, com o desfazer dos programas marcados; a ferramenta instalada por Ferramentas do fabricante passa a constar nele; e, com o winget sem responder, Atualizar programas e Manter programas na versão atual dizem isso e oferecem "Tentar de novo".
- **Programas com o que mudou à vista:** parar no meio Instalar programas essenciais, Buscar e instalar, Remover aplicativos do Windows ou Restaurar a partir de um backup deixa no Histórico de mudanças o que já tinha mudado; com o winget sem responder, Listar programas instalados e Desinstalar programas dizem isso; Buscar e instalar, os Recursos opcionais sem leitura e a pasta que não serve no Backup e na Restauração oferecem "Tentar de novo"; e o LEIA-ME do backup sai inteiro no idioma do WinForge.
- **Ajustes do Windows com o que mudou à vista:** parar no meio um ajuste (pela chave, num perfil, nos recomendados, numa importação ou na revisão do Otimizar) ou a troca das teclas do idioma deixa no Histórico de mudanças o que já tinha mudado; Exportar ajustes aplicados, Importar ajustes e Desfazer ajustes do WinForge, quando não conseguem gravar ou ler o arquivo, dizem o motivo e oferecem "Tentar de novo"; e, com o WinForge aberto com a senha de outra conta, o relatório marca os ajustes do perfil do usuário como "Outra conta", como a página.
- **Personalização com o caminho de volta:** quando uma chave reinicia o Explorador e o Windows não o abre de novo, a tela e a faixa dizem como trazê-lo de volta (Ctrl + Shift + Esc e, no Gerenciador de Tarefas, Executar nova tarefa com explorer); e, no Windows 11 21H2, Recomendações no Iniciar e Clima e notícias na tela de bloqueio deixam de aparecer, como o botão do Copilot e os segundos no relógio, porque essa versão não os tem.
- **Sobre o WinForge com Tentar de novo:** quando Verificar nova versão não consegue consultar o GitHub, ou o download falha ou chega diferente do publicado, e quando Conferir dados online ou o Pacote de suporte não dão certo, a faixa oferece "Tentar de novo"; o download, a instalação com um clique e as outras falhas da página dizem o motivo legível, com um ponto só; e, no Pacote de suporte, Mostrar o arquivo na pasta diz quando a pasta não abre.
- **Busca e barra lateral:** a busca acha a palavra no singular quando a tela a tem no plural, e o contrário, também quando um não começa pelo outro ("nível" acha os níveis do Otimizar; "conexões", "itens", "imagens" e "monitores" acham o que têm), e a linha sob o título diz a palavra usada; a busca corrigida escreve com acento as palavras que estão só na frase inteira de um item; e, com o texto do Windows grande, o nome de uma página que não cabe na barra lateral passa para a linha de baixo, em vez de ficar cortado.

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
