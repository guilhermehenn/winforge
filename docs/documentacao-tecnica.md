# WinForge — documentação técnica

**Atualizada em:** 01/01/2027 · **Vale para:** a versão 6.0.2

**Para quem é:** quem vai manter, revisar ou estender o WinForge. A [parte de produto](#produto) diz o que ele é, para quem e por que se comporta como se comporta. A [parte de desenvolvimento](#desenvolvimento) diz como ele é feito, onde fica cada coisa e o que não pode quebrar ao mudar o código. Quem chega agora começa por [Comece por aqui](#5-comece-por-aqui).

**De onde vêm os dados:** tudo aqui foi conferido no código. Os números (páginas, itens, ajustes, funções, textos) foram contados nele e mudam a cada versão. Quando o código e este documento discordarem, vale o código; este documento diz onde olhar.

**Os outros documentos:** o [índice da pasta docs](README.md) diz o que cada um tem. Para quem só usa o WinForge, o [README](../README.pt-BR.md).

## Sumário

**Produto**
1. [O que é o WinForge](#1-o-que-é-o-winforge)
2. [Princípios do produto](#2-princípios-do-produto)
3. [As telas e o que cada uma faz](#3-as-telas-e-o-que-cada-uma-faz)
4. [Os fluxos principais](#4-os-fluxos-principais)

**Desenvolvimento**

5. [Comece por aqui](#5-comece-por-aqui)
6. [Requisitos e o repositório](#6-requisitos-e-o-repositório)
7. [Arquitetura](#7-arquitetura)
8. [A tabela de navegação](#8-a-tabela-de-navegação)
9. [O contrato de uma ação](#9-o-contrato-de-uma-ação)
10. [A janela](#10-a-janela)
11. [O menu de texto e a linha de comando](#11-o-menu-de-texto-e-a-linha-de-comando)
12. [O monitor na bandeja, a manutenção agendada e rodar sem Administrador](#12-o-monitor-na-bandeja-a-manutenção-agendada-e-rodar-sem-administrador)
13. [Instalar, atualizar e desinstalar](#13-instalar-atualizar-e-desinstalar)
14. [Ajustes do Windows](#14-ajustes-do-windows)
15. [Histórico de mudanças e desfazer](#15-histórico-de-mudanças-e-desfazer)
16. [Dados, estado e integração com o Windows](#16-dados-estado-e-integração-com-o-windows)
17. [O que vai para a internet](#17-o-que-vai-para-a-internet)
18. [Idiomas](#18-idiomas)
19. [O visual da janela](#19-o-visual-da-janela)
20. [Regras de engenharia](#20-regras-de-engenharia)
21. [Como estender](#21-como-estender)
22. [Montar e publicar uma versão](#22-montar-e-publicar-uma-versão)
23. [Riscos e limitações conhecidas](#23-riscos-e-limitações-conhecidas)
24. [Glossário](#24-glossário)
25. [Documentos relacionados](#25-documentos-relacionados)

---

# Produto

## 1. O que é o WinForge

O WinForge cuida de um PC com Windows num lugar só: limpa, repara, atualiza, mostra o que está errado e avisa antes de o problema aparecer. É feito em PowerShell, de código aberto (GNU GPL, versão 3 somente), e roda no Windows PowerShell 5.1 que já vem no Windows 10 e no 11, sem instalar mais nada.

**Para quem:**
- **quem usa o PC e não é técnico:** abre o WinForge, vê a nota de saúde no Início e clica em Otimizar ou em Verificar o PC. As perguntas vêm em palavras simples, e o resultado diz o que mudou e o que ainda pede atenção;
- **quem cuida dos PCs da família ou de um escritório pequeno:** usa as ferramentas uma a uma (Limpeza, Reparo, Rede, Ajustes do Windows), o histórico de mudanças para voltar atrás, o relatório e o pacote de suporte;
- **quem automatiza:** usa a linha de comando (`-Action Check -Json`, `-Action Report`) em tarefas e scripts.

**Como ele chega à pessoa:**

| Superfície | O que é | Quem abre |
|---|---|---|
| Janela | A interface principal (WPF), com barra lateral, cartões e as ações rodando dentro dela | `WinForge.cmd` ou o atalho do Menu Iniciar |
| Menu de texto | As mesmas páginas e ações num terminal | `WinForge-Console.cmd` |
| Monitor na bandeja | Um ícone perto do relógio que só lê e avisa | O Windows, ao entrar na conta (opcional) |
| Manutenção agendada | Uma limpeza leve e um relatório por mês | O Agendador de Tarefas (opcional) |
| Linha de comando | Verificação rápida, relatório e atalho, sem menu | Scripts e tarefas |
| Instalador | Instala, atualiza e desinstala | `WinForge-Setup.cmd` e Configurações > Aplicativos |

**Idiomas:** português, inglês e espanhol, seguindo o idioma do Windows ou a escolha em Sobre o WinForge > Idioma.

## 2. Princípios do produto

São as regras que explicam as decisões do código. Ao propor uma mudança, confira se ela respeita cada uma.

1. **Perguntar antes do que tem peso.** As ações que apagam, desinstalam ou mexem fundo no sistema perguntam antes, e o que apaga sem volta vem com o botão vermelho. O que é leve e seguro (Acelerar agora, atualizar as assinaturas do antivírus) roda num clique; numa chave de ajuste, o próprio clique é a confirmação. O que só lê não pede confirmação.
2. **Sozinho, só o que é seguro.** O que roda sem ninguém olhando (a manutenção agendada, o monitor) só lê ou apaga temporários com mais de 7 dias. Não esvazia a Lixeira, não repara, não atualiza e não mexe em ajustes.
3. **Dá para voltar atrás.** Cada ajuste guarda o valor original antes de mudar. As mudanças no PC entram no histórico de mudanças, com o desfazer quando existe. O Otimizar recomendado e o completo começam por um ponto de restauração.
4. **Dizer o que aconteceu, com palavras.** Cada ação termina com uma faixa que diz o resultado ("PC otimizado", "3 ameaças pedem ação"), o motivo do que falhou e, quando existe, um botão para o próximo passo. O erro do Windows chega à pessoa sem o embrulho técnico do PowerShell (`ConvertTo-WinForgeReadableError`).
5. **Não prometer o que não pode cumprir.** A nota de saúde é "uma leitura rápida do que o WinForge consegue ver", não um laudo: com uma leitura faltando ela não fica verde. O que não deixa o PC mais rápido não promete isso: não há botão que esvazia a memória (o Windows já faz isso quando falta), e Limpar o registro diz na tela que só tira entradas que levam a lugar nenhum e fica fora do Otimizar (a Microsoft não dá suporte a limpadores de registro, KB 2563254).
6. **Respeitar as escolhas da pessoa.** O que a pessoa ligou no Windows (as atualizações antecipadas, por exemplo) não é desligado a cada Otimizar. A aparência (a barra de tarefas, a área de trabalho, as cores) é gosto: a revisão do Otimizar não a oferece, e nenhum ajuste dela é recomendado. As listas de remover programas e aplicativos não têm "marcar todos".
7. **Os dados ficam no PC.** O WinForge não tem conta, nem telemetria, nem envio de dados do PC. O que ele baixa e consulta na internet está na [seção 17](#17-o-que-vai-para-a-internet). Segredos (a senha do Wi-Fi, a chave do BitLocker) aparecem na tela, mas nunca vão para o log.
8. **As duas interfaces são uma só.** A janela e o menu de texto leem a mesma tabela de navegação e rodam as mesmas funções. Nenhuma ação existe só numa delas.
9. **Sem dependências.** Só o que vem no Windows: Windows PowerShell 5.1, .NET Framework, WPF, WMI e as ferramentas do sistema (DISM, SFC, CHKDSK, winget quando existe).

## 3. As telas e o que cada uma faz

A janela tem o **Início** (a nota de saúde e os cartões do estado do PC) e 12 páginas: 11 na barra lateral, em quatro grupos, e o Sobre o WinForge no rodapé. São 106 itens ao todo, entre ações do WinForge e atalhos para janelas do Windows (e um para o site do WinForge).

| Grupo | Página (Id) | Itens | Atalhos do Windows | Pedem Administrador |
|---|---|---|---|---|
| Cuidar | Manutenção (`maintenance`) | 8 | 2 | 4 |
| Cuidar | Limpeza (`cleanup`) | 11 | 1 | 4 |
| Cuidar | Desempenho (`performance`) | 4 | 1 | 0 |
| Consertar | Reparo (`repair`) | 9 | 2 | 7 |
| Consertar | Diagnóstico (`diagnostics`) | 14 | 2 | 2 |
| Consertar | Rede (`network`) | 9 | 0 | 6 |
| Proteger | Segurança (`security`) | 8 | 1 | 5 |
| Proteger | Atualizações (`updates`) | 9 | 2 | 3 |
| Configurar | Programas (`software`) | 13 | 3 | 3 |
| Configurar | Ajustes do Windows (`tweaks`) | 8 | 1 | 4 |
| Configurar | Personalização (`personalize`) | 3 | 3 | 0 |
| Rodapé | Sobre o WinForge (`app`) | 9 | 2 | 0 |
| | **Total** | **105** | **20** | **38** |

Quatro itens não viram cartão (`Unlisted`): o Histórico de manutenções (aberto pela faixa "Última manutenção", no alto da página) e o Agendador de Tarefas, na Manutenção, o Reparar o Instalador de Aplicativo, em Programas (o botão da faixa "Falta o Instalador de Aplicativo" e a faixa do alto da página, quando ele falta, levam a ele), e o Idioma, no Sobre o WinForge. A busca e o menu de texto chegam neles. Onze itens são o destaque da página (`Accent`).

No alto de nove páginas, uma faixa de resumo (`New-GuiPageStatus`) mostra o estado do assunto da página, de leituras rápidas. Uma linha com destino (`Opens`) é um botão com a seta, como as linhas das listas; sem destino, ela só informa. Os rótulos de uma faixa têm a mesma largura: 160 pontos, ou, quando um deles não cabe nisso (o texto do Windows em 150% ou 225%), a dele com 16 de espaço até a frase; numa faixa estreita para o rótulo, ele vai para cima da frase (`Update-GuiPageStatusLine`).

| Página | Leitura | As linhas que levam a algum lugar |
|---|---|---|
| Manutenção | `Get-WinForgeMaintenancePageStatus` | Última manutenção: o Histórico de manutenções |
| Limpeza | `Get-WinForgeCleanupPageStatus` | O disco do sistema, só com pouco espaço: a Limpeza personalizada, o mesmo destino do "Liberar espaço" do Início, do Verificar o PC e do aviso do monitor |
| Desempenho | `Get-WinForgePerformancePageStatus` | Só quando pedem atenção: a memória a partir de 85%, Programas pesando agora (o destino do Verificar o PC); o PC ligado há 7 dias ou mais, Tempo ligado e energia (que explica por que desligar, com a Inicialização Rápida, não zera esse tempo) |
| Rede | `Get-WinForgeNetworkPageStatus` | A conexão sem internet, com o acesso limitado ou sem rede: o Testar a conexão |
| Atualizações | `Get-WinForgeUpdatesPageStatus` | Só quando pedem atenção: o suporte acabando ou acabado, Suporte do Windows; as atualizações pausadas (`Get-WinForgeWindowsUpdatePause`), o Windows Update das Configurações; atrasadas, Instalar atualizações do Windows (a mesma conta do Início) |
| Programas | `Get-WinForgeSoftwarePageStatus` | Só aparece quando falta o Instalador de Aplicativo (o winget): o reparo |
| Ajustes do Windows e Personalização | `Get-WinForgeTweaksPageStatus`, feito da lista que a página acabou de ler e refeito quando uma chave muda (`Set-GuiTweaksStatus`) | Recomendados (só em Ajustes do Windows): Aplicar ajustes recomendados, enquanto falta algum; Mudanças (os ajustes da página que o WinForge mudou e continuam como ele deixou): o Histórico de mudanças. Elevado com outra conta, só a linha Outra conta, em amarelo |
| Sobre o WinForge | `Get-WinForgeAboutPageStatus` | A versão, com uma versão nova conhecida (`Get-WinForgeKnownUpdate`): Verificar nova versão. As linhas do Administrador e do atalho só aparecem quando dizem algo que a barra lateral não diz (sem o Administrador) ou que vale para a pessoa (com outra conta, o atalho seria o dessa conta, e fica de fora) |

As duas páginas de ajustes (Ajustes do Windows e Personalização) são diferentes das outras: além dos itens, elas mostram a lista de chaves liga/desliga dos 52 ajustes ([seção 14](#14-ajustes-do-windows)).

O mapa item por item, com a frase de cada um, está em [funcionalidades.md](funcionalidades.md).

## 4. Os fluxos principais

### 4.1 Início

O Início é a primeira tela. Ele não muda nada no PC: os cartões só mostram e levam à tela do assunto. Quem muda o PC são os botões da nota (Otimizar e Verificar o PC) e os de cada ponto de atenção.

- **A tela, de cima para baixo:** a nota de saúde (a frase, os botões e a nota de 0 a 100 com dez traços); "Seu PC", com três cartões (Disco do sistema, com a barra de uso; Proteção; Sistema) e uma linha com Última manutenção, Reinício pendente e Bateria (a bateria some num PC de mesa); "Histórico neste PC"; e a faixa "Configuração inicial", enquanto faltar um dos três passos. Cada cartão e cada parte da linha leva a um item da navegação (`$script:WinForgeHomeFactTargets`, em `Home.psm1`).
- **A leitura em etapas:** são 7 etapas (sessão, disco, reinício, manutenção, manutenção agendada, bateria e proteção), lidas uma por vez num runspace à parte. Cada cartão aparece quando a etapa dele termina, e uma etapa que falha vira "Não foi possível ler" sem apagar as outras. A proteção vem por último porque é a mais demorada.
- **A nota de saúde** (`Get-WinForgeHealthScore`): 100 menos o peso de cada ponto de atenção. Os pontos vêm das leituras: espaço no disco, reinício pendente, manutenção, antivírus, firewall e ameaças, as correções de segurança do Windows e a manutenção agendada (quando ela existe e não está rodando). Um ponto grave (peso 20 ou mais: nenhum antivírus ativo, proteção em tempo real desligada, disco quase cheio, Windows sem as correções do mês) limita a nota a 74. Se uma leitura que entra na nota falha, a nota vale para o resto e a tela avisa. O rótulo, a frase grande e o resumo saem da faixa da nota (`Get-WinForgeHealthBand`: 90, 75 e 50), que não depende do idioma.

| Nota | Rótulo | Cor |
|---|---|---|
| 90 ou mais | Ótima | verde |
| 75 a 89 | Boa | verde |
| 50 a 74 | Pede atenção | amarelo |
| abaixo de 50 | Crítica | vermelho |
| verde, mas com uma leitura faltando | Incompleta | amarelo |

- **Os botões** saem de `Get-WinForgeHealthActionPlan` (`GuiDesign.psm1`): os dois da nota (Verificar o PC e Otimizar) e um por ponto de atenção, sem repetir o que um botão da nota já resolve. O destaque é um só: sem pontos de atenção, o Otimizar; com eles, o botão que resolve o mais pesado. Com a janela sem Administrador, o botão que pede Administrador traz o escudo e diz isso na dica e ao Narrador, como o destaque das páginas e a configuração inicial.
- **A última manutenção** (`Read-WinForgeHomeMaintenance`, a mesma conta do monitor, `Get-WinForgeLastCare`) é a recomendada ou a completa: a Otimização rápida vai só para o histórico e não cala o lembrete do mês. Feita depois da última manutenção, ela entra na frase inteira do cartão ("· otimização rápida há 2 horas"); sem nenhuma manutenção, o cartão diz "Só a rápida", e o ponto da nota, que o PC ainda não passou pela otimização recomendada (`Get-WinForgeHomeLastQuick` lê o histórico, que o Histórico neste PC também conta).

### 4.2 Verificar o PC

`Invoke-WinForgeCheckup` (`Checkup.psm1`). Uma passada que só lê, em 11 etapas: espaço e saúde dos discos, temporários, registro, atalhos, memória, o que abre com o Windows, programas desatualizados (winget), suporte e atualizações do Windows, proteção, reinício pendente e telas azuis.

O que abre com o Windows conta como o Gerenciador de Tarefas: as chaves Run, as pastas Inicializar e os aplicativos da Store, sem as sobras de programas desinstalados (`Get-WinForgeStartupItems`). É o mesmo número da linha "Abrem com o Windows" de Gerenciar inicialização e do "Antes e depois" do Otimizar; as tarefas agendadas que a tela também liga e desliga vêm numa linha à parte, "Tarefas agendadas".

A consulta do winget é a mais demorada (depende da rede): `Start-WinForgeWingetUpgradeRead` (Software.psm1, a mesma do Otimizar) a começa em segundo plano antes da primeira etapa (`Start-WinForgeInBackground`), e `Get-WinForgeCheckupPrograms -Read` só recebe a resposta (`Receive-WinForgeWingetRead`), com prazo de 120 segundos contados do começo (`WinForgeWingetReadTimeoutSec`). Sem resposta, a etapa fica como não lida e a verificação termina; o `finally` da varredura larga a consulta numa parada. A regra da resposta é `ConvertTo-WinForgeCheckupProgramsFinding`, a mesma da tela Atualizar programas; os que já foram tentados sem efeito ficam fora da conta. Sem o winget, o ponto leva ao reparo do Instalador de Aplicativo; com o Windows Update pausado e as atualizações atrasadas, ao Windows Update.

Depois, uma lista de marcar traz o que dá para corrigir ali mesmo, com o que é seguro já marcado: temporários e relatórios de erro (o Windows recria), atalhos quebrados (vão para a Lixeira) e as assinaturas do antivírus. O resto vira um botão para a tela certa, porque pede o olhar da pessoa. A faixa do fim (`Set-WinForgeCheckupView`) diz o que foi corrigido e leva ao ponto mais importante que sobrou.

### 4.3 Otimizar

`Invoke-WinForgeRecommendedMaintenance` (`Maintenance.psm1`). A manutenção do PC num fluxo guiado em que as perguntas vêm antes da parte demorada: a parte automática roda sem esperar pela pessoa. A primeira tela pergunta o nível (`Read-WinForgeMaintenanceLevel`), com a Recomendada em destaque e como a resposta do Enter; `-Level` escolhe sem perguntar. Os nomes são os das verificações da Segurança do Windows (Rápida, Completa), que a pessoa já conhece:

| Nível | Etapas | Para quê | Fica no histórico como |
|---|---|---|---|
| **Rápida** | 4: assinaturas do antivírus, limpeza, atalhos quebrados e a unidade do sistema | Alguns minutos, sem perguntas, quando o PC está lento ou cheio | `optimize-quick`; não conta como a manutenção do mês |
| **Recomendada** | 9: ponto de restauração, verificar vírus, Windows Update, programas (winget), navegadores, Microsoft Store, limpeza, atalhos quebrados e a unidade do sistema | A rotina do mês: proteção, atualizações e limpeza | `optimize-recommended` |
| **Completa** | as 20 abaixo | Também repara o Windows e o disco e revisa com você programas, inicialização e ajustes; pode passar de uma hora | `optimize` (o Id de antes dos níveis) |

Cada etapa diz em que níveis entra (`New-WinForgePlanItem -Levels`; sem ele, só na Completa), e `Get-WinForgeMaintenancePlanItems -Level` devolve as do nível na ordem do plano inteiro. Sem `-Level`, devolve as da Completa, que eram o Otimizar inteiro antes dos níveis. As 20 etapas da Completa, em três fases:

| Fase | Etapas |
|---|---|
| **Antes** (5) | ponto de restauração; e, com você: desinstalar programas, remover aplicativos do Windows, revisar o que abre com o Windows, organizar Downloads, Documentos e Imagens |
| **Automática** (14) | verificar vírus; limpar componentes (WinSxS); reparar o Windows (DISM e SFC); Windows Update; detectar dispositivos e drivers; programas (winget); navegadores; Microsoft Store; limpeza; atalhos quebrados; restos de programas; reparar a rede; conferir o disco (CHKDSK); otimizar a unidade |
| **Depois** (1) | revisar os ajustes do Windows (sem os de aparência), com a pessoa de volta |

**Por que essa ordem** (está nos comentários do código):
- o reparo vem antes do Windows Update: uma atualização instalada deixa o Windows esperando o reinício, e aí o DISM recusa a limpeza e o reparo (0x800F0806);
- a limpeza (que esvazia a Lixeira, quando a pessoa pede) vem antes dos atalhos quebrados e dos restos de programas, que vão para a Lixeira;
- as atualizações antecipadas não entram, porque não são manutenção ([princípio 6](#2-princípios-do-produto));
- a revisão dos ajustes deixa de fora a aparência e o agendamento da placa de vídeo (`Test-WinForgeTweakInReview`), que são gosto e hardware ([princípio 6](#2-princípios-do-produto)).

**O que a parte automática precisa saber** vem antes dela, de uma vez (`Read-WinForgeMaintenanceDetails`, com as respostas em `New-WinForgeMaintenanceDetails`):
- numa conexão limitada (`Test-WinForgeMeteredConnection`), se atualiza os programas, os navegadores e a Microsoft Store, com Deixar para depois como padrão; deixadas para depois, as três etapas ficam de fora (`Skip-WinForgeMeteredStep`), e o Windows Update segue a regra dele;
- o que atualizar no winget. A consulta começa em segundo plano logo depois de desinstalar e remover aplicativos (`Start-WinForgeWingetUpgradeRead`, a mesma do Verificar o PC) e corre enquanto a pessoa revisa a inicialização e as pastas; a pergunta recebe a resposta (`Get-WinForgeWingetUpgradePlan -Read`), com prazo de 120 segundos contados do começo, e o `finally` larga a consulta quando o Otimizar para antes;
- que restos de programas apagar e se a Lixeira é esvaziada.

Sem o winget, a etapa de desinstalar oferece repará-lo antes (`Repair-WinForgeMaintenanceWinget`, pelo mesmo registro do Reparar o Instalador de Aplicativo). Na janela, as perguntas e o fim não são etapas: `Write-WinForgePhase` ("Antes da parte automática", "Para terminar") toma o lugar da etapa em destaque, sem mudar a conta. Com a parte automática cancelada, o fim só sugere reiniciar quando algo pede (`Invoke-WinForgeMaintenanceClosing -OnlyWhenNeeded`).

**O que muda nos níveis mais leves:**
- **a Rápida** não cria ponto de restauração (não muda nada que precise de volta: temporários, atalhos para a Lixeira, o TRIM), não pergunta nada (a Lixeira fica como está) e do preparo só avisa da outra conta (`Confirm-WinForgeMaintenancePreflight -Level Quick`): programas abertos, a bateria e um reinício pendente não atrapalham o que ela faz. As assinaturas do antivírus são só a atualização (`Update-WinForgeDefenderSignatures`), sem a verificação, que leva minutos. Na unidade do sistema (`Invoke-WinForgeMaintenanceTrim`), um SSD recebe o TRIM (segundos); num HD, desfragmentar pode levar horas, e sem saber o tipo do disco o cuidado é o mesmo: a etapa fica ignorada, dizendo que isso é da Completa. Ela não sugere reiniciar e grava só no histórico (`Set-WinForgeLastMaintenance -HistoryOnly`): o Início e o monitor continuam lembrando da manutenção do mês;
- **a Recomendada** tem o preparo e as perguntas da Completa (conexão limitada, winget, Lixeira), com o aviso da bateria falando das atualizações. Sem telas com você, não há o "Começar a parte automática?": depois das perguntas, uma linha diz que dali em diante a otimização segue sozinha. No fim, só sugere reiniciar quando algo pede (`-OnlyWhenNeeded`);
- **a Completa** é o Otimizar de antes dos níveis: as mesmas 20 etapas, as perguntas e, sempre, a sugestão de reiniciar.

Nos dois níveis sem a revisão da inicialização, o "Antes e depois" do resumo só fala dela quando o número mudou (`Get-WinForgeSnapshotComparison -StartupOnlyWhenChanged`): um programa atualizado que passou a abrir com o Windows aparece; "de 12 para 12" não.

No fim, `Set-WinForgeMaintenanceView` monta a faixa ("PC otimizado", "2 etapas pedem atenção", "Nenhuma etapa funcionou") e o botão leva à tela da primeira etapa com problema (`Get-WinForgeMaintenanceStepTarget`). A Recomendada e a Completa ficam gravadas em `last-maintenance.json` (a última manutenção, que o Início e o monitor contam) e no histórico (`maintenance-history.json`, as 20 mais recentes); a Rápida, só no histórico, com o nome do nível (`Get-WinForgeMaintenanceProfileLabel`). No Histórico de manutenções, a seção "A última manutenção" é a recomendada ou a completa, a do cartão; uma rápida feita depois dela ganha uma linha logo abaixo do título ("Depois dela, uma otimização rápida (…), que não substitui a recomendada"), a mesma que o cartão leva na frase inteira (`Get-WinForgeHomeLastQuick`).

**A duração é a do trabalho.** A de cada etapa, a do histórico e a do relatório descontam o tempo em que o Otimizar esperou uma resposta (`Get-WinForgeWaitedTime`, Core.psm1): a soma das perguntas da janela (`Waited`, no host em C#) e das do menu de texto (`Read-WinForgeHostLine`). O `last-maintenance.json` guarda a espera em `WaitedSeconds`.

### 4.4 Monitor na bandeja

O `WinForge.Agent.ps1` fica perto do relógio, só lê e mostra um aviso quando algo pede atenção. Cada aviso aparece no máximo uma vez a cada tanto tempo e pode ser pausado por 24 horas no menu do ícone. As conferências e os intervalos estão na [seção 12](#12-o-monitor-na-bandeja-a-manutenção-agendada-e-rodar-sem-administrador). O menu do ícone e os avisos abrem a janela já numa ação (Acelerar agora, Limpeza rápida, Verificar o PC e outras), e só as ações da lista `Get-WinForgeAgentActionIds` podem ser pedidas assim. O ícone usa o desenho do tamanho pequeno do Windows que o `.ico` já tem (`SystemInformation.SmallIconSize`), e não o de 32 reduzido. Com algo que pede atenção (`Get-WinForgeAgentIconState`), ele ganha um ponto âmbar no canto (`Get-AgentAlertIcon`), que fica até o problema passar: o aviso do Windows some em segundos.

### 4.5 Manutenção agendada

Opcional, começa desligada. Uma vez por mês (dia 1, 15 ou 28, ao meio-dia), a tarefa do Agendador apaga os temporários do usuário com mais de 7 dias e salva um relatório. Roda sem Administrador, com o usuário logado ([seção 12](#12-o-monitor-na-bandeja-a-manutenção-agendada-e-rodar-sem-administrador)). Ela não conta como a última manutenção (só a otimização recomendada e a completa contam), e tem o mesmo nome em todo lugar: o item, a configuração inicial do Início, o instalador e a descrição da tarefa no Agendador. O nome da tarefa no Agendador continua `Manutencao-Mensal`: trocá-lo deixaria as tarefas já criadas para trás.

### 4.6 Instalar, atualizar e desinstalar

- **Instalar:** a pessoa extrai o zip e abre o `WinForge-Setup.cmd`. Uma janela diz o que vai acontecer e mostra cada passo. O WinForge vai para `Arquivos de Programas\WinForge`, com o atalho no Menu Iniciar e a entrada em Configurações > Aplicativos.
- **Atualizar com um clique:** Sobre o WinForge > Verificar nova versão baixa o `WinForge.zip` do último release do GitHub, confere o SHA-256 e oferece instalar. O WinForge fecha, o instalador da versão nova troca os arquivos (voltando ao que era se algo falhar), com uma janela pequena do andamento, e abre o WinForge de novo.
- **Desinstalar:** por Configurações > Aplicativos ou pelo `WinForge-Setup.cmd` da pasta instalada, na mesma janela. Uma caixa (desmarcada) apaga também os dados.

Os detalhes técnicos estão na [seção 13](#13-instalar-atualizar-e-desinstalar).

### 4.7 Relatório, verificação rápida e pacote de suporte

- **Relatório** (Diagnóstico > Exportar relatório, ou `-Action Report`): um HTML e uma cópia em texto com o sistema, o hardware, os discos, os eventos, a estabilidade, a bateria, a segurança e a manutenção. Ele traz o nome do PC e da conta como o Windows os conhece (`Get-WinForgeComputerName` e `Get-WinForgeUserName`), e a tela avisa para conferir antes de mandar a alguém. O HTML usa as cores e os tamanhos da janela, no claro ou no escuro, como o navegador estiver, com a bigorna no título. As seções vão do que pede atenção à lista dos ajustes, em duas colunas (`New-WinForgeReportSection -Columns`); um item com `Level` (`Ok`, `Warn` ou `Bad`) sai na cor dele.
- **Verificação rápida** (`-Action Check`): a nota de saúde e a de segurança, sem perguntas, sem log e sem Administrador. O código de saída diz o resultado ([seção 11](#11-o-menu-de-texto-e-a-linha-de-comando)).
- **Pacote de suporte** (Sobre o WinForge > Pacote de suporte): um zip na pasta Downloads com as versões, os logs mais recentes (com o da janela; os de um relógio adiantado ficam por último), a verificação rápida, o último relatório, os históricos e as preferências. Não leva backups (que podem ter senhas de Wi-Fi), cópias de ajustes nem arquivos pessoais.

---

# Desenvolvimento

## 5. Comece por aqui

Para quem vai mexer no código pela primeira vez: como rodar, o caminho de um clique até o Windows, onde fica cada coisa e o que conferir antes de mandar uma mudança.

### 5.1 Rodar a partir do código

- **Não há montagem:** os scripts rodam como estão. Num Windows 10 ou 11, abra o `WinForge.cmd` (a janela) ou o `WinForge-Console.cmd` (o menu de texto) da pasta do repositório.
- **Os dados** ficam em `%LOCALAPPDATA%\WinForge` ([seção 16.1](#161-a-pasta-de-dados)). Para ver o WinForge como na primeira vez, renomeie essa pasta antes de abrir (e volte o nome depois).
- **Outro idioma:** `WinForge-Console.cmd -Language en` (ou `es`), ou a variável `WINFORGE_LANG` antes de abrir a janela ([seção 18](#18-idiomas)).
- **Fora do Windows:** num PowerShell 7 de outro sistema, os módulos da lista `Common` (`modules/Modules.psd1`) carregam, e as funções que não tocam no Windows (a navegação, os textos, a nota, o visual) podem ser chamadas. Ajuda a conferir uma mudança, mas não substitui abrir no Windows.

### 5.2 O caminho de um clique

```mermaid
flowchart TD
    A["Clique num item da página"] --> B["Navigation.psm1: o item diz o Command"]
    B --> C["Start-GuiAction: Administrador, se o item pede"]
    C --> D["Start-WinForgeGuiCommand: a ação roda num runspace com o host do WinForge"]
    D --> E["A função do módulo de assunto: Enter-WinForgeAction, o trabalho, Exit-WinForgeAction"]
    E -- "Write-Host e as marcas [OK], [!], [X]" --> F["A fila do GuiHost"]
    E -- "Confirm-WinForgeAction e as outras perguntas" --> F
    F --> G["Read-WinForgeGuiUpdate: o resumo, a pergunta e a barra de progresso"]
    E -- "WinForge.Result" --> H["Get-WinForgeRunView: a faixa do fim e o próximo passo"]
```

No menu de texto, o caminho é o mesmo até a função do módulo: `Invoke-WinForgeNavItem` a chama, e as perguntas e as mensagens vão para o terminal ([seção 11](#11-o-menu-de-texto-e-a-linha-de-comando)).

### 5.3 Onde fica cada coisa

| Para mudar | Onde |
|---|---|
| O nome, a frase, a ordem ou o Administrador de um item | `Get-WinForgeNavigation` (`Navigation.psm1`), [seção 8](#8-a-tabela-de-navegação) |
| O que uma ação faz | A função do `Command` do item, no módulo do assunto ([seção 7.3](#73-os-módulos)) |
| Uma pergunta, uma linha de estado ou a faixa do fim | As funções do contrato de uma ação ([seção 9](#9-o-contrato-de-uma-ação)) |
| Um texto em inglês ou em espanhol | `lang/en.po` e `lang/es.po` ([seção 18](#18-idiomas)) |
| As cores, os tamanhos e os ícones | `GuiDesign.psm1` ([seção 19](#19-o-visual-da-janela)) |
| O esqueleto e os estilos da janela | `gui/MainWindow.xaml`; o que a janela monta na hora, `gui/MainWindow.<assunto>.ps1` ([seção 10](#10-a-janela)) |
| Um ajuste do Windows | `Get-WinForgeTweakCatalog` (`Tweaks.psm1`), [seção 14](#14-ajustes-do-windows) |
| A nota de saúde do Início | `Get-WinForgeHealthScore` (`Home.psm1`), [seção 4.1](#41-início) |
| Uma etapa do Otimizar | `Get-WinForgeMaintenancePlanItems` (`Maintenance.psm1`), [seção 21.4](#214-uma-etapa-no-otimizar) |
| Um aviso do monitor | `Get-WinForgeAgentChecks` (`Agent.psm1`), [seção 21.5](#215-uma-conferência-no-monitor) |
| O que vai no zip | `Get-WinForgePackageFiles` (`Install.psm1`), [seção 13.1](#131-o-que-é-do-winforge-numa-pasta) |
| A versão | `$script:WinForgeBuild` (`Core.psm1`), [seção 22](#22-montar-e-publicar-uma-versão) |
| O logo, as cores da marca e as regras de uso | `brand/` ([README](../brand/README.md)); o ícone do programa, `assets/WinForge.svg` e `assets/WinForge.ico` |
| O Brand Kit (as imagens das redes, os ícones do site, o manual da marca) | `tools/brand-kit/build.py` ([README](../tools/brand-kit/README.md)), que lê `brand/`, `assets/` e o `GuiDesign.psm1` |

### 5.4 Antes de mandar uma mudança

1. **O código abre no Windows PowerShell 5.1:** nada que só exista no PowerShell 7 ([seção 20](#20-regras-de-engenharia)). Para conferir a sintaxe de um arquivo, sem rodá-lo:

   ```powershell
   $erros = $null
   [void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path .\modules\Core.psm1), [ref]$null, [ref]$erros)
   $erros
   ```

2. **Nenhuma função com nome repetido** entre os módulos: cada um exporta todas as suas ([seção 7.3](#73-os-módulos)).
3. **Os textos:** rode `tools/Update-WinForgeTranslations.ps1` e traduza as linhas novas dos dois `.po`, até nenhuma ficar sem tradução.
4. **O formato dos arquivos:** UTF-8 com BOM e CRLF nos scripts, como o `.editorconfig` diz ([seção 20](#20-regras-de-engenharia)).
5. **A ação nas duas interfaces,** na janela e no menu de texto, e nos três idiomas: as perguntas com os verbos nos botões, e a faixa do fim dizendo o que aconteceu.
6. **As conferências do repositório** (o `ci.yml` roda as mesmas no pull request): `Invoke-Pester -Path tests` e `Invoke-ScriptAnalyzer -Path . -Recurse -Severity Error`, sem nenhum erro; e, com o WinForge fechado, o `tests/WinForge.Windows.ps1` no Windows PowerShell 5.1, sem e com `-OpenWindow` (a janela abre, passa por todas as páginas e fecha sozinha, sem mudar nada no PC).
7. **Os documentos:** a entrada no `docs/historico-de-builds.md` e, se a mudança muda algo que este documento descreve, este documento.

## 6. Requisitos e o repositório

**Para rodar:** Windows 10 ou 11 com o Windows PowerShell 5.1. A janela pede o modo STA (o `.cmd` já abre assim) e roda como Administrador; sem a permissão, ela abre assim mesmo e pede de novo quando uma ação exige. Algumas ações dependem do winget, e o WinForge avisa quando ele falta.

**Para desenvolver:** qualquer editor que siga o `.editorconfig`. O código precisa rodar no PowerShell 5.1 ([seção 20](#20-regras-de-engenharia)). Os módulos que não dependem do Windows (a navegação, os textos, o visual, os cálculos da nota) carregam também no PowerShell 7 de outro sistema, o que ajuda a conferir uma mudança fora do Windows.

**O repositório:**

| Caminho | O que é | Vai no zip |
|---|---|---|
| `WinForge.cmd`, `WinForge-Console.cmd`, `WinForge-Setup.cmd` | Abrem a janela, o menu de texto e o instalador | sim |
| `WinForge.Gui.ps1` | A janela | sim |
| `WinForge.Console.ps1` | O menu de texto e a linha de comando | sim |
| `WinForge.Agent.ps1` | O monitor na bandeja | sim |
| `WinForge.Setup.ps1` | Instalar, atualizar e desinstalar | sim |
| `WinForge.Unelevated.ps1` | Roda um comando com a conta de quem usa o PC, sem Administrador, para o WinForge elevado ([seção 12.3](#123-rodar-sem-administrador)) | sim |
| `WinForge.Resume.ps1` | Termina uma atualização que parou no meio da troca dos arquivos ([seção 13.3](#133-atualizar-com-um-clique)) | sim |
| `modules/` | Os 39 módulos e a lista deles, `Modules.psd1` | sim |
| `gui/MainWindow.xaml` | O esqueleto da janela, os estilos e os modelos dos controles | sim |
| `gui/MainWindow.*.ps1` | As funções da janela, em 11 partes por assunto ([seção 10](#as-partes-da-janela)) | sim |
| `gui/SetupWindow.xaml` | A janela do instalador, com os estilos da janela principal | sim |
| `lang/en.po`, `lang/es.po` | As traduções (gettext) | sim |
| `assets/WinForge.ico`, `assets/WinForge.svg` | O ícone | sim |
| `README*.md`, `CHANGELOG.md`, `LICENSE` | Para quem usa (o CHANGELOG do zip leva só as cinco versões mais recentes) | sim |
| `catalog/catalog.json` | A cópia online da lista de programas essenciais e das datas de suporte do Windows | não (é baixado) |
| `tools/` | Assinatura, o zip da versão, as traduções, o modelo `WinForge.pot` e a montagem do Brand Kit (`tools/brand-kit`, em Python, com o seu README) | não |
| `docs/` | Este documento, o mapa de funcionalidades, o histórico de builds, o índice deles (`docs/README.md`) e as capturas do Início que os READMEs mostram (`docs/images/`) | não |
| `brand/` | A marca: o logo em SVG (a assinatura, o símbolo e o nome), as cores da marca e as regras de uso (`brand/README.md`). O Brand Kit, com os PNG, as imagens das redes e o manual em PDF, sai destes arquivos pelo `tools/brand-kit` e é entregue à parte | não |
| `.github/` | A política de segurança (`SECURITY.md`), o guia de contribuição (`CONTRIBUTING.md`), o modelo de pull request, os formulários de issue (problema, sugestão e o link de dúvidas), as conferências automáticas (`workflows/ci.yml`) e o aviso mensal de versões novas das Actions (`dependabot.yml`) | não |
| `tests/WinForge.Tests.ps1` | O que o `ci.yml` confere com o Pester: as traduções (completas, nenhuma vazia, com os mesmos `{0}`), as listas do `Modules.psd1`, nenhuma função repetida, as funções e os elementos que a navegação e a janela procuram, o formato dos scripts, o `catalog.json` e o zip montado | não |
| `tests/WinForge.Windows.ps1` | O que só um Windows mostra: os módulos, o C# e os XAML no PowerShell 5.1 com o WPF de verdade e, com `-OpenWindow`, a janela aberta em todas as páginas | não |
| `CODE_OF_CONDUCT.md` | O código de conduta | não |
| `.editorconfig`, `.gitattributes`, `.gitignore` | As regras dos arquivos | não |

O que vai no zip é decidido num lugar só: `Get-WinForgePackageFiles` (`Install.psm1`), que o instalador e o `tools/New-WinForgePackage.ps1` usam.

## 7. Arquitetura

### 7.1 Visão geral

```mermaid
flowchart TD
    subgraph E["Pontos de entrada"]
        G1["WinForge.cmd"] --> G2["WinForge.Gui.ps1: a janela WPF, em STA e como Administrador"]
        C1["WinForge-Console.cmd"] --> C2["WinForge.Console.ps1: o menu de texto e o -Action"]
        R1["Windows: a entrada Run"] --> R2["WinForge.Agent.ps1: o monitor, sem Administrador"]
        S1["WinForge-Setup.cmd"] --> S2["WinForge.Setup.ps1: instalar, atualizar e desinstalar"]
    end
    G2 --> GH["GuiHost e GuiDesign"]
    S2 --> SW["SetupWindow e GuiDesign: a janela do instalador"]
    C2 --> MN["Menus"]
    GH --> NV["Navigation.psm1: a tabela de páginas e ações"]
    MN --> NV
    NV --> MA["Módulos de assunto: Cleanup, Repair, Security, Network, Tweaks, Maintenance, Checkup, Home..."]
    R2 --> MA
    S2 --> MA
    MA --> CO["Console.psm1: o contrato de uma ação"]
    CO --> CR["Core.psm1: idioma, estado, log, registro, programas nativos e WMI com prazo"]
```

A regra das camadas: os módulos de assunto escrevem com `Write-Host`, perguntam com as funções do `Console.psm1` e devolvem um `WinForge.Result`. Eles não sabem se estão na janela ou no menu de texto. Quem sabe são as funções do `Console.psm1` (`Test-WinForgeGuiPrompts`): no menu, elas escrevem e leem no terminal; na janela, mandam a pergunta ao host do `GuiHost.psm1`, e ela vira botões, uma lista de marcar ou uma caixa de texto.

### 7.2 Os pontos de entrada

| Arquivo | Parâmetros | O que faz |
|---|---|---|
| `WinForge.cmd` | — | Confere que os arquivos estão na pasta, escolhe o Windows PowerShell 5.1 de 64 bits pelo caminho completo (pelo `Sysnative`, quando aberto por um programa de 32 bits) e, com ele, tira a marca de "baixado da internet" e confere se uma política do Windows barra os scripts (Restricted, ou AllSigned com o script sem assinatura válida, pela Diretiva de Grupo, que vale mais que o `-ExecutionPolicy Bypass`). Abre `WinForge.Gui.ps1` escondido, em STA. Os arquivos que faltam, o PowerShell que falta, a política que barra e o Windows que não abre o PowerShell ganham um aviso nos três idiomas, em vez de nada aparecer. |
| `WinForge.Gui.ps1` | `-Page` (padrão `home`), `-Action` (um Id da navegação), `-Relaunched`, `-Handover` (internos) | A janela. Reabre-se como Administrador, em STA e no PowerShell de 64 bits quando precisa (o atalho aberto por um programa de 32 bits dá o de 32 bits, `Get-GuiNativePowerShell`). Com outra janela aberta na mesma conta, passa o pedido para ela e fecha. |
| `WinForge-Console.cmd` | os do script | O mesmo cuidado do `WinForge.cmd`, para o menu de texto. Com `-Action Check` primeiro, não pausa nem desbloqueia nada, e o que impede a verificação de rodar sai com o código 3. Devolve ao terminal a página de código de antes. |
| `WinForge.Console.ps1` | `-Action Menu\|Report\|Shortcut\|ScheduledMaintenance\|Check`, `-Json`, `-ReportDirectory`, `-Language`, `-PauseAtEnd` | O menu de texto e a linha de comando ([seção 11](#11-o-menu-de-texto-e-a-linha-de-comando)). |
| `WinForge.Agent.ps1` | — | O monitor. Uma cópia por sessão do Windows (mutex `Local\WinForge.Agent`). Com o UAC ligado, fecha na hora se foi aberto como Administrador. |
| `WinForge-Setup.cmd` | os do script | Abre o instalador, com as conferências do `WinForge.cmd`, e devolve ao terminal a página de código de antes. |
| `WinForge.Setup.ps1` | `-Uninstall`, `-Update`, `-Target`, `-WaitProcessId`, `-Reopen ""\|Gui\|Console`, `-Relaunched`, `-FromTemp`, `-StageUpdate` (com `-ZipPath`, `-Sha256`, `-PackageRoot` e `-Version`), `-NoWindow` | Instala, atualiza ou desinstala, numa janela; com `-NoWindow`, ou quando a janela não abre, no console ([seção 13](#13-instalar-atualizar-e-desinstalar)). Aberto por um programa de 32 bits (um desinstalador de outro fabricante), passa o mesmo pedido ao PowerShell de 64 bits, no mesmo console (`Get-WinForgeNativePowerShellPath`). |
| `WinForge.Unelevated.ps1` | `-Request` (o pedido em JSON e Base64: a pasta da execução, o programa e os argumentos) | Não é para abrir à mão: é o que a tarefa de uma vez só roda sem Administrador ([seção 12.3](#123-rodar-sem-administrador)). |
| `WinForge.Resume.ps1` | `-Reopen Gui\|Console`, `-Quiet` (só confere) | Não é para abrir à mão: o `WinForge.Gui.ps1` e o `WinForge.Console.ps1` o chamam, antes dos módulos, quando a pasta tem o `WinForge.troca.json` ([seção 13.3](#133-atualizar-com-um-clique)). |

### 7.3 Os módulos

`modules/Modules.psd1` é a lista de módulos, num lugar só. `Common` vale em todos os contextos, `Console` só no menu de texto, `Gui` só na janela, na thread dela, e `Setup` só no instalador (sem esses módulos, ele segue no console). `Window` não são módulos: são as [partes da janela](#as-partes-da-janela). Cada módulo exporta todas as suas funções (`Export-ModuleMember -Function *`), e por isso um nome de função não pode se repetir entre módulos.

| Módulo | O que tem |
|---|---|
| **Base** | |
| Core | Idioma e textos (com a maiúscula do começo das frases, `ConvertTo-WinForgeHeadline`), estado em arquivos, log, registro, formatação, o arquivo que um comando ou uma entrada do registro aponta, programas nativos, WMI com prazo, os dados da sessão (`Get-WinForgeSessionInfo`), histórico de mudanças e de manutenção (com a soma de "Liberado nas manutenções", `Get-WinForgeMaintenanceFreed`), a versão (`$script:WinForgeBuild`) |
| Console | Cabeçalhos, mensagens, perguntas e o resultado de uma ação ([seção 9](#9-o-contrato-de-uma-ação)) |
| Navigation | A tabela de páginas e ações e a busca |
| **O próprio WinForge** | |
| Shortcuts | Abrir janelas do Windows (Configurações, Painel de Controle, consoles MMC) e o site do WinForge; as pastas, o site e, com a conta de outro Administrador, as Configurações pelo Explorador da sessão |
| Shell | A API do shell: atalhos `.lnk`, pastas especiais, a identidade na barra de tarefas (AppUserModelID) e as chamadas do Windows que a janela faz além do WPF (`WinForge.NativeWindow`), num C# só |
| Launcher | O ícone, a identidade na barra de tarefas (uma por pasta), o PowerShell que o WinForge abre, os atalhos que abrem a janela e o resumo do Sobre o WinForge |
| AppUpdate | Verificar nova versão: consultar o GitHub, guardar a última publicada, baixar e conferir o zip; os endereços do repositório e do site |
| Install | Instalar (em passos, que a janela do instalador mostra: `Install-WinForgePackage`), trocar arquivos com volta (na atualização, numa pasta que só o Administrador altera), a entrada em Aplicativos instalados, desinstalar (e apagar a cópia que desinstalou) |
| Agent | As regras do monitor e o liga/desliga |
| Schedule | A manutenção agendada e rodar sem Administrador (`Invoke-WinForgeLimited`) |
| Catalog | Os dados online (programas essenciais e datas de suporte do Windows) |
| Journal | O desfazer de cada tipo de mudança e a tela do histórico |
| Reports | Relatório, verificação rápida e pacote de suporte |
| Home | O Início: os fatos de "Seu PC", leitura em etapas, a nota de saúde e as frases dela |
| **Cuidar** | |
| Maintenance | O Otimizar (e a escolha do reinício pendente, que as Atualizações também usam) |
| Checkup | Verificar o PC |
| Cleanup | Temporários, Lixeira, Downloads e componentes do Windows |
| CleanupTools | Atalhos quebrados, arquivos duplicados e restos de programas |
| RegistryCleaner | Limpar o registro (só referências quebradas, com backup) e o desfazer |
| Performance | O que pesa agora e Acelerar agora (os temporários e o que mais pesa) |
| Startup | O que abre com o Windows e o que sobrou de programas desinstalados |
| **Consertar** | |
| Repair | DISM, SFC, CHKDSK, otimização da unidade, busca de dispositivos e a fila de impressão |
| Diagnostics | Sistema (com a ativação do Windows), discos, dispositivos, eventos, telas azuis, memória, reinício pendente, tempo ligado e a leitura do que abre com o Windows (com o que sobrou de programas desinstalados) |
| Hardware | Memória e placa de vídeo |
| Network | A conexão segundo o Windows (a faixa da página), ping, reparo de rede, velocidade, adaptadores |
| NetworkTools | Trocar o DNS (com desfazer e o nome do provedor), relatório e senha do Wi-Fi, acertar a data e a hora |
| WindowsSupport | Até quando esta versão do Windows recebe correções |
| **Proteger** | |
| Security | Antivírus, firewall, ameaças, verificação (com os pendrives e a oferta de reiniciar), auditoria (com as exclusões do antivírus) e a chave do BitLocker |
| WindowsUpdate | Procurar, escolher, baixar e instalar atualizações do Windows (com o cancelamento no Parar); a pausa, a faixa do alto da página e o Corrigir o Windows Update |
| Drivers | Drivers pelo Windows Update e as ferramentas dos fabricantes |
| **Configurar** | |
| Software | Programas pelo winget: instalar, atualizar, desinstalar (os da conta, sem Administrador), manter na versão atual (`winget pin`), as consultas com prazo e reparar o Instalador de Aplicativo |
| PreinstalledApps | Os aplicativos que vêm com o Windows |
| WindowsFeatures | Recursos opcionais do Windows |
| Backup | Backup antes de formatar e restauração depois (que procura o backup em Documentos e na raiz dos pendrives e HDs); com a conta de outro Administrador, as pastas e os programas de quem usa o PC |
| Tweaks | Os ajustes do Windows ([seção 14](#14-ajustes-do-windows)) e o ponto de restauração |
| **Só numa interface** | |
| Menus | Os menus do console (`Console` no `Modules.psd1`) |
| GuiHost | A ponte entre as ações e a janela (`Gui`) |
| GuiDesign | Cores, ícones, tamanhos, as regras do desenho do Início e a leitura da saída para o resumo (`Gui` e `Setup`) |
| SetupWindow | A janela do instalador: as telas, como dados, o visual e a janela numa thread à parte (`Setup`, [seção 13.5](#135-a-janela-do-instalador)) |

### 7.4 As decisões de arquitetura

| Decisão | Por quê | Onde |
|---|---|---|
| Windows PowerShell 5.1, sem dependências | Vem em todo Windows 10 e 11: nada para instalar além do WinForge ([princípio 9](#2-princípios-do-produto)) | Todo o código; as regras na [seção 20](#20-regras-de-engenharia) |
| A janela em WPF, com as ações num runspace à parte | A janela responde enquanto a ação roda, e o Parar a interrompe | `GuiHost.psm1`, [seção 10.1](#101-como-uma-ação-roda) |
| Uma tabela de navegação para tudo | A janela, o menu de texto, a busca e o monitor falam igual ([princípio 8](#2-princípios-do-produto)) | `Navigation.psm1`, [seção 8](#8-a-tabela-de-navegação) |
| Módulos de assunto que não sabem onde estão | A mesma função serve à janela, ao menu de texto e ao Otimizar | `Console.psm1`, [seção 9](#9-o-contrato-de-uma-ação) |
| O texto em português como chave, como no gettext | O código fica legível, e a tradução que falta mostra o português, sem quebrar | [Seção 18](#18-idiomas) |
| O estado em arquivos JSON, gravados de uma vez e com trava | Sem banco de dados; a janela elevada e o monitor sem elevação dividem os mesmos arquivos | [Seção 16.2](#162-as-regras-do-estado) |
| Toda leitura do Windows com prazo | Um WMI ou um serviço travado não pode travar a janela | [Seção 20](#20-regras-de-engenharia) |
| O que roda sozinho nunca é elevado | Uma tarefa elevada que roda um script de uma pasta da conta seria um atalho para qualquer programa ganhar privilégios | [Seção 12](#12-o-monitor-na-bandeja-a-manutenção-agendada-e-rodar-sem-administrador) |

## 8. A tabela de navegação

`Navigation.psm1` tem a única tabela de páginas e ações (`Get-WinForgeNavigation`). A barra lateral, os cartões, o menu de texto e a busca leem dela, então os nomes nunca ficam diferentes entre as interfaces. A barra lateral e o menu principal do console mostram as páginas em grupos, por assunto (abaixo); a ordem da tabela vale nos empates da busca. As siglas das ferramentas (DISM, SFC, CHKDSK, WinSxS, winget) ficam no `Detail` e nas `Keywords`, e não no nome, nem nas perguntas, nas faixas de resultado e nas mensagens do Reparo ("rode o SFC de novo" não diria a ninguém qual ação abrir). Ao trocar um nome, o de antes entra nas `Keywords`; e, se a ação é uma etapa da manutenção, também em `$script:WinForgeOldStepNames` (Maintenance.psm1), nos três idiomas: o histórico guarda o nome como apareceu na tela, e `Get-WinForgeStepName` o lê com o nome de agora.

**Uma página** (`New-WinForgeNavPage`): `Id`, `Title`, `Summary`, `Items`, `Kind` (`List`, cartões; ou `Tweaks`, a lista de chaves dos ajustes) e `Placement` (`Main` ou `Footer`). Os grupos da barra lateral (Cuidar, Consertar, Proteger, Configurar) ficam em `Get-WinForgeNavGroups`, e `Get-WinForgeNavOrder` dá a ordem das páginas às duas interfaces.

**Um item** (`New-WinForgeNavItem`):

| Campo | Para que serve |
|---|---|
| `Id` | `página.item` (`maintenance.checkup`). É o endereço do item: a busca, os botões de próximo passo, o monitor e o `-Action` da janela usam o Id. |
| `Label` | O nome do botão. É o mesmo texto do título que a ação mostra ao abrir. |
| `Description` | Uma linha, de até 60 caracteres. |
| `Detail` | A frase inteira, quando a `Description` é a curta (dica, leitor de tela e busca). |
| `Command` | O nome da função que roda (`Invoke-WinForgeCheckup`). A janela só aceita um nome de função (`Verbo-Nome`). |
| `Shortcut` | No lugar de `Command`, o nome de uma janela do Windows ou do site (`Open-WinForgeShortcut`). O item vira um atalho. |
| `Admin` | A ação só funciona como Administrador (vira `RequiresAdmin`). |
| `Accent` e `ButtonText` | O item é o destaque da página, com o verbo do botão. |
| `Group` | A seção da página em que o item aparece. Os itens de uma seção ficam juntos na tabela. |
| `Keywords` | Palavras a mais para a busca (sinônimos, nomes de ferramentas, sintomas). Uma frase inteira daqui sobe o item, também quando a pessoa a digita com palavras de ligação na frente ("a internet não funciona"). |
| `Unlisted` | Não vira cartão; a busca, o menu de texto e os links chegam nele. |
| `ListCategory` | Numa página de ajustes, o item vira uma linha no fim do grupo dessa categoria. |

**As regras de nome** (do comentário no alto do módulo): ações com verbo no infinitivo ("Limpar a pasta Downloads"); telas de consulta com o nome do que mostram ("Sobre este PC"); atalhos para o Windows com o nome do painel e a descrição começando com "Abre". Dentro de cada página, do mais seguro (só olhar) ao que mexe mais fundo.

## 9. O contrato de uma ação

Toda ação é uma função de um módulo, chamada sem parâmetros pela navegação. Ela segue este contrato, que vale para a janela, o menu de texto e o Otimizar.

```powershell
function Invoke-WinForgeExemplo {
    $title = (Get-WinForgeText 'Fazer o exemplo')   # o mesmo texto do Label na navegação
    Enter-WinForgeAction -Title $title

    $result = $null

    try {
        if (-not (Confirm-WinForgeAction -Message (Get-WinForgeText 'Fazer o exemplo agora?') -DefaultKey S)) {
            $result = New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'nada foi feito')
        }
        else {
            # ... o trabalho, com Write-WinForgeStatus, Write-WinForgeKeyValue e Write-Progress ...
            $result = New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'exemplo feito') -Data @{ FreedBytes = 0 }
        }
    }
    catch {
        $why = Get-WinForgeErrorReason -ErrorRecord $_
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'O exemplo não foi feito: {0}.' "$why")
        $result = Set-WinForgeResultView -Result (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o exemplo não foi feito')) `
            -Headline (Get-WinForgeText 'O exemplo não foi feito') -Note (Format-WinForgeReasonNote -Text $why) `
            -Next "exemplo" -NextLabel (Get-WinForgeText 'Tentar de novo')
    }

    Exit-WinForgeAction -Result $result
}
```

Um modelo real e curto é o `Invoke-WinForgeReport` (`Reports.psm1`); a faixa de falha com o motivo e "Tentar de novo", o `Export-WinForgeTweaks` (`Tweaks.psm1`).

**As peças:**

| Função | Para que serve |
|---|---|
| `Enter-WinForgeAction -Title` | O cabeçalho. Sozinha, a ação ganha o cabeçalho; dentro de um fluxo (`-Embedded`, ou chamada pelo Otimizar), vira uma seção. |
| `Exit-WinForgeAction -Result` | O fim. Sozinha, o resultado vira o desfecho que a janela mostra; dentro de um fluxo, quem decide o desfecho é o fluxo. |
| `New-WinForgeResult -Kind -Detail -Title -Data` | O `WinForge.Result`. `Kind` é `Ok`, `Skipped`, `Warning` ou `Failed`. `Detail` é a frase curta, em minúscula, sem ponto. `Data` leva fatos para quem decide depois (`RebootRequired`, `FreedBytes`): quem decide lê `Kind` e `Data`, nunca o texto. |
| `Get-WinForgeResultData -Result -Name` | Lê um fato de `Data` sem depender de ele existir. |
| `Set-WinForgeResultView -Result` | A faixa do fim, quando a genérica não basta: `-Headline` (o título), `-Note` (a frase embaixo), `-Tone` (`Ok`, `Warn` ou `Bad`, quando não é a cor do `Kind`), `-Next` e `-NextLabel` (o botão do próximo passo, um Id da navegação ou um atalho do Windows) e `-HideSummary`. O botão aparece em todo fim normal (`Ok`, `Warning`, `Failed` e `Skipped`), com ou sem `-Headline`; esconder o resumo só vale com título. Fica em `Data`: o menu de texto e o histórico continuam com `Kind` e `Detail`. |
| `ConvertTo-WinForgeReadableError -Text` | O erro do Windows sem o embrulho do PowerShell, numa linha. `Write-WinForgeStatus` e `New-WinForgeResult` já passam o texto por ela. |
| `Get-WinForgeErrorReason -ErrorRecord $_` | O motivo de uma falha, para o `catch` que o põe numa frase própria: legível (a função acima) e sem o ponto final. |
| `Format-WinForgeReasonNote -Text` | O motivo como a frase embaixo do título da faixa (`-Note`): legível, com a primeira letra maiúscula e o ponto final. |
| `Invoke-WinForgeNestedAction -Command -Arguments` | Roda uma ação inteira, com as perguntas dela, dentro de um fluxo (as etapas com você do Otimizar). |
| `Confirm-WinForgeAction` | Sim ou não. `-DefaultKey S\|N`; `-YesLabel` e `-NoLabel` dão nomes aos botões na janela ("Reiniciar agora", "Depois"; na Limpeza, "Esvaziar" e "Cancelar"; no Desempenho, "Fechar" e "Cancelar"; no Reparo, "Reparar" e "Cancelar"; no Teste de memória, "Abrir" e "Agora não"; na Rede, "Testar" e "Cancelar"); `-Danger` quando o sim apaga sem volta. `Invoke-WinForgeTool` repassa os seus `-YesLabel` e `-NoLabel` à pergunta. |
| `Read-WinForgeChoice -Options` | Escolha única. Cada opção: `Key`, `Label` e, se quiser, `Description`, `Accent`, `Exit` e `Danger` (apaga sem volta: botão vermelho). |
| `Read-WinForgeMultiSelect -Options` | Lista de marcar. `-NoSelectAll` nas listas em que marcar tudo seria um estrago; `-AllowNone` nas revisões, em que desmarcar tudo é resposta; `-ConfirmLabel` põe o verbo no botão da janela ("Fechar", "Desativar"), que conta os marcados; sem ele, o botão diz "Continuar", porque quase toda lista leva a mais uma pergunta. Devolve `$null` quando a pessoa desiste. |
| `Read-WinForgeText -Message` | Texto livre (um nome, uma pasta). `-ConfirmLabel` é o botão ao lado da caixa ("Buscar"); sem ele, "Continuar". Devolve o texto sem espaços nas pontas; vazio é desistir. |
| `Write-WinForgeStatus -Type` | Uma linha com ícone: `Success`, `Warning`, `Error`, `Info` ou `Running`. `-Notice` é um aviso antes de uma pergunta e não conta no desfecho. |
| `Write-WinForgeKeyValue -Label -Value -Level` | Uma linha "rótulo : valor", com o valor colorido (`Ok`, `Warn`, `Bad`). |
| `Write-WinForgeSecret -Label -Value` | Como a anterior, para um segredo: aparece na tela e não vai para o log. |
| `Add-WinForgeChange -Action -Text -Undo` | Anota no histórico de mudanças o que mudou no PC ([seção 15](#15-histórico-de-mudanças-e-desfazer)). |
| `Suspend-WinForgeStop` e `Resume-WinForgeStop` | Abrem e fecham um trecho que o Parar não corta: mudar e anotar, desligar e religar ([seção 15](#15-histórico-de-mudanças-e-desfazer)). |
| `Test-WinForgeStopAsked` | Há um Parar esperando o trecho terminar: quem percorre uma lista sai do laço no item de agora. |

**As marcas da saída.** A janela não recebe objetos de uma ação: ela lê as linhas que a ação escreve e monta o resumo com elas (`Get-WinForgeActivityEntry`, `GuiDesign.psm1`). Por isso, uma ação escreve pelas funções acima, e nunca uma marca à mão.

| Na saída | Quem escreve | Vira, no resumo da janela |
|---|---|---|
| `[OK]`, `[!]`, `[X]`, `[i]`, `[..]` | `Write-WinForgeStatus` (`Success`, `Warning`, `Error`, `Info`, `Running`) | Uma linha com o ícone e a cor do tipo. Com `-Passing`, ela só fica até a ação terminar |
| `[>]` | `Write-WinForgeSubStep` | Um título de etapa; com "Etapa N de M", a frase em destaque e a barra da execução inteira |
| `[>>]` | `Write-WinForgePhase` | Uma parte de um fluxo em etapas que não é uma etapa (no Otimizar, "Antes da parte automática" e "Para terminar"): toma o lugar da etapa em destaque, sem mudar a conta |
| `[-]` | A tabela de resultados de um fluxo | Uma etapa ignorada |
| Um título com a linha de traços embaixo | `Write-WinForgeSection` | Um título de seção |
| "rótulo : valor" | `Write-WinForgeKeyValue` | Um fato, com o valor colorido. Com `-Passing`, é o estado de antes, que a ação vai mudar |
| Qualquer outra linha | Um programa nativo, uma tabela | Só nos detalhes técnicos |

**Os detalhes técnicos nunca ficam vazios.** O painel acompanha o fim da saída: uma pilha de linhas em branco o esvazia. A saída de um programa passa por `Test-WinForgeEchoLine` (Core.psm1): as porcentagens (do DISM, do SFC, do CHKDSK, do defrag e do winget) aparecem uma a cada 10 pontos, e uma linha em branco, só a primeira depois de um texto (o DISM escreve uma junto de cada porcentagem). No painel, `Complete-GuiOutputLine` não empilha duas linhas em branco, venham de onde vierem, e a porcentagem nova troca a anterior. Sem nenhuma linha com texto, aparece "Nenhuma saída até agora." (`OutputEmpty`).

**O que não leva para o resultado (`-Passing`):** uma informação que só serve até a ação terminar (quanto leva, o que ela faz, "não desligue o PC") e o "deu certo" que o título do resultado repete. O que vale também depois (confira antes de enviar, como voltar atrás) não leva o parâmetro. Num aviso, só com o `-Notice` (o que vem antes da pergunta e já passou no fim); num erro, nunca. Em `Write-WinForgeKeyValue`, marca o estado de antes ("Aberto agora: Não"): ele sai do resultado de uma ação que mudou algo ou falhou, e fica numa cancelada ou que não achou o que fazer. A janela reconhece a linha pela cor da marca (num fato, a dos dois-pontos), que no console não muda.

**O valor depois de um rótulo** (`Write-WinForgeKeyValue`) começa com maiúscula; um texto montado na hora passa por `ConvertTo-WinForgeHeadline`. O rótulo cabe na coluna (`-LabelWidth`, 24 sem ele) nos três idiomas.

**O que uma ação não faz:** abrir uma janela própria (`MessageBox`, `Out-GridView`), que a janela do WinForge não controla; perguntar com `Read-Host`, em vez das funções acima, que viram botões e listas; deixar um erro sair sem virar resultado; escrever um segredo com `Write-Host`. Nenhum módulo de assunto faz isso hoje.

## 10. A janela

### As partes da janela

O `WinForge.Gui.ps1` abre a janela, na ordem em que as coisas acontecem: o Administrador, os módulos, os elementos do XAML, o estado (`$script:`), a barra lateral, os eventos e os temporizadores. As funções ficam em `gui/MainWindow.<assunto>.ps1`:

| Parte | O que tem |
|---|---|
| Elements | As peças: textos, bordas, botões, ícones, avisos e mensagens |
| Theme | O tema, o tamanho do texto, a fonte, o idioma escolhido, a barra de título e o botão na barra de tarefas |
| Output | Os detalhes técnicos, o resumo de uma ação e o tamanho de cada um |
| Prompts | As perguntas e a conta do tamanho delas |
| Run | Começar, acompanhar e terminar uma ação |
| Pages | Abrir uma página, as linhas, a faixa de resumo e as escolhas de Aparência e Idioma |
| HomeCards | Os cartões do Início |
| Home | A página do Início e a leitura dela |
| Tweaks | As páginas de ajustes |
| Navigation | A barra lateral e a busca |
| Placement | O tamanho, a posição e o pedido de outra abertura |

A lista está em `Window`, no `Modules.psd1`, e o script carrega cada parte com o ponto (`. $partPath`). Não são módulos: usam as variáveis do script, que um módulo não enxergaria. Por isso, uma parte só define funções; o que roda ao abrir fica no `WinForge.Gui.ps1`.

### 10.1 Como uma ação roda

1. O clique num cartão chama `Start-GuiAction` (`gui/MainWindow.Run.ps1`). Se o item pede Administrador e a janela não é, `Request-GuiAdministrator` oferece reabrir elevada, na mesma página e já rodando a ação.
2. `Start-WinForgeGuiCommand` (`GuiHost.psm1`) roda o comando num runspace com um host próprio (`WinForge.GuiHost`, em C#, compilado na hora). A primeira ação carrega os módulos `Common` nesse runspace; as seguintes reaproveitam.
3. Nesse runspace, `Write-Host`, `Write-Warning` e `Clear-Host` são trocados por versões que gravam numa fila, na ordem em que as linhas saem (inclusive a saída de programas nativos). A janela lê a fila em intervalos (`Read-WinForgeGuiUpdate`) e monta a saída, o resumo e a barra de progresso.
4. Uma pergunta (`Confirm-WinForgeAction`, `Read-WinForgeChoice`, `Read-WinForgeMultiSelect`, `Read-Host`) vira um pedido na fila. `Get-WinForgePromptPlan` decide como ele aparece (botões, lista de marcar ou caixa de texto) e `Complete-WinForgeGuiPrompt` devolve a resposta. O que a ação disse logo antes fica dentro da pergunta (`Set-GuiPromptContext`) e volta ao resumo depois; os avisos de uma pergunta que apaga sem volta não voltam (`Clear-GuiAnsweredWarning`), porque depois da resposta não valem mais. A mesma pergunta outra vez, com um aviso novo (Procurar de novo), troca o aviso anterior (`Hide-GuiRepeatedNote`). Enquanto ela está na tela, o relógio da ação some, e a espera não conta na duração (`Close-GuiAnsweredPrompt`, `Get-GuiRunElapsed`). Uma lista de marcar com nomes e descrições curtos (`Test-WinForgeShortOptionList`) põe os dois na mesma linha.

   **O tamanho da pergunta** (`Update-GuiPromptFit`, com a conta de `Get-WinForgePromptLayout`): as respostas ficam sempre à vista, e a lista mostra pelo menos duas linhas. O que não couber sai nesta ordem, uma coisa de cada vez, e volta se sobrar lugar (`Resize-GuiPromptRoom`): o resumo e o cartão do andamento, os detalhes técnicos (menos os abertos à mão com a pergunta na tela), o nome da ação, em dois tamanhos menores, as linhas repetidas do resumo que não são aviso e, por fim, o tamanho da própria pergunta e metade das margens da tela. Se nem assim couber, `PromptBodyScroll` rola a pergunta inteira, com a caixa de texto e as respostas paradas; Marcar todos e Desmarcar tudo vão com a lista. A conta parte do lugar da tela na janela (`Get-GuiRunViewHeight`), e só uma mudança desse lugar a refaz (`Resize-GuiRunView`): refeita pelo tamanho da própria tela, que muda enquanto se mede, ela não terminava. Os avisos de tamanho do WPF chegam depois e sem ordem garantida; por isso, antes de medir, a largura da tela e os botões do alto vão para o lugar (`Update-GuiRunViewWidth`, `Sync-GuiRunViewLayout`), e refazer a conta não muda nada.
5. No fim, `Get-WinForgeRunView` decide a faixa: a cor (`Ok`, `Warn`, `Bad`, `Muted`), o título, o botão do próximo passo e o estado do botão na barra de tarefas enquanto a pessoa não volta à janela. Com a faixa, a linha embaixo do nome da ação some: a faixa diz o desfecho e a duração (só a partir de um segundo). O resumo fica com o que a faixa não diz (`Select-WinForgeResultLine`, com `Get-WinForgeUnsaidText`): saem as linhas de passagem, cada frase que está inteira no título ou no texto da faixa, a linha que só manda fazer o que o botão faz e o título de seção que ficou vazio; numa ação cancelada, também o que explicava a pergunta. `Get-WinForgeSummaryLayout` (GuiDesign.psm1) dá ao resumo a altura que sobra até os detalhes técnicos, que ficam inteiros; sem lugar nem para o desfecho (janela baixa, texto grande), quem rola é o cartão do resultado. Com a ação andando, a conta é refeita enquanto as primeiras linhas chegam (`Sync-GuiGrowingSummary`).
6. **A chave de um ajuste** (`Start-GuiAction -InPlace`) roda a ação do mesmo jeito, mas a janela fica na página:
   - `Set-GuiTweakRowBusy` põe "Alterando…" na linha e desliga a chave; a faixa de ação em andamento não aparece enquanto a página dela está na tela (`Test-GuiInPlaceHere`);
   - no fim, se o resultado não tem nada a ler (`Test-GuiQuietOutcome`: `Ok`, com o `Quiet` de `Set-WinForgeResultView`, sem reinício e sem próximo passo), `Update-GuiTweakRow` lê de novo só aquele ajuste, devolve o foco à chave e avisa o leitor de tela (`Send-GuiTweakRowNews`); senão, ou se a ação pergunta algo, a tela de execução abre, como nas outras ações;
   - a Aparência e o Idioma do Sobre o WinForge têm o teclado de um grupo de opções do Windows (`Set-GuiChoiceGroupKeyboard`): o Tab entra na escolha marcada e sai do grupo de uma vez, e as setas andam pelas escolhas sem dar a volta; a escolha que já está marcada não faz nada;
   - quando o tema da janela muda no fim (o Modo escuro com a aparência Automática), a página é refeita: o foco e o aviso ficam em `TweakRefocus` e vão para a linha nova quando a lista fica pronta, e a rolagem volta aonde estava (`TweaksScrollBack`), como no Atualizar estado.
7. **Parar:** `Stop-WinForgeGuiCommand` interrompe a ação, e `Stop-WinForgeChildTools` encerra os programas que ela abriu (DISM, CHKDSK, winget), conferindo a hora de início de cada processo para não encerrar outro. Um iniciador de jogos que um desinstalador abriu (`Get-WinForgeLaunchers`) fica aberto: é o programa da pessoa. No meio de um trecho de `Suspend-WinForgeStop`, o pedido fica guardado (`AskStop`, na `WinForge.GuiHostUI`), e `Read-WinForgeGuiUpdate` o manda quando o trecho fecha; fechar a janela com uma ação rodando faz o mesmo pedido e espera respondendo: ela mostra "Interrompendo..." e fecha sozinha quando a ação termina de parar (`$script:ClosingSince`, no temporizador da execução). Um trecho que não fecha em 120 segundos (`$script:WinForgeStopWaitSeconds`) deixa de segurar, e uma ação que não para nem assim não impede a janela de fechar 10 segundos depois.

### 10.2 O Início

O Início lê em etapas (`Read-WinForgeHomeStep`) num runspace à parte, para a tela responder enquanto lê. A verificação rápida e o relatório leem as mesmas etapas de uma vez (`Get-WinForgeHomeStatus`).

O arranjo segue a largura da janela e o texto, sem medidas fixas por idioma:
- **A nota:** ao lado da frase quando sobra lugar para o texto (`Test-WinForgeHeroWide`); senão, embaixo dos botões. A faixa inclinada (`Get-WinForgeHeroBand`) só aparece com a nota ao lado e fora do contraste alto, e passa no vão entre a frase e a nota (`Update-GuiHeroBand`); ela fica num `Canvas`, que não pede tamanho.
- **As fileiras** (os cartões, a linha e o histórico) são `UniformGrid` com todas as partes lado a lado ou uma embaixo da outra (`Get-WinForgeHomeColumns`). Lado a lado só quando cada parte cabe inteira: a largura mínima (200 ou 240, vezes o tamanho do texto) ou a que o texto de agora pede, medida sem limite (`Measure-GuiNaturalWidth`, `Get-GuiHomeFitWidth`). O valor grande dos cartões não entra nessa conta: ele diminui até caber (`New-GuiValueBox`, uma `Viewbox` que só diminui). Nos números do histórico, entram o nome e o número com a nota, com o recuo e o traço que eles têm lado a lado (`Frame`, que muda com as colunas). Um texto que chega depois da leitura refaz a conta.
- **A faixa inclinada com pontos de atenção** vai só até o traço acima deles (`Get-GuiHeroBandHeight`); sem pontos, ocupa o cartão inteiro.

A montagem:
- **Cada parte entra inteira:** a nota, Seu PC (o título, os cartões e a linha), o histórico (o título, o traço e os números) e a configuração inicial são uma peça cada, e `Add-GuiHomePart` põe a peça na tela. Se o WPF recusar, ela fica de fora inteira, o aviso no alto diz qual (`Show-GuiHomeProblem`) e o motivo vai para `logs\janela.log` (`Add-WinForgeWindowProblem`, no Core.psm1), que o Pacote de suporte leva. Com `$ErrorActionPreference = "Continue"`, sem isso a parte sumiria sem aviso.
- **A nota é montada uma vez por visita,** no fim, com a leitura guardada ou com "Lendo".
- **A configuração inicial** usa o agendamento que a etapa da manutenção agendada leu (`ScheduleSetup`, em `Read-WinForgeHomeSchedule`), fora da thread da janela: `Get-WinForgeSetupChecklist -ScheduleDone` não consulta o Agendador de Tarefas, e, com a faixa fechada de vez, não lê nem os atalhos nem o registro do monitor. `Update-GuiSetupCard` só refaz a faixa quando os passos ou o Administrador mudam, e "Agora não" (`Close-GuiSetupCard`) a tira no lugar, passando o foco ao elemento anterior.
- **O foco do teclado:** quando a nota é refeita, o botão que tinha o foco o recebe de volta, achado pelo que ele abre (`Get-GuiHomeHealthFocus`, `Restore-GuiHomeHealthFocus`); um botão desligado não recebe o foco, que vai ao primeiro ligado. O botão de ler de novo, desligado durante a leitura, recebe o foco de volta no fim, se a pessoa não o levou a outro lugar.
- **O Narrador** ouve a frase da nota quando uma leitura termina, e não na volta ao Início com a leitura guardada. O botão de ler de novo, só com o ícone, diz o atalho (F5) e, como ajuda, a hora da leitura, que `Set-GuiHomeStamp` atualiza.

### 10.3 Uma janela por conta

A janela segura um mutex com o SID da conta (`Local\WinForge.Window.<SID>`). Uma segunda abertura deixa o pedido em `window-request.json` (`Send-WinForgeWindowRequest`: só um Id da navegação, ou vazio para trazer a janela para a frente) e fecha. A janela aberta lê o pedido (`Receive-WinForgeWindowRequest`) e descarta pedidos com mais de um minuto. É assim que o monitor abre uma ação na janela que já está aberta.

O mutex é por conta, e não por pasta: com a janela de uma pasta aberta, abrir o WinForge de outra cai nela. Por isso o pedido leva também a pasta e a identidade de quem abriu (`Root` e `App`, de `Get-WinForgeAppId`). Quando a identidade é de outra pasta (`Test-GuiRequestFromOtherFolder`), a janela vem para a frente e diz de que pasta é cada uma (`Show-GuiOtherFolderMessage`), com Fechar esta janela e Continuar aqui, e a ação do pedido não roda. A janela nunca abre o caminho que vem no pedido, que fica numa pasta em que qualquer programa da conta grava: a pasta só é mostrada, numa linha e com limite.

### 10.4 Administrador

A janela abre sempre pedindo o Administrador. Recusado o aviso do Windows, ela abre sem ele (`-Relaunched` evita pedir de novo em laço) e pede outra vez, reabrindo na mesma página, quando a pessoa clica num item com `RequiresAdmin`. `-Handover` faz a janela nova esperar a anterior fechar, em vez de lhe passar o pedido.

### 10.5 As mensagens

As perguntas e os avisos da própria janela (fechar no meio de uma ação, o Parar, o Administrador, o idioma, os erros) passam por `Show-GuiMessage`, que devolve `OK`, `Yes` ou `No`. As perguntas das ações não: essas são a faixa de pergunta do resumo ([seção 9](#9-o-contrato-de-uma-ação)).

- **O desenho** vem de `Get-WinForgeMessagePlan` (GuiDesign.psm1): o ícone (`info`, na cor discreta, `warning` ou `error-circle`, sem o ponto de interrogação) e os botões, da esquerda para a direita em duas colunas de mesma largura, como nas caixas de diálogo do Windows 11: o que faz algo à esquerda, a resposta segura à direita, e o OK sozinho na coluna da direita. O botão da resposta padrão fica em destaque (`Primary`), menos quando o Sim interrompe algo (`-Danger`), que vem no botão de perigo.
- **A janela** (`New-GuiMessageDialog`) é uma janela do WPF com dono (a do WinForge, que volta se estiver minimizada) e os recursos dela copiados: os mesmos pincéis, tamanhos, fonte e estilos de botão, no tema, no contraste alto e no tamanho do texto de agora. O texto rola a partir da metade da tela; a largura do texto vai até 440 pontos vezes o tamanho do texto do Windows, dentro da tela. A barra de título fica na cor do tema (`Set-GuiTitleBarTheme`).
- **O teclado:** o foco começa na resposta padrão (o Enter); o Tab passa de um botão ao outro; o Esc e o X respondem a resposta segura (`No`, ou `OK` numa mensagem); o Ctrl+C copia a frase e o texto. O leitor de tela ouve a frase como nome da janela e o texto assim que ela aparece.
- **A reserva:** qualquer erro ao montar ou mostrar a mensagem faz a mesma pergunta pela caixa do Windows (`Show-GuiSystemMessage`), com a frase no alto do texto; uma resposta já dada vale. A mensagem da falha da própria janela (`Dispatcher.UnhandledException`) vai direto à caixa do Windows (`-System`): se a janela da mensagem fosse a falha, ela se chamaria de novo. O aviso de antes de a janela existir continua sendo `Show-GuiStartupMessage`.
- **Uma mensagem nova:** `-Title` com a frase em destaque (até 60 caracteres, sem ponto final), `-Text` com o resto, sem repetir a frase; numa pergunta, `-YesText` e `-NoText` com os verbos e, quando o Sim interrompe algo, `-Danger`.

### 10.6 O botão na barra de tarefas

A janela roda no PowerShell, mas, para o Windows, é o WinForge: com o nome, o ícone e o comando dele. O processo ganha a identidade antes de qualquer janela (`Initialize-WinForgeAppIdentity`), e a janela, ao ser criada (`Set-WinForgeWindowIdentity`, no `SourceInitialized`), com o comando, o nome e o ícone que valem ao fixar na barra de tarefas (`RelaunchCommand` e `RelaunchDisplayNameResource`, que só valem juntos, e `RelaunchIconResource`).

- **Uma identidade por pasta:** `Get-WinForgeAppId` dá `WinForge.App.` e 16 letras do SHA-256 do caminho da pasta, completo, sem a barra do fim, em maiúsculas e, numa unidade de rede mapeada, como `\\servidor\pasta` (a execução elevada não enxerga a unidade mapeada). O Windows junta as janelas de mesma identidade e guarda, para ela, o ícone e o comando de um atalho ou de um item fixado. Com uma identidade só para todas as cópias, a janela de uma pasta mostrava o ícone de outra, e o de uma pasta apagada, em branco. Atualizar no lugar mantém a pasta, e com ela a identidade.
- **A mesma em todo lugar:** o processo, a janela e os atalhos que o WinForge grava (`Get-WinForgeLaunchDefinition -Root`): o Criar atalho, com a pasta aberta, e o instalador, com a pasta instalada.
- **O atalho de antes:** `Get-WinForgeShortcutState -Identity` lê a identidade dos atalhos desta conta que abrem esta pasta (`Get-WinForgeShortcutAppId`). O destino e a identidade de cada atalho são lidos uma vez enquanto o arquivo não muda (`Read-WinForgeShortcutCached`): a página pergunta duas vezes a cada vez que é desenhada (o resumo e o destaque), e a troca de tema a desenha de novo. Com outra, ou sem nenhuma, a página Sobre o WinForge diz que o atalho precisa ser atualizado e põe Criar atalho do WinForge em destaque. O Início não lê a identidade, para não esperar por ela; uma que não pôde ser lida não acusa.
- **Os itens fixados na barra são do Explorador:** o WinForge não mexe neles. Um item fixado de uma pasta que não existe mais fica com o ícone em branco até a pessoa desafixá-lo, mas não leva mais a janela de outra pasta junto.

### 10.7 O tamanho e a posição

A janela guarda o tamanho e a posição ao fechar (`Save-GuiWindowBounds`, a preferência `Window`, com o tamanho "normal" também quando está maximizada). Na primeira abertura, sem nada guardado, ela cabe na área útil da tela principal, sem a barra de tarefas (`Limit-GuiWindowToWorkArea`). Da segunda em diante, `Restore-GuiWindowBounds` confere o guardado contra a área útil de cada monitor de agora (`Get-GuiMonitorWorkArea`, do Windows, em pixels, passada para pontos pela escala do monitor principal em `ConvertTo-WinForgeDipWorkArea`):
- **O monitor:** o que tem a maior parte da janela; sem nenhum (um monitor desligado, o arranjo trocado), o mais perto dela (`Resolve-WinForgeWindowBounds`).
- **Inteira na área útil:** o tamanho é cortado e a posição é puxada para dentro, e a altura e a largura mínimas do `MainWindow.xaml` (600 e 900) descem até a área útil, como na primeira abertura. Uma janela entre dois monitores volta inteira para o que tem a maior parte dela.
- **Sem a leitura dos monitores,** vale o retângulo de todas as telas, como antes.

### 10.8 A busca

A caixa do alto da barra lateral (Ctrl+K ou Ctrl+F) procura nas ações, nos atalhos e nas partes de página da tabela de navegação, nas páginas e nos ajustes do Windows que existem neste PC. A busca fica em `Navigation.psm1` (`Search-WinForgeNavigation`); a janela só desenha os resultados (`Show-GuiSearchResults`).

- **O índice:** montado uma vez, um pouco depois de a janela abrir (`Get-WinForgeSearchIndex`, `Get-WinForgeSearchVocabulary` e a grafia das palavras, `Get-WinForgeSearchDisplayWord`), com os textos sem acento e em minúsculas. A página de cada grupo de ajustes é procurada uma vez por montagem. As partes de página (`Get-WinForgeSearchSections`) são a Aparência, de Sobre o WinForge, e a Saúde do PC, do Início; a página de cada uma vem da lista de páginas da busca (`Get-WinForgeSearchPageIndex`), que tem o Início. Os ajustes entram pelo que existe no Windows aberto (`Test-WinForgeTweakAvailable`), com a versão lida do Registro ([seção 20](#20-regras-de-engenharia)).
- **A pontuação** (`Find-WinForgeSearchHits`): o começo do nome vale mais que o meio, o nome mais que as palavras-chave, e estas mais que a frase e o título da página; o nome exato ganha 20. Uma busca de uma palavra só acha também a página por qualquer palavra do título (o Início, só pelo nome), e o caminho recomendado da página achada (`Accent`) ganha 10 (`WinForgeSearchHighlightBonus`): vem logo depois dela, sem passar um nome exato. O singular simples vale como palavra inteira; no começo de outra palavra, como radical. Nos empates, as páginas, as ações, os atalhos do Windows e os ajustes, na ordem das páginas na tabela de navegação (a do menu de texto, e não a dos grupos da barra lateral) e na de cada página.
- **Quando nada tem todas as palavras:** separa as partes de uma palavra com hífen, troca uma palavra que o índice só tem no outro número quando o plural não começa pelo singular ("nível" acha "níveis", "monitores" acha "monitor"; `Get-WinForgeSearchNumberForms`, pelas terminações de cada idioma, e só por uma forma que está no índice como palavra inteira; como numa correção, a linha sob o título diz a palavra usada e o Enter não roda uma ação por ela), troca uma palavra digitada errado pela mais parecida do índice (`Get-WinForgeSearchCorrection`, com no máximo 500 respostas guardadas, `WinForgeSearchMaxCorrections`) e, por fim, mostra os que têm parte das palavras. Uma palavra que só bate pelo radical também é trocada quando lhe falta uma letra e a parecida tem outro radical e pontua mais: "reprar" tem o radical de "reprodução", e é "reparar". As partes de um hífen seguem para a correção e para a busca por parte das palavras quando a palavra colada não existe no índice ("limpesa-rápida"); existindo ("wi-fi"), segue a colada. O Enter só abre o primeiro quando ele achou o que foi digitado; senão, só o seleciona (`Test-WinForgeSearchEnterOpens`).
- **A linha sob o título** (`Get-WinForgeSearchSummary`): a busca corrigida vem de `Get-WinForgeSearchCorrectedText`, com a palavra trocada na grafia da janela e nas maiúsculas de quem digitou, e as outras como foram digitadas; o texto da busca passa por `Format-WinForgeSearchQuote`, que tira as marcas de direção e troca os caracteres de controle por um espaço. O Narrador ouve a linha quando ela muda. Sem resultado, a seta para baixo leva às buscas sugeridas (`SearchSuggestionsRow`).
- **Cada resultado** diz de onde vem (`Get-WinForgeSearchContext`): a página, "Ir para a página", ou "Página > Grupo" para um ajuste e para uma linha no grupo de uma página de ajustes. O leitor de tela ouve o caminho com vírgulas. O que a página tira neste PC (`Test-WinForgeNavItemHidden`) também sai da busca.
- **Os idiomas:** as palavras de ligação, os sinônimos, as terminações e os pares de singular e plural de cada idioma ficam em `Get-WinForgeSearchTable`. A busca compara com o texto da tela, que está no idioma da interface.

## 11. O menu de texto e a linha de comando

O menu de texto (`Show-WinForgeMainMenu`, `Menus.psm1`) monta as páginas e os itens a partir da mesma tabela, com as páginas nos grupos e na ordem da barra lateral da janela. Um item roda por `Invoke-WinForgeNavItem`: um atalho abre a janela do Windows; uma ação roda a função, e um erro inesperado vira uma mensagem sem derrubar o menu. O `WinForge.Console.ps1` reabre-se como Administrador (`Restart-WinForgeAsAdministrator`), menos em `Shortcut`, `ScheduledMaintenance` e `Check`.

**A largura:** o cabeçalho e os traços acompanham o console, de 40 a 96 colunas (`Get-WinForgeConsoleWidth`). Num console estreito, a frase de baixo do cabeçalho que não cabe na caixa fica de fora, e o nome de um item que não cabe continua na linha de baixo, com o recuo do nome (`Write-WinForgeMenuItem`), como a descrição. Com pelo menos 30 colunas para a descrição, as descrições de um menu começam todas no mesmo ponto e continuam embaixo dele; num console estreito, a coluna é a que deixa o menu com menos linhas (`Get-WinForgeMenuLabelWidth`). Um valor longo também continua embaixo do valor (`Write-WinForgeKeyValue`); um caminho ou um endereço sai inteiro. Abaixo de 40 colunas, o Windows quebra as linhas.

| Comando | O que faz |
|---|---|
| `WinForge-Console.cmd` | O menu de texto. |
| `-Action Report [-ReportDirectory <pasta>]` | Salva o relatório (HTML e texto) e termina. Padrão: `%LOCALAPPDATA%\WinForge\reports`. Uma pasta relativa vale a partir de onde o comando foi digitado. Uma aspa no fim (`"D:\Relatorios\"`: o Windows lê a barra antes da aspa como parte do texto) volta a ser a barra; com outra letra que uma pasta não tem, uma mensagem e o código 1. |
| `-Action Check [-Json]` | Verificação rápida, só de leitura: sem Administrador, sem log e sem perguntas. |
| `-Action Shortcut` | Cria o atalho do WinForge na Área de Trabalho de quem roda. |
| `-Action ScheduledMaintenance` | O que a tarefa mensal roda. |
| `-Language pt\|en\|es` | O idioma desta execução. |

**Os códigos de saída de `-Action Check`** (`Get-WinForgeCheckExitCode`):

| Código | `Status` | Quer dizer |
|---|---|---|
| 0 | `Ok` | tudo em dia |
| 1 | `Attention` | há pontos de atenção |
| 2 | `Critical` | há algo crítico |
| 3 | `Unknown` | não foi possível avaliar |

O 3 vale também quando a verificação nem chega a rodar: um parâmetro errado, um arquivo ou um módulo que falta, um erro inesperado e, pelo `WinForge-Console.cmd`, o PowerShell que falta ou uma política que barra os scripts.

**O JSON de `-Action Check -Json`** (`Get-WinForgeCheckReport`, em UTF-8, e nada mais na saída):

```json
{
  "Format": "WinForge.Check",
  "Version": 2,
  "Build": "6.0.2",
  "CheckedAt": "<data ISO 8601>",
  "Administrator": false,
  "Status": "Ok | Attention | Critical | Unknown",
  "ExitCode": 0,
  "Health": { "Score": 0, "Label": "", "Level": "", "Issues": [], "Unread": [] },
  "Security": { },
  "Stability": { "Days": 30, "BlueScreens": 0, "Latest": null },
  "Facts": [],
  "Notes": [],
  "Error": null
}
```

Quem lê o JSON deve conferir `Format` e `Version`. Uma mudança que quebre quem já lê (um campo que sai ou muda de tipo) pede `Version` nova.

## 12. O monitor na bandeja, a manutenção agendada e rodar sem Administrador

### 12.1 O monitor

- **Abre com o Windows** por uma entrada em `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, com o nome `WinForge Monitor`. Quando a pessoa a desativa no Gerenciador de Tarefas (a marca fica em `StartupApproved\Run`), o WinForge mostra o monitor como desativado.
- **Nunca roda como Administrador.** Com o UAC ligado, um monitor aberto elevado fecha na hora.
- **Fecha a pedido** pelo evento `Local\WinForge.Agent.Stop` (`Stop-WinForgeAgent`, que a atualização e a desinstalação usam). Se ele não fecha em alguns segundos, o processo é encerrado.
- **Da janela elevada, abre sem elevação:** por um atalho (`monitor.lnk`, na pasta de dados) entregue ao Explorador, que o abre na sessão da pessoa.
- **Guarda** em `agent.json` quando cada conferência rodou, quando cada aviso apareceu e o que estava aberto. Ao abrir, lê de novo o que estava aberto (`Read-WinForgeAgentState`) e, enquanto essa leitura não termina, diz "Conferindo o PC", e não "Nada pedindo atenção". Os avisos não são repetidos de memória: o motivo pode ter passado com o reinício.

As conferências (`Get-WinForgeAgentChecks`):

| Id | De quanto em quanto tempo | Aviso igual de novo depois de | Em segundo plano |
|---|---|---|---|
| `disk` | 15 min | 24 h | |
| `reboot` | 60 min | 24 h | |
| `maintenance` | 6 h | 7 dias | |
| `protection` | 60 min | 12 h | sim |
| `windows` | 24 h | 7 dias | |
| `programs` | 24 h | 72 h | sim |
| `catalog` | 24 h | — | sim |
| `diskhealth` | 6 h | 72 h | sim |
| `memtest` | 30 min | — | |
| `bluescreen` | 60 min | — | |
| `winforge` | 6 h | — | sim |

"—" é uma vez por leitura: o balão aparece quando a leitura traz o aviso e não volta a cada volta do relógio, só se uma leitura mais nova o trouxer de novo (`Select-WinForgeAgentAlerts`). O que ele mostrou só é marcado como visto quando o balão aparece (`Seen` do aviso, `Save-WinForgeAgentAlertSeen`): lido durante a pausa, o aviso espera ela terminar. A tela azul e o teste de memória contam a partir de uma marca (`Get-WinForgeAgentSeenMark`), gravada na primeira leitura mesmo sem nenhum dos dois; uma no futuro vale como a véspera. Um balão só sai com uma leitura dos últimos cinco minutos (`Test-WinForgeAgentAlertStale`): na hora de repetir, ou no fim da pausa, o aviso é lido de novo antes, porque o problema pode já ter passado. Um aviso `Quiet` fica no menu e no texto do ícone, sem balão.

A versão nova do WinForge (`winforge`) consulta o GitHub no máximo uma vez a cada 20 horas, fora da conexão limitada e da bateria (`Save-WinForgeUpdateCheck`, o mesmo que Verificar nova versão grava); o balão aparece uma vez por versão (`UpdateAnnounced`), e depois o aviso fica só no menu do ícone, até a atualização. O resumo do Sobre o WinForge lê o que foi guardado (`Get-WinForgeKnownUpdate`), sem consultar a internet.

O clique num aviso abre a ação dele na janela; o de pouco espaço (`disk`) abre a Limpeza personalizada, e o da versão nova, Verificar nova versão. As ações que a janela aceita do monitor estão em `Get-WinForgeAgentActionIds` ([seção 21.5](#215-uma-conferência-no-monitor)).

### 12.2 A manutenção agendada

- **A tarefa:** `\WinForge\Manutencao-Mensal`, no dia 1, 15 ou 28 (a pessoa escolhe), ao meio-dia.
- **Roda sem Administrador**, com o usuário logado. Uma tarefa elevada que executa um script de uma pasta que o usuário pode alterar seria um atalho para qualquer programa ganhar privilégios.
- **Faz:** `WinForge.Console.ps1 -Action ScheduledMaintenance` — apaga os temporários do usuário com mais de 7 dias e salva o relatório. Não esvazia a Lixeira, não repara, não atualiza e não muda ajustes.
- **Resultados que não são falha:** 0 e de 267008 a 267011 (pronta, em execução, desativada, ainda não executou).
- **O registro de cada execução** (`scheduled-maintenance.json`) também conta: no Windows 11, a tarefa abre o PowerShell pelo `conhost --headless`, que não devolve o código de saída dele, e o Agendador mostraria como concluída uma execução em que nada funcionou. Quando o registro da execução mais recente diz isso, `Get-WinForgeScheduleStatus` marca `RecordFailed`, e o Início mostra o ponto "A última manutenção agendada falhou".
- **Com prazo:** a leitura, a criação e a remoção da tarefa passam por `Invoke-WinForgeCimCommand` ([seção 20](#20-regras-de-engenharia)); sem resposta em 60 segundos, a tela diz que não foi possível consultar o Agendador.
- **A tela** (`Show-WinForgeScheduledMaintenance`): com a tarefa desligada no Agendador (o Início aponta isso), o dia de agora vem em destaque, e escolhê-lo cria a tarefa de novo, ligada; a próxima execução só aparece com a tarefa ligada. A tarefa é uma só por PC: com a de outra conta, a última execução vem só do Agendador (o registro do WinForge fica na pasta de quem rodou), e criar ou remover pergunta antes, com **Substituir** ou **Remover** e **Cancelar** como padrão.
- **O que não deu para ler não some:** o XML da tarefa, os detalhes da execução e a pasta do WinForge que não se leem vão para o log detalhado; o registro de uma execução que não pôde ser gravado vira um aviso no log da própria execução (a tarefa roda sem janela). O "acesso negado" do Agendador conta como não saber nos três idiomas do Windows.

### 12.3 Rodar sem Administrador

O winget recusa, de um processo elevado, desinstalar e atualizar um programa instalado só para a conta da pessoa (0x8A15007D, `APPINSTALLER_CLI_ERROR_ADMIN_CONTEXT_ACTION_PROHIBITED`). A recusa vem antes de qualquer mudança. Nesse código, `Invoke-WinForgeWingetPackages` chama `Invoke-WinForgeWingetUserScope`, que roda o mesmo comando de novo sem elevação por `Invoke-WinForgeLimited`:

- **Quando dá** (`Get-WinForgeLimitedRunState`): `Available` com a janela elevada, a conta de quem usa o PC e o UAC ligado. `OtherAccount` (a janela com a conta de outro Administrador: o programa é dessa conta) e `NoLimitedToken` (o UAC desligado ou o Administrador embutido do Windows, sem a versão da conta sem Administrador, lido por `Get-WinForgeTokenElevationType`) viram uma faixa com o motivo e o que fazer. `NotElevated` não troca nada.
- **A tarefa:** `\WinForge\SemAdministrador-<data>-<id>`, sem horário, com a conta pelo SID (`Get-WinForgeCurrentUserSid`), o token interativo (só roda com ela logada, na sessão dela) e os menores privilégios (`RunLevel LeastPrivilege`); prioridade normal (5), roda na bateria e para sozinha em 2 horas. Ela abre o PowerShell sem janela (`Get-WinForgeHiddenPowerShellCommand`, o mesmo da manutenção agendada) com o `WinForge.Unelevated.ps1`, e é apagada no fim.
- **O pedido vai na linha de comando** (`-Request`, JSON em Base64), e quem cria a pasta `%LOCALAPPDATA%\WinForge\run\<id>` e grava nela é o script, sem elevação: `pid.txt`, `output.txt` (linha a linha, mostrada na tela enquanto chega, até 4 MB) e, por último, `exitcode.txt` (o código, ou `!` e o motivo). O WinForge elevado nunca grava lá e só lê arquivos comuns, numa pasta que não é atalho, cuja dona é a conta (`Test-WinForgeLimitedRunFile`), conferida de novo no arquivo já aberto (`Open-WinForgeLimitedRunFile`); os textos curtos têm até 4 KB.
- **Nada roda elevado:** o desinstalador gravado no registro da conta (HKCU), que qualquer programa da conta altera, nunca é aberto como Administrador. É justamente o que o winget bloqueia.
- **Prazos e Parar:** sem o `pid.txt` em 60 segundos, desiste. O Parar, a janela fechada ou o prazo vencido encerram a árvore do script (`Get-WinForgeDescendantProcesses`, sem os iniciadores de jogos, ou `taskkill /T` sem essa leitura, depois de conferir que o número é de um PowerShell aberto depois da tarefa) e a tarefa (`Stop-ScheduledTask`) antes de apagá-la. A pasta sai pelo `Remove-WinForgeFolder`.
- **O limite:** um programa que já roda na conta da pessoa e troca a pasta por um atalho no meio da limpeza não é coberto por inteiro, como nas outras pastas do WinForge em `%LOCALAPPDATA%`. Os critérios de segurança da Microsoft tratam o UAC como defesa em profundidade, e não como fronteira de segurança.
- **Sobras** de um WinForge fechado à força: `Remove-WinForgeLimitedRunLeftovers` tira, a cada execução, as tarefas e pastas com mais de 3 horas (mais que o limite da tarefa) e, ao desinstalar, todas. Uma pasta `run` que é atalho sai como atalho.

### 12.4 A espera pelo winget

O winget só termina quando o instalador ou desinstalador que ele abriu fecha, e alguns não fecham: a Steam continua aberta depois de remover um jogo, um instalador abre o programa novo e espera por ele, uma janela escondida espera um clique. `Invoke-WinForgeWingetPackages` nunca depende disso:

- **O pedido direto ao iniciador:** quando o desinstalador do registro é a Steam ou o Ubisoft Connect com um endereço (`steam://uninstall/<número>`, `uplay://uninstall/<número>`; só esses formatos exatos), `Invoke-WinForgeLauncherUninstall` o entrega ao Explorador (`Start-WinForgeShellOpen`) e acompanha o registro. O iniciador abre com a conta da pessoa, sem Administrador. Se ele nem abre em 20 segundos, o winget tenta.
- **A espera vigiada:** nos outros casos, o winget roda em segundo plano, e `Get-WinForgeWingetVerdict` olha o registro a cada segundo e o movimento (processador, disco e rede do que o winget abriu, mais o Windows Installer, por `Win32_Process`) a cada 30. Quando a espera acaba, só o winget é encerrado; o que ele abriu continua.

| Situação | Limite |
|---|---|
| O programa saiu do registro, e o desinstalador continua aberto | 60 segundos; 3 se for um iniciador de jogos (`Get-WinForgeLaunchers`) |
| O iniciador espera a confirmação da pessoa | 2 minutos, e a pergunta Conferir de novo |
| O desinstalador está parado | 5 minutos, e a mesma pergunta, no fim da lista |
| A versão nova já está no registro, e o instalador continua aberto | 5 minutos |
| Nada se mexe no instalador | 10 minutos: ele é fechado, e o winget segue para o próximo |
| O winget já saiu, e o que ele abriu segura a saída dele | 1 minuto |
| Nenhuma linha do winget | 2 horas; 1 na Microsoft Store, que baixa por um serviço do Windows, sem movimento para medir |

Os limites estão em `$script:WinForgeWingetWait`. Sem a leitura do WMI, ou sem o processo do winget à vista, nada é dado como parado. O atualizador do Edge e o do Chrome têm 30 minutos (`$script:WinForgeBrowserUpdateSeconds`).

**A conferência depois de atualizar:** a versão no registro antes e depois (`Get-WinForgeArpSignature`) confirma a maioria na hora. Para os outros, o `winget upgrade` é lido de novo, com até três esperas (5, 10 e 20 segundos): o que continua com a mesma versão instalada e a mesma oferecida vira falha, com o motivo. `Save-WinForgeUpgradeOutcomes` guarda essas, as recusas que não mudam tentando de novo (`$script:WinForgeUpgradeRefusals`) e a segunda falha seguida; as de momento (`$script:WinForgeUpgradeMoments`: programa aberto, sem internet, sem espaço) não contam. `Select-WinForgeStuckUpgrades` as separa em Atualizar programas, no Otimizar, no Verificar o PC e no monitor, enquanto as duas versões forem as mesmas.

## 13. Instalar, atualizar e desinstalar

### 13.1 O que é do WinForge numa pasta

`Get-WinForgePackageFiles` (`Install.psm1`): na raiz, `WinForge*.cmd`, `WinForge.*.ps1`, `README*.md`, `CHANGELOG.md`, `LICENSE` e `SHA256SUMS.txt`; e as pastas `modules`, `gui`, `lang` e `assets`. Só esses arquivos são trocados ou apagados. O que a pessoa puser na pasta fica.

### 13.2 Instalar

`WinForge.Setup.ps1` sem parâmetros, aberto da pasta extraída:
- **o que fazer:** pela versão da pasta e a instalada (`Get-WinForgeSetupInstallMode`): instalar, atualizar, reinstalar a mesma versão ou instalar uma anterior (com o aviso e o Cancelar como padrão);
- **a pasta:** a já instalada, ou `Arquivos de Programas\WinForge` (do registro, por `Get-WinForgeProgramFilesFolders`, e não da variável `ProgramFiles`, que a conta troca);
- **a troca:** `Install-WinForgeFiles`, a mesma da atualização, dentro de `Install-WinForgePackage`, que faz o resto em quatro passos (os arquivos, Aplicativos instalados, os atalhos, o monitor e a manutenção agendada) e avisa cada um (`-OnStep`), para a janela mostrar o andamento. A cópia da versão de antes (`update\anterior`, na pasta de dados) sai quando tudo deu certo;
- **o atalho** no Menu Iniciar e, se a pessoa quiser (a caixa vem marcada; no console, a pergunta vem antes de copiar), na Área de Trabalho;
- **a entrada em Aplicativos instalados:** `HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\WinForge` (`Register-WinForgeInstall`), com três endereços (`Get-WinForgeInstallLinks`): o site em `URLInfoAbout`, as issues do GitHub em `HelpLink` e a página de versões em `URLUpdateInfo`. A atualização com um clique grava de novo a versão, os três endereços e o tamanho (`Update-WinForgeInstallVersion`).

### 13.3 Atualizar com um clique

```mermaid
sequenceDiagram
    autonumber
    participant J as Janela do WinForge
    participant G as GitHub
    participant S as WinForge.Setup.ps1 (versão nova)
    J->>G: Get-WinForgeLatestRelease: só o último release publicado, com o WinForge.zip
    G-->>J: a versão, o endereço e o SHA-256 do arquivo (o digest do GitHub)
    J->>G: Save-WinForgeRelease: baixa para Downloads e confere o tamanho e o SHA-256
    J->>J: Get-WinForgeReleasePackageInfo: é um WinForge? de que versão?
    J->>J: Invoke-WinForgeSelfUpdate: outra cópia aberta? confirma
    J->>J: Start-WinForgeUpdateInstall: confere de novo e extrai numa pasta só do Administrador (sem instalar: update\pacote)
    J->>S: abre o Setup novo com -Update (sem Administrador, na pasta instalada: pelo Setup instalado, com -StageUpdate)
    J->>J: Request-WinForgeAppExit: a janela fecha
    S->>S: mostra a janela pequena do andamento (sem perguntas; sem ela, segue igual)
    S->>S: espera o WinForge fechar (até 120 s; no menu de texto, mais 2 s para o cmd) e fecha o monitor desta pasta
    S->>S: Install-WinForgeFiles: guarda os arquivos na pasta preparada (sem instalar: update\anterior) e troca
    S->>S: põe a versão nova e os endereços em Aplicativos instalados e grava update\result.json
    S->>J: abre o WinForge de novo (-Reopen)
    J->>J: mostra o resultado, se tiver menos de 6 horas, e apaga as pastas preparadas (e, sem instalar, o pacote e a cópia de antes)
```

**As garantias:**
- **sem hash, nada é baixado:** um arquivo que não pode ser conferido não vira instalação;
- **só endereços https de um release do próprio repositório** (`Test-WinForgeReleaseDownloadUrl`), e o nome do arquivo local é o WinForge que escolhe;
- **a extração é conferida** (`Expand-WinForgeReleasePackage`): nenhum arquivo sai da pasta de destino, e a pasta de dentro do zip só pode ser um nome de pasta;
- **a versão nova só roda como Administrador de uma pasta que só o Administrador altera:** com o WinForge instalado, o zip é lido para a memória, conferido de novo pelo SHA-256 e extraído em `Arquivos de Programas\WinForge-update-<guid>`, com permissões próprias (`New-WinForgeProtectedUpdateSource`: Sistema e Administradores controlam, Usuários só leem, e o dono não muda as permissões); a cópia de segurança fica na mesma pasta (`Get-WinForgeUpdateBackupFolder`). Arquivos de Programas vem de onde o Windows a anota (`Get-WinForgeProgramFilesFolders`), e não da variável da conta. Sem Administrador, quem faz isso é o `WinForge.Setup.ps1` já instalado, com `-StageUpdate`, depois do aviso do Windows; ele só atualiza a própria pasta e confere cada argumento antes de passá-lo adiante. Com a versão instalada assinada, todos os scripts da nova precisam da assinatura do mesmo nome. As pastas saem quando o WinForge abre depois de uma atualização (menos quando alguns arquivos não voltaram: a cópia de segurança ainda serve), na preparação seguinte e na desinstalação (`Remove-WinForgeProtectedUpdateFolders`, pelo nome, e nunca por um caminho do `result.json`, que a conta grava). Sem instalar, numa pasta que a conta grava, a versão nova é extraída em `update\pacote` e nada roda como Administrador;
- **a troca é uma coisa só:** cada arquivo do WinForge é guardado antes; os novos são copiados e conferidos pelo SHA-256; os que a versão nova não tem são apagados. Se qualquer passo falha, tudo volta ao que era, também o arquivo que a cópia cortou ou deixou pela metade (o disco cheio): cada arquivo entra na lista do que volta antes de ser tocado. Cada um é gravado ao lado, vai para o disco e só então toma o lugar do outro (`Copy-WinForgeFile`): nunca fica cortado;
- **uma queda de energia no meio se termina sozinha:** antes do primeiro arquivo trocado, com a cópia de segurança e a versão nova já no disco, a troca grava o `WinForge.troca.json` na pasta do WinForge (`Write-WinForgeSwapMarker`: de onde vêm os arquivos, onde está a cópia, a versão de antes e se o monitor estava aberto) e o apaga no fim, ou depois de voltar atrás. Se ele está lá quando o WinForge abre, o `WinForge.Resume.ps1` roda de novo o Setup da pasta preparada (com o aviso do Windows, quando ela é a do Administrador), e a troca começa outra vez com a mesma cópia de segurança. Os scripts que abrem o WinForge são os primeiros a ser trocados e os últimos a voltar. O Setup segura o arquivo aberto enquanto troca: quem abre o WinForge nessa hora recebe o aviso, e não uma segunda troca. A origem só vale se for uma pasta `WinForge-update-<guid>` de Arquivos de Programas ou, para um WinForge fora dali, `update\pacote`. São até duas tentativas (uma linha a mais no arquivo por vez); depois delas, ou sem a pasta preparada, o WinForge avisa uma vez e abre como está. O monitor não abre com a pasta pela metade, e a manutenção agendada e a verificação rápida saem com o código de falha (1 e 3) e o motivo;
- **um arquivo em uso ganha tempo:** cada cópia, exclusão e conferência da troca passa por `Invoke-WinForgeFileStep`, que tenta de novo por até 10 segundos de espera na troca inteira (o disco cheio não espera). Na volta, um arquivo igual ao guardado não é regravado (`Test-WinForgeSameFile`) e conta como de volta: `RollbackFailed` é só para o que ficou diferente, e sem ele o `WinForge.troca.json` sai;
- **o WinForge abre de novo em qualquer caso:** na versão nova ou, se algo falhou, na de antes, com o motivo.

**O contrato com as versões futuras.** Uma versão instalada abre o `WinForge.Setup.ps1` da versão **nova** assim: `-Update -Target <pasta> -WaitProcessId <ids separados por vírgula> -Reopen Gui|Console`. A cópia de segurança vai para a pasta de onde o Setup novo roda, quando é uma pasta preparada pelo Administrador, e para `update\anterior` nos outros casos (o WinForge sem instalar, ou uma versão antiga que não prepara essa pasta). O `-StageUpdate` não faz parte do contrato: é a versão instalada chamando o próprio instalador. Uma versão nova precisa continuar aceitando esses parâmetros, ou a atualização com um clique das versões antigas quebra. Sem conseguir carregar os módulos, o Setup reabre a cópia de antes com o motivo (`Invoke-WinForgeSetupUpdateFallback`).

### 13.4 Desinstalar

`WinForge.Setup.ps1 -Uninstall` (é o que Configurações > Aplicativos roda). Ele se copia para uma pasta temporária que só os Administradores abrem (`New-WinForgePrivateFolder`, na Temp do Windows) e roda de lá (`-FromTemp`), para poder apagar a pasta do WinForge. `Uninstall-WinForge` fecha o monitor e tira a entrada que o abre com o Windows, apaga a manutenção agendada, devolve o limite de pontos de restauração que uma criação interrompida deixou em zero (com a chave `HKLM\SOFTWARE\WinForge`), tira os atalhos, a entrada em Aplicativos instalados e os arquivos do WinForge (o que a pessoa pôs na pasta fica). A entrada do monitor sai com a marca de desativado que o Gerenciador de Tarefas grava (`StartupApproved\Run`). Pergunta se apaga também os dados em `%LOCALAPPDATA%\WinForge`. Os ajustes do Windows aplicados continuam. No fim, a cópia sai: um PowerShell escondido espera a janela do Setup fechar e apaga a pasta (`Start-WinForgeUninstallCopyCleanup`), só se ela for uma `WinForge-uninstall-<guid>` da Temp do Windows (`Test-WinForgeUninstallCopyFolder`). A cópia leva a janela do instalador (`Get-WinForgeSetupFiles`), e a desinstalação guarda esses arquivos para o fim.

### 13.5 A janela do instalador

Instalar, atualizar e desinstalar acontecem numa janela no desenho da janela principal, e não mais em perguntas de sim ou não no console. A janela é `gui/SetupWindow.xaml`, com as cores, as fontes, os tamanhos e os estilos de `MainWindow.xaml`; o `SetupWindow.psm1` monta as telas e cuida dela.

**As telas são dados.** Cada tela (`New-WinForgeSetupScreen`) diz o tipo (o ícone do alto: verde, âmbar, vermelho ou nenhum), o título, o texto, a versão, um cartão com a pasta, uma faixa de aviso, a lista de passos, caixas de marcação, uma nota e os botões. As telas de cada momento saem de `Get-WinForgeSetup*Screen`, já traduzidas, e `ConvertTo-WinForgeSetupView` as converte no que a janela mostra (os ícones, os nomes dos pincéis, o estilo de cada botão, o foco). A janela só aplica o que recebe: tudo isso é conferido fora do Windows.

| Momento | Tela |
|---|---|
| Instalar, atualizar, reinstalar, uma versão anterior | O que vai acontecer, a pasta, a caixa do atalho na Área de Trabalho (só na primeira instalação) e o botão da ação; numa versão anterior, o aviso e o Enter no Cancelar |
| O WinForge aberto | A barra que corre e o aviso; segue sozinha quando ele fecha, sem perguntar "já fechou?" |
| O andamento | Os quatro passos, cada um com o estado (a fazer, em andamento, pronto, com aviso, com erro) e a frase do aviso; a barra anda a cada passo, e a janela não fecha no meio |
| O fim | O que foi feito, a nota da pasta extraída que já pode ser apagada e "Abrir o WinForge agora" (marcada); com um erro, o motivo e o passo que falhou |
| Desinstalar | O que sai, o aviso dos ajustes do Windows, a caixa dos dados (desmarcada, com a pasta), o botão vermelho e o Enter no Cancelar; no fim, cada coisa que saiu e o que não saiu |
| Aberto da pasta instalada | Já instalado, como atualizar, e Desinstalar |
| O aviso do Administrador recusado | O motivo e Pedir de novo |
| A atualização com um clique | Uma janela menor, sem botões, enquanto os arquivos são trocados |

**O desenho.** No alto, a bigorna, o nome e a versão; o título grande em negrito e o texto; os botões num rodapé com uma linha fina em cima, à direita, como os diálogos do Windows 11: o da ação primeiro e o de fechar por último. A ação em destaque (`PrimaryButton`) quando é o próximo passo natural; em vermelho (`DangerButton`) quando apaga algo, com o Enter e o foco no Cancelar; sem destaque (`PillButton`) numa versão anterior. O tema é o da janela principal (o escolhido em Sobre o WinForge ou o do Windows), com o contraste alto, o tamanho do texto do Windows (a janela cresce junto, até 1,6 vez, sem passar da tela), os efeitos de animação do Windows e a barra de título nas cores do tema.

**O teclado e o Narrador.** O Enter aperta o botão padrão de cada tela e o Esc é o Cancelar ou o Fechar (no fim, fecha a janela); o foco começa no botão padrão. O título e o texto avisam o Narrador quando a tela muda (`LiveSetting`); cada passo, caixa e botão tem o nome lido por ele.

**Como roda.** A janela fica numa thread STA própria (`Start-WinForgeSetupWindow`, um runspace); o instalador continua fazendo o trabalho na thread dele e só troca a tela (`Show-WinForgeSetupScreen`) e espera um botão (`Wait-WinForgeSetupAnswer`). Os dois dividem uma tabela sincronizada: a tela, o número dela e a resposta. A resposta leva o número da tela em que foi dada, e os botões desligam depois do clique: um clique duplo, que chegasse depois de a tela mudar, não vale para a tela nova. Com o trabalho no meio (`Busy`), o X e o Esc não fecham a janela.

**Sem a janela, o console de antes.** Com `-NoWindow`, sem os módulos do grupo `Setup` ou sem o WPF (a janela não abre em 20 s, ou falha ao montar), o instalador segue no console, com as perguntas de sim ou não. Para a janela, o Setup se reabre como Administrador com o console escondido (`-WindowStyle Hidden`); se a janela não abre nessa execução escondida, ele abre o mesmo pedido num console visível, com `-NoWindow`, em vez de esperar uma tecla que ninguém veria. O motivo de a janela não abrir vai sempre para o log da sessão (`Get-WinForgeSetupWindowFailure`). Sem console à vista (a execução elevada que só mostra a janela, a preparação e a troca da atualização), o log é o único registro: os motivos que os módulos dão em `Write-Verbose` vão para ele também (`Enable-WinForgeSetupDetailLog`), com uma linha do que foi pedido e do resultado (`Write-WinForgeSetupInstallLog`, o que a desinstalação fez, e na troca: a espera, os arquivos, Aplicativos instalados e o resultado). No console à vista, como no resto do WinForge, eles ficam de fora. A atualização com um clique não espera a janela: se ela não abre, a troca segue igual.

## 14. Ajustes do Windows

`Tweaks.psm1` guarda os ajustes como dados (`Get-WinForgeTweakCatalog`): 53 ajustes em 10 categorias, em duas páginas. Um deles, Desativar os Widgets, está aposentado (`Retired`): nenhuma lista o oferece, e ele só aparece num PC em que ainda está em uso.

| Página | Categorias (ajustes) |
|---|---|
| Ajustes do Windows | Explorador (7), Privacidade e sugestões (12), Windows Update (2), Notificações e teclado (3), Jogos (3), Energia e desempenho (8) |
| Personalização | Barra de tarefas e Iniciar (9), Área de trabalho (2), Cores e transparência (4), Tela de bloqueio (3) |

**Um ajuste** (`New-WinForgeTweak`) tem quatro blocos de código, e dois opcionais:

| Bloco | O que faz |
|---|---|
| `Test` | Diz se o ajuste está aplicado agora. |
| `Capture` | Lê o valor de antes, para guardar. |
| `Apply` | Aplica. |
| `Revert` | Desfaz: com o valor guardado ou, sem ele, com o padrão do Windows. |
| `Merge` (opcional) | Junta a captura de agora com o original já guardado, quando o ajuste é aplicado de novo. |
| `Restore` (opcional) | Devolve o que a captura leu, sem olhar o que está lá agora: é a volta de um ajuste que a chave retirou sem ter sido o WinForge que o aplicou. Sem ele, `Apply` já dá o mesmo estado. |

E as marcas: `Recommended` (4 ajustes), `Cosmetic` (13: só a aparência da barra de tarefas, da área de trabalho e das cores, fora da revisão do Otimizar e nunca recomendados), `Advanced` (6: energia e desempenho, escondidos em "Avançados"), `RequiresAdmin` (14), `NeedsReboot` (1), `RestartExplorer`, `UserScope`, `LaptopRisk`, `Windows11Only`, `MinBuild` e `MaxBuild` (o ajuste só aparece nas builds em que faz efeito, `Test-WinForgeTweakAvailable`; as recomendações do Iniciar e os widgets da tela de bloqueio, do Windows 11 22H2 em diante), `Windows11MinBuild` (um recurso do Windows 10 que saiu do Windows 11 e voltou numa atualização dele: os segundos no relógio, do 22H2 em diante), `Protected` (o Windows protege a configuração contra programas, e a tela diz onde mudar), `Retired` (o Windows não deixa mais nenhum programa mudar: fora de todas as listas, menos num PC em que ainda está em uso), `OnByDefault` (o padrão do Windows já é o alvo) `NeedsWddm27` (o agendamento de GPU: só com um driver de vídeo WDDM 2.7 ou mais novo, lido no registro por `Test-WinForgeGpuSchedulingDriver`; sem leitura, aparece) e `NotOnModernStandby` (o Alto desempenho: fora dos PCs com Modern Standby, que só permitem o plano Equilibrado e os derivados dele; `Test-WinForgeModernStandby`, no Core.psm1, lê o campo `AoAc` de `GetPwrCapabilities` uma vez por sessão).

**O que o Windows recusa:** depois de aplicar, o estado é lido de novo. Uma recusa do Windows, ou um valor que ele não mantém, é guardada (`Set-WinForgeTweakRefused`), e `Test-WinForgeTweakAvailable` tira o ajuste das páginas, da revisão do Otimizar, dos perfis e da importação neste PC, até a build do Windows mudar ou por 90 dias. Quando o Windows aceita, a marca sai.

**Os ajustes só de registro** usam `New-WinForgeRegistryTweak` (são 45; os outros 8 usam `New-WinForgeTweak` direto), que monta os blocos a partir de `-Changes`: uma lista de `Path`, `Name`, `Value`, `Default` (o valor do Windows ao desfazer sem backup; sem ele, o valor é removido) e `Kind = "String"` para texto. `Also`, `AbsentIsTarget`, `AbsentUnknown` e `State = $false` ajustam como a chave lê o estado. `Follows = $true` marca um valor que só acompanha o ajuste, para as Configurações do Windows mostrarem o mesmo que a chave: não decide o estado, não entra na conta do desfazer, e o ajuste segue se o Windows recusar a gravação. `MinBuild` na alteração é a build em que o valor existe. Cada valor que muda de fato (ao aplicar, desfazer ou devolver) vai para os detalhes técnicos e o log, com o de antes e o de agora (`Write-WinForgeTweakValueChange`), e o `powercfg` que muda a energia também.

**Onde os originais ficam:** `tweak-backup.json` (Id do ajuste → `AppliedAt` e `Original`; `NewKey` em cada valor é a chave de registro que faltava e o ajuste criou, que sai com ele se ficar vazia). Ele só é gravado dentro da trava de estado. Quando o arquivo existe mas não pode ser lido, nada é gravado, porque gravar por cima apagaria os originais de todos os ajustes.

**A chave que retira o que não é do WinForge:** `Invoke-WinForgeTweakRevert`, chamada pela chave ou pela revisão do Otimizar, guarda o estado de antes quando o ajuste não foi aplicado pelo WinForge e o anota no Histórico (`tweak-off`). Aplicar o ajuste de novo (pela chave, pelos recomendados, por um perfil ou por uma importação) devolve esse estado (`Restore-WinForgeTweakState`, chamada por `Invoke-WinForgeTweakApply`), e não o valor do catálogo. Isso só vale enquanto o que a chave deixou continua lá (`After`, comparado por `Test-WinForgeTweakSameState`): se outro programa mudou o valor depois, ele é o valor de antes de uma aplicação comum, e as duas mudanças ficam no Histórico. Quando o que muda é uma política que o WinForge não gravou (`Test-WinForgeTweakForeignPolicy`), a chave pergunta, com o Não como padrão, e a revisão do Otimizar deixa o ajuste de fora. Os recomendados, os perfis e a importação também: `Select-WinForgeTweaksOutOfPolicy` tira da lista os que falta aplicar e são de uma política, e a tela diz quais.

**A política que decide no lugar da chave:** dez ajustes mudam uma preferência da pessoa que o Windows ignora quando uma política está gravada (`Get-WinForgeTweakPolicyTable`: o ID de publicidade, os destaques da pesquisa, a fala online, as experiências personalizadas, os pedidos de opinião, as notificações, as da tela de bloqueio, o Sensor de Armazenamento, os aplicativos em segundo plano e o histórico da área de transferência; só as políticas que a Microsoft documenta com o caminho e o valor). `Get-WinForgeTweakPolicyState` diz como a política deixa a opção; `Get-WinForgeTweakEffectiveStatus`, como ela está no Windows de verdade. As telas, o relatório e o que falta aplicar usam o segundo; aplicar, desfazer e exportar seguem o valor da pessoa (`Get-WinForgeTweakStatus`). Com a política, a chave mostra o que ela manda, fica desligada e a linha diz por quê (`ByPolicy`); no menu de texto, a ação explica e não grava nada; e os lotes e a revisão do Otimizar deixam o ajuste de fora. O que o WinForge mudou antes da política continua no Histórico, com o desfazer.

**Perfis** (`Get-WinForgeTweakProfiles`): Essencial, Trabalho, Jogos, Privacidade e Notebook, cada um uma lista de Ids. **Exportar e importar** usa o formato `WinForge.Tweaks`. `Get-WinForgeTweakById` lê um índice por Id, montado junto com o catálogo.

**Aplicar ajustes recomendados** não pede Administrador: os quatro só mudam o perfil do usuário. `Invoke-WinForgeTweakBatch` oferece o ponto de restauração só com Administrador; sem ele, diz que o ponto fica de fora.

**Elevado com outra conta** (`UserMismatch` em `Get-WinForgeSessionInfo`), o HKCU é o dessa conta: `Get-WinForgeTweaksForSession` tira os ajustes `UserScope`, com um aviso, dos recomendados, dos perfis, da importação, da exportação e do Backup antes de formatar (`Get-WinForgeAppliedTweakIds`) e da revisão do Otimizar; `Get-WinForgeTweakOverview` marca esses com `OtherAccount`, e a janela mostra a linha com "Outra conta" e a chave desligada; o relatório (`Get-WinForgeReportTweakItems`, `Reports.psm1`) diz "Outra conta" nessas linhas, com uma linha no alto da seção que diz por quê. Os recomendados e um perfil só com ajustes do perfil do usuário (o Essencial) param antes de perguntar.

**Como a chave aparece:** `Get-WinForgeTweakSwitchLabels` dá, para alguns ajustes, o nome do recurso do Windows na chave (`Feature`), o que ele é (`About`, até 100 letras), a frase da linha (`Short`, até 60 letras nos três idiomas) e se o ajuste o desativa (`Inverted`: a chave fica ligada com o ajuste fora). Sem entrada lá, vale o `Name` do ajuste. `Get-WinForgeTweakOverview` entrega a curta em `Description` e a inteira em `Detail`, que a janela põe na dica e no leitor de tela; a busca continua achando pela inteira.

**As teclas que trocam o idioma do teclado** não são uma chave: gravam por `Write-WinForgeChoiceValues`, com os valores, os caminhos e a ordem de `Get-WinForgeChoiceSpec`, e anotam no Histórico o que havia antes (`Read-WinForgeChoiceValues`) e o que foi escolhido.

**A cor de destaque se escolhe nas Configurações do Windows:** a linha Cor de destaque, em Cores e transparência, é um atalho para as Cores (`ms-settings:colors`). O Windows não tem um jeito documentado de um programa trocar a cor: os valores do registro (`AccentColorMenu`, `AccentPalette`, os do DWM) não são documentados, a paleta de tons é o Windows que calcula, e a troca por eles nem sempre aparece na hora.

## 15. Histórico de mudanças e desfazer

**Anotar:** `Add-WinForgeChange -Action -Text -Undo` (`Core.psm1`), para qualquer módulo anotar sem depender do `Journal.psm1`. Anotar nunca interrompe a ação: uma falha (o diário em uso por outro programa ou ilegível) só deixa a mudança fora do histórico, e a própria função avisa na tela e no log (`[!]`), porque quem anota não espera a resposta. O diário fica em `changes.json` (formato `WinForge.Changes`), na ordem em que as mudanças foram anotadas, a última primeiro, até 200: sai a anotada há mais tempo. A data de cada uma vem do relógio do PC, que pode ter estado atrasado ou adiantado: ela é mostrada, mas não decide a ordem nem o que sai.

**Desfazer:** `Undo-WinForgeChange` (`Journal.psm1`), pelo `Kind` do `Undo`. O que voltou fica marcado como desfeito (`Set-WinForgeChangeUndone`) e entra no histórico como uma mudança nova ("Desfeito"); o que voltou só em parte (um item da inicialização, um adaptador) continua na lista, para tentar de novo.

| `Kind` | O que volta | Cuidado antes de desfazer |
|---|---|---|
| `registry` | Um `.reg` e os valores de uma limpeza do registro | Só backups da pasta `RegistryBackups` do WinForge, e só das chaves que a limpeza toca; como Administrador, conferidos e importados de uma cópia que só os Administradores alteram |
| `startup` | Itens do que abre com o Windows | Só o que o WinForge gerencia: as marcas `StartupApproved` do Windows e as tarefas que a tela Gerenciar inicialização mostra hoje |
| `tweak` | Um ajuste; o que só aparece com o Explorador reiniciado (`RestartExplorer`) ou só vale depois de reiniciar o PC (`RebootRequired`) diz isso, e a tela oferece o Explorador uma vez, no fim | O original do `tweak-backup.json` |
| `tweak-off` | Um ajuste que a chave retirou sem ter sido o WinForge que o aplicou: volta ao que era antes do clique (`Before`; `After` guarda o que o clique deixou) | Só os valores do ajuste no catálogo; nos protegidos, só um número ou um texto curto (`Test-WinForgeTweakOriginalUsable`) |
| `dns` | O DNS dos adaptadores | Pede Administrador; o backup vem do registro do computador (`HKLM\SOFTWARE\WinForge`, valor `DnsBackup`), que só Administrador grava, e o das versões anteriores, na pasta de dados, não é usado |
| `feature` | Um recurso opcional do Windows | Só os recursos do catálogo; pede Administrador |
| `keyboard-hotkeys` | As teclas que trocam o idioma (os três de `Keyboard Layout\Toggle`), como eram antes da escolha (`Undo-WinForgeChoiceChange`) | Os caminhos vêm de `Get-WinForgeChoiceSpec`, e não do diário; cada valor é conferido pelo formato (`ConvertFrom-WinForgeChoiceValues`), e um que não confere recusa o desfazer; se a escolha de agora não é a que o WinForge gravou, nada é gravado por cima; com o WinForge elevado com outra conta, recusa |
| `winget-pin` | Os marcadores do winget (`winget pin`) de cada programa: o que foi marcado sai, e o que foi tirado volta com o mesmo tipo (comum, `--blocking` ou `--version`) e a mesma fonte | Só IDs de pacote do winget, tipos conhecidos e faixas de versão simples (`Test-WinForgeWingetPinId`); com o WinForge elevado com outra conta, recusa, porque os marcadores ficam no perfil da conta |

**Anotado também quando para no meio.** O PowerShell termina um `finally` quando o Parar chega antes dele, mas um Parar que chega com o `finally` já rodando corta o resto. Por isso, mudar e anotar ficam num trecho que o Parar espera (`Suspend-WinForgeStop` e `Resume-WinForgeStop`, `Core.psm1`; no menu de texto, não fazem nada):
- **Uma lista de itens rápidos** (a limpeza do registro, os atalhos, os duplicados, os restos, a Downloads, a inicialização, os programas na versão atual, os desfazer): o trecho abre antes do `try`, o laço sai com `Test-WinForgeStopAsked` e o fim do `finally` fecha. O Parar vale entre um item e outro.
- **Um corpo demorado** (a conferência do DNS novo, o ponto de restauração, o winget, o cache do Windows Update, o Spooler, a instalação de atualizações): o trecho abre na última linha do `try` e fecha no fim do `finally`. O Parar corta o trabalho, nunca a anotação nem o que religa os serviços.
- **`Add-WinForgeChange`** abre um trecho só dela, para o diário não ser gravado pela metade.

Quem anota no `finally` usa o que já terminou: os programas que o winget já mudou (`Invoke-WinForgeWingetPackages -Changed`), as atualizações que o Windows já instalou (`Add-WinForgeUpdatesChange`), os aplicativos já removidos (`Add-WinForgeRemovedAppsChange`). Em Desinstalar programas, um programa só conta como desinstalado quando sai da lista do winget; parada no meio, a lista é lida mais uma vez, com 20 segundos de prazo, também para o programa em andamento, e sem resposta nada é anotado. Não abra um trecho em volta de uma pergunta nem de uma espera longa.

**Sem desfazer:** o que não está na tabela (os programas, as atualizações do Windows, os drivers, os reparos) entra no histórico só como registro. Alguns, de propósito:
- **O que vai para a Lixeira** (os atalhos quebrados, os duplicados, os restos de programas e a pasta Downloads, como "Pasta Downloads: 3 itens enviados à Lixeira (6 MB)"): a volta é a própria Lixeira. O que sai da Downloads em definitivo também fica anotado.
- **A Proteção do Sistema ligada para criar um ponto de restauração** ("Ligar e criar"; "Proteção do Sistema: ligada no disco C:"): desligá-la apaga os pontos do disco, e isso a pessoa decide nas Propriedades do Sistema.
- **O reparo do disco agendado pelo CHKDSK** (o `fsutil dirty set`), também quando quem agenda é o fim do Otimizar (`Invoke-WinForgeScheduleChkdskRepair`): a marcação do disco não se desfaz.
- **O que sobrou de um programa desinstalado, tirado da inicialização** (Gerenciar inicialização > Remover o que sobrou): o item não abria nada, e o programa, se voltar a ser instalado, põe o dele de novo. Um desfazer que gravasse de volta numa chave Run de todos os usuários o comando lido do diário seria um jeito de um programa da conta fazer algo abrir na sessão de qualquer pessoa do PC.

**Só o que esta versão sabe desfazer:** `Test-WinForgeChangeUndoable` (`Core.psm1`) oferece o desfazer só para os tipos da tabela acima (`$script:WinForgeUndoKinds`, um para cada caso do `Undo-WinForgeChange`). Uma anotação de outro tipo (gravada por uma versão de teste ou por uma versão mais nova) fica no histórico entre as mudanças sem desfazer, em vez de mostrar um desfazer que só falharia.

**Mudanças que voltam juntas:** o desfazer do DNS volta ao de antes da primeira troca e tira todas as trocas da lista. Com várias marcadas, `Show-WinForgeChangeHistory` relê o diário antes de cada uma e pula a que outra da mesma lista já cobriu: ela não é desfeita, contada nem anotada de novo.

**Por que conferir:** o diário fica em `%LOCALAPPDATA%`, onde qualquer programa da conta grava sem Administrador, e o desfazer pode rodar como Administrador. Por isso, o que vem do diário é conferido antes de virar uma mudança no Windows.

## 16. Dados, estado e integração com o Windows

### 16.1 A pasta de dados

Tudo fica em `%LOCALAPPDATA%\WinForge` (`Get-WinForgeDataPath`), por conta:

| Arquivo ou pasta | O que guarda |
|---|---|
| `settings.json` | As preferências: `Language`, `Theme`, `Window` (tamanho e posição), `AgentPausedUntil`, `AntivirusMode`, `SetupCardClosed`, `UninstalledPrograms`, `CatalogCheckedAt`, `LastCheckup`, `MemoryTestRequestedAt`, `MemoryTestSeenAt`, `BlueScreenSeenAt`, `UpdateLatest` e `UpdateCheckedAt` (a última versão publicada que uma consulta leu, e quando), `UpdateAnnounced` (a versão que o monitor já avisou), `StuckUpgrades` (as atualizações de programas que não pegaram neste PC, com as duas versões, o motivo e quantas vezes) e `RefusedTweaks` (os ajustes que o Windows não deixou mudar, com a build e a data) |
| `changes.json` | O histórico de mudanças |
| `tweak-backup.json` | Os valores originais dos ajustes |
| `last-maintenance.json`, `maintenance-history.json` | A última manutenção e as 20 mais recentes |
| `agent.json` | Quando cada conferência do monitor rodou, quando cada aviso apareceu e os que estavam abertos (`Open`) |
| `scheduled-maintenance.json` | A última execução da manutenção agendada (quando, quanto liberou, onde está o relatório) |
| `catalog.json` | A cópia baixada dos dados online |
| `dns-backup.json` | O DNS de antes da troca, das versões anteriores: não é lido (o de agora fica no registro, [seção 16.3](#163-o-winforge-no-windows)); a primeira troca de DNS o apaga |
| `window-request.json` | O pedido de uma segunda abertura para a janela aberta |
| `monitor.lnk` | O atalho que a janela elevada entrega ao Explorador para abrir o monitor sem elevação |
| `logs\` | O log de cada sessão (os 20 mais recentes; um log com data no futuro, de um relógio adiantado depois acertado, conta como o mais velho, `Get-WinForgeNewestFirst`), o tempo de abertura, com a que altura os módulos, a janela e a primeira página ficaram prontos (`abertura.log`) e as partes da janela que o WPF recusou (`janela.log`) |
| `reports\` | Os relatórios |
| `support\` | O pacote de suporte, quando a janela roda com a conta de outro Administrador (a pasta Downloads seria a dela) |
| `RegistryBackups\` | Os backups da limpeza do registro, para o desfazer |
| `update\` | A atualização: `pacote` (a versão nova extraída, quando o WinForge roda sem instalar), `anterior` (a cópia dos arquivos de antes, idem) e `result.json` |
| `run\` | Uma pasta por execução sem Administrador, gravada pelo `WinForge.Unelevated.ps1` e apagada no fim ([seção 12.3](#123-rodar-sem-administrador)) |

### 16.2 As regras do estado

- **Gravar é atômico** (`Write-WinForgeStateFile`, `Write-WinForgeStateJson`): um temporário na mesma pasta troca de lugar com o arquivo, e o anterior fica em `.bak`. Um corte de energia no meio não deixa o arquivo pela metade: fica o de antes ou o novo.
- **Ler sabe o que deu errado** (`Read-WinForgeStateFile`): `Missing`, `Ok`, `Recovered` (o arquivo estava estragado e valeu o `.bak`; o estragado fica como `.corrompido-<data>`, os três mais recentes) ou `Unreadable` (quem ia gravar desiste). Com `-Shape Object` (as preferências), um JSON válido de outro tipo (uma lista, um texto, um número) também conta como estragado, e o `.bak` só vale se for um objeto.
- **Ler, mudar e gravar fica dentro da trava** (`Invoke-WinForgeStateLock`): um mutex `Local\WinForge.State`, que a janela elevada e o monitor sem elevação conseguem abrir. A trava é reentrante e, sem consegui-la em 5 segundos, o código segue sem ela: atrasar é aceitável, travar o WinForge não.

### 16.3 O WinForge no Windows

| O quê | Onde |
|---|---|
| Entrada em Aplicativos instalados | `HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\WinForge` |
| Monitor ao entrar no Windows | `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, valor `WinForge Monitor` |
| Manutenção agendada | Tarefa `\WinForge\Manutencao-Mensal` |
| Rodar sem Administrador | Tarefa de uma vez só `\WinForge\SemAdministrador-<data>-<id>`, apagada no fim |
| Identidade na barra de tarefas | AppUserModelID `WinForge.App.<16 letras do SHA-256 da pasta>`, uma por pasta (`Get-WinForgeAppId`), gravado também nos atalhos |
| Uma janela por conta | Mutex `Local\WinForge.Window.<SID>` |
| Um monitor por sessão | Mutex `Local\WinForge.Agent`; evento `Local\WinForge.Agent.Stop` |
| Trava dos arquivos de estado | Mutex `Local\WinForge.State` |
| Programas mantidos na versão atual | Os marcadores do próprio winget (`winget pin`), no perfil da conta |
| O limite de pontos de restauração original, durante a criação de um ponto | `HKLM\SOFTWARE\WinForge`, valores `RestorePointFrequencyExisted` e `RestorePointFrequencyValue` (o que havia em `SystemRestorePointCreationFrequency`). Saem no fim; uma criação interrompida é desfeita pelo ponto seguinte ou pela desinstalação |
| O DNS de antes da troca (Rede > Trocar o servidor DNS) | `HKLM\SOFTWARE\WinForge`, valor `DnsBackup` (o JSON `WinForge.DnsBackup`). Sai depois de desfeita a troca, quando ela não vale (o DNS novo não funciona, ou nenhum adaptador o aceita) e na desinstalação que apaga os dados |

## 17. O que vai para a internet

O WinForge não envia dados do PC. Ele só consulta e baixa:

| Para quê | Endereço | Quando |
|---|---|---|
| Verificar nova versão | `api.github.com/repos/guilhermehenn/winforge/releases/latest` e o download do release em `github.com` | Quando a pessoa pede; a consulta (sem o download), também pelo monitor, no máximo uma vez a cada 20 horas, fora da conexão limitada e da bateria |
| Dados online (programas essenciais e datas de suporte do Windows) | `raw.githubusercontent.com/guilhermehenn/winforge/main/catalog/catalog.json` | Em Conferir dados online, e pelo monitor quando a última conferência tem mais de 7 dias |
| Teste de velocidade | `speed.cloudflare.com` (download e upload) | Quando a pessoa pede |
| IP público | `api.ipify.org` | Na tela Informações de rede |
| Testar a conexão | Ping em `1.1.1.1`, `8.8.8.8`, `9.9.9.9`, `www.microsoft.com` e `www.google.com`, os cinco juntos | Quando a pessoa pede |
| Saber se há internet (reparo de rede, Otimizar) | Ping em `1.1.1.1` e `8.8.8.8`, os dois juntos, e, se o ping é bloqueado, uma conexão na porta 443 | No reparo da rede |
| Páginas dos fabricantes (HP, Dell, AMD, NVIDIA) | Abertas no navegador | Quando a pessoa clica |
| Site do WinForge (Sobre o WinForge > Site do WinForge) | `usewinforge.com.br`, na página do idioma da janela (`Get-WinForgeWebsiteUrl`), aberto no navegador | Quando a pessoa clica |
| Conferir o relógio (Acertar a data e a hora) | `http://www.msftconnecttest.com/connecttest.txt`, o teste de internet do próprio Windows: só o cabeçalho `Date` da resposta | Quando a pessoa pede |

O resto passa pelos canais do próprio Windows: Windows Update, winget, Microsoft Store, as assinaturas do Defender e o Horário do Windows (a sincronização do relógio).

**As regras de rede:** TLS 1.2 ligado ao iniciar e antes das consultas (`Enable-WinForgeTls12`, porque o PowerShell 5.1 de alguns sistemas só negocia o 1.0 e o 1.1; onde quem escolhe é o Windows, `SystemDefault`, nada muda, para o 1.3 continuar valendo); prazo em cada chamada; e o catálogo baixado só vale se passar na conferência (formato, versão, Ids e datas) e for mais novo que a cópia embutida (`Get-WinForgeBuiltInCatalog`). Senão, fica a embutida.

## 18. Idiomas

O WinForge funciona como o gettext: **o texto em português é a chave**. Em português, nada é lido. Em inglês e em espanhol, a tradução vem de `lang/en.po` e `lang/es.po`; sem tradução, aparece o português.

- **No código:** todo texto da interface passa por `Get-WinForgeText 'Texto com {0}' "$valor"`. Os argumentos preenchem `{0}`, `{1}`... e já chegam como texto. Uma tradução com marcadores errados não derruba a ação: vale o modelo em português. Para o mesmo texto em português com traduções diferentes conforme o uso, `Get-WinForgeContextText -Context` (como o `msgctxt` do gettext).
- **Qual idioma** (`Resolve-WinForgeLanguage`), nesta ordem: a variável `WINFORGE_LANG` (é o que o `-Language` do menu de texto usa); a escolha em Sobre o WinForge > Idioma (`Language` em `settings.json`: `Auto`, `pt`, `en` ou `es`); e o idioma de exibição do Windows (português, inglês ou espanhol; qualquer outro, inglês).
- **Uma vez por processo** (`Get-WinForgeLanguage`): o idioma resolvido fica no processo (`AppDomain`), para a janela, o Início e as ações falarem a mesma língua mesmo que a escolha mude no meio. A escolha nova vale na próxima vez que o WinForge abrir.
- **Atualizar as traduções:** `tools/Update-WinForgeTranslations.ps1` lê os textos do código (as chamadas de `Get-WinForgeText` e `Get-WinForgeContextText` com texto fixo, os atributos visíveis do XAML e o catálogo de programas), grava `tools/WinForge.pot` e junta o modelo em cada `.po`. Os textos novos entram sem tradução, e os que saíram vão para o fim como obsoletos (`#~`). Os comentários `#.` dizem o que entra em cada `{0}`. São 5.867 textos.

**Para não quebrar a tradução:**
- o texto vai inteiro para `Get-WinForgeText`, com marcadores. Montar uma frase de pedaços traduzidos separados quebra a ordem das palavras em outra língua;
- o texto da chamada precisa ser fixo, entre aspas simples, para a ferramenta achá-lo;
- depois de mudar um texto, rode a ferramenta e traduza as linhas novas dos dois `.po`.

## 19. O visual da janela

`GuiDesign.psm1` tem só dados e lógica, sem WPF: a janela monta os controles a partir dele, e tudo nele pode ser conferido fora do Windows.

- **Temas** (`Get-WinForgePalette -Name Light|Dark`): 44 cores por tema. Cada chave vira um pincel `<Chave>Brush` nos recursos da janela, com os mesmos nomes no XAML. Os cinzas são neutros, e o destaque é o laranja da face da bigorna do ícone; `Hero` e `HeroPanel` são o cartão da nota e a faixa dele, e `Bar`, a barra de uso do disco. Com o contraste alto do Windows ligado, valem as cores do sistema (`Get-WinForgeHighContrastPalette`). O tema escolhido fica em `Theme` (`System`, `Light` ou `Dark`).

| Cor | Claro | Escuro |
|---|---|---|
| `Window` (fundo) | `#F5F6F6` | `#171A1C` |
| `Sidebar` | `#EEF0F0` | `#1C2022` |
| `Card` | `#FFFFFF` | `#202527` |
| `Hero` (o cartão da nota) | `#FFFFFF` | `#23292A` |
| `Text` | `#1B1E1F` | `#F1EEE7` |
| `Accent` (a face da bigorna do ícone) | `#B9501E` | `#F49367` |
| `Ok` | `#0F7B0F` | `#95D3AE` |
| `Warn` | `#9D5D00` | `#F2C462` |
| `Bad` | `#C42B1C` | `#FF99A4` |

- **Contraste (WCAG 2.2):** todo texto passa de 4,5:1 sobre a janela, a barra lateral, os cartões, o fundo dos cartões sob o mouse, o cartão da nota e a faixa dele. Os contornos que mostram um controle ou um estado, os traços da nota e a barra de uso do disco passam de 3:1. No tema claro, o laranja é mais escuro que o do ícone, para o texto branco no botão passar de 4,5:1.
- **Tipografia** (`Get-WinForgeTypeRamp`): Caption 12, Body 14, BodyLarge 18, Subtitle 20, Title 28, TitleLarge 40 e Display 68 (a nota do Início), no tamanho do texto do Windows (de 1 a 2,25, `Get-WinForgeTextScale`). O texto de ler cresce por inteiro e os títulos crescem menos (`Get-WinForgeTypeFactor`: 70% do aumento no Title, 45% no TitleLarge e 40% no Display), como o Windows faz: a 225%, o nome da página tem 62,5, e não 90, e quebra em linhas quando não cabe. No XAML, os tamanhos vêm desses recursos (`CaptionSize`, `BodySize`, `TitleLargeSize`...). A barra lateral vai de 248 a 340 de largura com o tamanho do texto (`Get-WinForgeSidebarWidth`), e os nomes das páginas cabem inteiros nos três idiomas; o que tem mais de uma palavra pode passar para a linha de baixo (`WrapWithOverflow`, em `Add-GuiNavButton`). Nas listas e nos cartões, o texto que não cabe numa linha também quebra, e os botões descem para baixo da frase quando ela ficaria espremida (`Update-GuiSideLayout`). Os títulos usam o recurso `DisplayFont`, em negrito: a Segoe UI Variable Display quando o Windows tem o negrito dela de verdade, e não simulado (`Get-GuiDisplayFont`); senão, a Segoe UI.
- **Ícones** (`Get-WinForgeIconData`): 58 desenhos de traço numa caixa de 24 x 24. Um nome desconhecido vira o de reticências. A janela os desenha com o traço de 1,5 px na tela em qualquer tamanho (`New-GuiIcon`); os SVG do Brand Kit fazem o mesmo nos navegadores. Com o texto do Windows grande, os ícones, as chaves, as caixas de marcar e os pontos de estado crescem 60% do aumento (o recurso `IconTransform`), e `Get-GuiIconTop` os mantém no meio da primeira linha; `-Fixed` é para o ícone dentro de algo que já cresce.
- **O ícone do programa** (`assets/WinForge.ico`): 10 tamanhos, de 16 a 256 px, todos do desenho de `assets/WinForge.svg`. Até 48 px, a face laranja, que teria menos de 1,5 px, vira uma faixa de 2 px, e a borda do quadrado fica em pixels inteiros, para o ícone ficar nítido na barra de título, na barra de tarefas e no Alt+Tab; de 64 px para cima, é o desenho do SVG. Os quadros até 48 px são BMP de 32 bits, e os maiores, PNG. O `tools/brand-kit/icon.py` refaz o arquivo a partir do SVG.
- **A faixa do resultado:** a ação diz o que mostrar com `Set-WinForgeResultView` ([seção 9](#9-o-contrato-de-uma-ação)), e a janela decide como (`Get-WinForgeRunView`). A ação escolhe no máximo o tom (`Ok`, `Warn` ou `Bad`); as cores e os tamanhos são da janela.

A marca (o logo, as cores e as fontes fora da janela) está em [brand/README.md](../brand/README.md).

## 20. Regras de engenharia

**Compatibilidade**
- **Windows PowerShell 5.1:** nada de `??`, `?.`, operador ternário, `&&` ou `||` entre comandos, nem cmdlets e parâmetros que só existem no PowerShell 7. O C# compilado na hora (`Add-Type`) fica no C# 5.
- **Programas de 32 bits:** os `.cmd` usam o PowerShell de 64 bits, para o registro e o System32 serem os de verdade; a janela e o instalador abertos num PowerShell de 32 bits se reabrem no de 64 bits (pela `Sysnative`).
- **Unidade de rede mapeada:** a execução aberta como Administrador não enxerga a letra da unidade (ela é da sessão sem elevação). O que se reabre como Administrador vai pelo caminho `\\servidor\pasta` (`ConvertTo-WinForgeUncPath`; na janela, antes dos módulos, `Get-GuiLaunchScriptPath`): a janela, o instalador e o menu de texto (com o `-ReportDirectory`).
- **Recursos da janela só por `Set-GuiResource`** (na janela do instalador, pelo `$setResource` do corpo dela): no Windows PowerShell 5.1, o indexador de um dicionário de recursos (`$window.Resources[chave] = valor`) recebe o embrulho do PowerShell (`PSObject`) de um objeto criado pelo `New-Object` ou recebido como parâmetro, e não o objeto. O WPF recusa o embrulho ao aplicar o recurso ("... is not a valid value for property"), e o controle que usa o recurso não entra na tela. `Set-GuiResource` guarda o objeto de verdade (`.psobject.BaseObject`), e os objetos que vão para os recursos são feitos pelo construtor (`[System.Windows.Media.FontFamily]::new(...)`). A fonte dos títulos vai direto na propriedade de cada texto (`Set-GuiDisplayFont`), sem referência ao recurso: o valor é conferido quando o texto é montado, e não quando ele entra na tela.

- **A região do Windows não muda o resultado:** o começo e o fim de um texto se comparam com `[StringComparison]::Ordinal` (ou `OrdinalIgnoreCase`), e o `IndexOf` recebe um `[char]`. Sem isso, o .NET usa as regras da região: em húngaro, "security" não começa por "securit" (o "ty" é uma letra só), e, em tcheco, "check" não começa por "c". A data de um nome de arquivo e a maiúscula de uma frase usam a cultura invariante. O `-match` e o `-like` não têm essa opção, e em turco e em azerbaijano "WINDOWS" não é "windows": nessas duas regiões, os quatro scripts de entrada passam o processo inteiro para as regras neutras, antes de qualquer comparação.

**Formato dos arquivos** (`.editorconfig`, `.gitattributes`)
- `.ps1`, `.psm1` e `.psd1`: UTF-8 **com BOM** (o PowerShell 5.1 só lê acentos assim) e CRLF.
- `.cmd`: só ASCII, sem BOM.
- `.md`, `.xaml`, `.po`, `.pot`, `.json`, `.yml`, `.svg`, `.css`, `.py` e `.txt`: UTF-8 sem BOM e CRLF.
- `.gitattributes`, `.gitignore`, `.editorconfig` e `LICENSE`: LF.
- Recuo de 4 espaços (2 em XAML, JSON, SVG, CSS e YAML), nova linha no fim, sem espaço sobrando no fim da linha.

**Robustez**
- **A versão do Windows pelo Registro:** `Get-WinForgeWindowsBuild` (Core.psm1) lê o `CurrentBuildNumber` primeiro e só consulta o WMI sem ele: a janela monta o índice da busca e a lista de ajustes na thread dela, e o WMI parado ou com defeito a deixaria parada pelo prazo inteiro.
- **WMI com prazo:** toda consulta direta leva `-OperationTimeoutSec` e fica num `try`. Os comandos que rodam sobre o WMI sem esse parâmetro (`Get-MpComputerStatus`, `Get-NetFirewallProfile`, `Get-Partition`, `Get-PnpDevice`, `Get-ScheduledTask`...) passam por `Invoke-WinForgeCimCommand`, com 60 segundos (`$script:WinForgeCimTimeoutSec`). Os pontos de restauração vêm da classe `SystemRestore` por `Get-CimInstance` (`Get-WinForgeRestorePoints`), e não pelo `Get-ComputerRestorePoint`, que não tem prazo. Um WMI com defeito não pode travar a janela.
- **Logs do Windows com prazo:** só por `Read-WinForgeEventRecords` (Diagnostics.psm1), com 30 segundos para a leitura inteira (`$script:WinForgeEventLogTimeoutSec`) e cada registro pedido com o tempo que sobra. O `ReadEvent()` sem argumento espera o serviço de log sem fim. No prazo, `TimeoutException`, com a frase do WinForge; os registros e o leitor são liberados também na falha.
- **Comandos do Windows sem prazo próprio** (`Get-BitLockerVolume`, `Get-AppxPackage`, `Update-MpSignature`, `Delete-DeliveryOptimizationCache`, `Checkpoint-Computer` e a verificação rápida do `Start-MpScan`) só por `Invoke-WinForgeCommandWithDeadline` (Core.psm1): um runspace à parte, os mesmos objetos e avisos de volta, o mesmo registro de erro e, no prazo, `TimeoutException`. O comum são 60 segundos; as assinaturas do antivírus e o ponto de restauração, 15 minutos; a verificação rápida, 2 horas, e aí ela é cancelada no Defender. A verificação completa e a de uma pasta não têm prazo: levam o que os arquivos pedem, e o Parar as interrompe. Os aplicativos da Store só por `Get-WinForgeAppxPackage`.
- **A janela não lê o WMI na thread dela:** a faixa da página Desempenho (`Get-WinForgeSystemReading`) e a árvore de processos do Parar (`Get-WinForgeProcessRow`) vêm direto do Windows (`WinForge.WindowsReading`, no C# de GuiHost.psm1: `GlobalMemoryStatusEx`, `GetTickCount64` e `CreateToolhelp32Snapshot`); o WMI fica de reserva.
- **Um prazo só por tela:** quando uma leitura pelo `Invoke-WinForgeCimCommand` esgota o prazo (o erro é `TimeoutException`), as leituras seguintes do mesmo serviço na mesma tela não são feitas: travariam igual, cada uma pelo prazo inteiro. A Saúde dos discos faz assim com as partições e os contadores, e Sobre este PC para as leituras do WMI quando o Windows e o processador não respondem.
- **Um prazo para a leitura do PC inteiro:** a verificação rápida, o relatório, as etapas do Início, o Verificar o PC e a Auditoria de segurança leem entre `Enter-WinForgeReadRun` e `Exit-WinForgeReadRun`. Cada consulta que passa do prazo sem resposta entra na conta (`Add-WinForgeSilentRead`); depois de duas, somando 60 segundos, `Get-WinForgeReadTimeout` devolve 5 segundos para as que faltam. Quem consulta com prazo pergunta a ele: `Invoke-WinForgeCimCommand`, `Receive-WinForgeInBackground`, `Read-WinForgeEventRecords` e `Read-WinForgeCim`, a consulta direta (`Get-CimInstance`) dessas leituras. Uma consulta lenta que responde não conta, e fora dessas leituras nada muda.
- **Um número do registro** é lido por `Get-WinForgeRegistryNumber`: um texto ou um valor binário no lugar dele, deixado por outro programa, vale como sem valor.
- **Uma pasta que vem do registro** (a Downloads, por exemplo) só vale com `Test-WinForgeFullPath`: um nome solto cairia na pasta atual. Sem um caminho completo, vale a pasta padrão do perfil.
- **Um caminho digitado** é conferido por `Test-WinForgeTypedPath`: com uma letra que o Windows não aceita (`"`, `<`, `>` ou `|`), o `Test-Path` do Windows PowerShell 5.1 escreve um erro em inglês.
- **O reinício pendente é um só:** `Get-WinForgePendingReboot` (o que o Início, o Diagnóstico, a Verificação do PC, o monitor e o Otimizar mostram) parte de `Test-WinForgeServicingRebootPending` (as chaves da manutenção dos componentes e o pending.xml, o que segura o DISM e o SFC) e soma os outros motivos. Uma tela não pode dizer "nenhum reinício pendente" enquanto outra pede para reiniciar.
- **O ping é um só:** `Get-WinForgePingReplies` manda os pacotes a todos os endereços juntos, uma rodada por segundo, pela classe Ping do .NET (um `Ping` por pedido: a mesma instância não aceita dois envios ao mesmo tempo), com 2 segundos por resposta, um prazo só por rodada e a espera em fatias (`Wait-WinForgeTask`), para o Parar funcionar. Nada na Rede usa o `Test-Connection`, que responde de um jeito em cada PowerShell. Um site se pinga pelo endereço: o nome vira endereço antes (`Test-WinForgePing`).
- **Nomes com prazo:** perguntar ao DNS só por `Resolve-WinForgeDnsNames` (Core.psm1), que pergunta os nomes juntos e espera com um prazo só (5 segundos), ou por `Test-WinForgeDnsResolution`, que passa por ela. O `GetHostAddresses` sem prazo espera o cliente DNS do Windows desistir de um servidor que não responde (10 segundos por nome).
- **Consultas de rede ao WMI com prazo:** `Get-NetAdapter`, `Get-NetIPAddress`, `Get-NetIPInterface`, `Get-NetIPConfiguration`, `Get-NetConnectionProfile`, `Get-DnsClientServerAddress` e `Get-VpnConnection` só por `Invoke-WinForgeNetQuery` (Network.psm1), com o prazo do `Invoke-WinForgeCimCommand`. Depois de uma sem resposta, as próximas desistem na hora, por 5 minutos (`Test-WinForgeNetQueryStuck`); quem lê uma lista vazia confere isso antes de dizer "nenhum adaptador". As gravações também têm prazo, pelo `Invoke-WinForgeCimCommand` direto, sem o atalho dos 5 minutos: a troca de DNS (`Set-WinForgeAdapterDns`) e a limpeza do cache (`Clear-WinForgeDnsCache`, que não para quem chama).
- **O que o Windows diz da conexão é um indício:** `Get-WinForgeInternetConnection` lê o indicador de conectividade do Windows pela API dele (`Windows.Networking.Connectivity`), na hora e sem o WMI. A faixa da Rede mostra o que ele diz e leva ao teste, que confirma; o teste e o reparo só mudam o conselho pelo acesso limitado (a rede que pede login) quando os pacotes também falham.
- **Serviços com prazo:** ligar e parar um serviço do Windows só por `Start-WinForgeService` e `Stop-WinForgeService` (WindowsUpdate.psm1), com 30 segundos. O `Start-Service` espera sem limite um serviço preso em "Iniciando". `Start-WinForgeService` espera um serviço que ainda está parando antes de pedir para ligar, como no exemplo da Microsoft, e diz no erro o que houve ("continua ligando", "continua parando" ou "parou logo depois de ligar"). Antes de parar um serviço que pode estar ligando ou parando, `Wait-WinForgeServiceSettled` espera ele assentar, com prazo: nesses estados o Windows recusa o pedido de parar.
- **Ação longa e a bateria:** uma ação que leva muitos minutos mexendo no Windows ou no disco, pedida sozinha, avisa da bateria e pergunta com o Não como padrão: no Reparo, `Show-WinForgeBatteryNotice` (o reparo completo, o DISM e o SFC pelo `-BatteryNotice` de `Invoke-WinForgeTool`, Otimizar a unidade num HD e o reparo do disco agendado); o Otimizar, a verificação completa do antivírus e a instalação das atualizações têm o mesmo cuidado. Dentro do Otimizar, quem avisa é ele.
- **Chamadas que o Parar não interrompe por dentro** (a consulta COM do Windows Update) rodam em `Invoke-WinForgeInBackground`, com espera em fatias curtas. Quem tem outras leituras a fazer enquanto isso usa as duas metades, `Start-WinForgeInBackground` e `Receive-WinForgeInBackground` (o prazo conta desde o começo), e larga num `finally`, com `Stop-WinForgeInBackground`, a tarefa que não chegou a receber: é assim que o Estado da proteção e a auditoria consultam o Windows Update (`Start-WinForgePendingUpdatesSearch` e `Get-WinForgePendingWindowsUpdates -Search`) enquanto leem o resto. A instalação do Windows Update (`Invoke-WinForgeUpdateInstall`) começa por `Start-WinForgeInBackground`, espera com o andamento na tela e larga a tarefa num `finally`, com `Stop-WinForgeInBackground`.
- **Nada preso segura o processo:** uma tarefa largada (no prazo ou no Parar) fica anotada (`Add-WinForgeStuckTask`), e a última linha da janela, do menu de texto, da verificação rápida e do monitor (`Stop-WinForgeStuckProcess`) dá 3 segundos para ela sair e encerra o processo com o código certo. Sem isso, um script que chama `-Action Check` com o Windows travado não receberia o fim.
- **Programas nativos** (DISM, SFC, winget...) rodam por `Invoke-WinForgeNative` ou `Invoke-WinForgeCapture`, que capturam a saída para a janela e tratam o código de saída.
- **O winget que só consulta tem prazo:** as listas (`winget list`, `winget list --id`, `winget search`, `winget upgrade`, `winget pin list`), a lista do backup (`winget export`) e a atualização da lista de pacotes (`winget source update`) só por `Start-WinForgeWingetRead` e `Receive-WinForgeWingetRead` (Software.psm1), num runspace à parte: 120 segundos para as listas (`$script:WinForgeWingetReadTimeoutSec`) e 300 para a lista de pacotes (`$script:WinForgeWingetSourceTimeoutSec`) e para a lista do backup (`$script:WinForgeBackupExportTimeoutSec`, Backup.psm1). Sem resposta, o winget é encerrado e `Problem` diz por quê; o que ele escreveu vai para os detalhes técnicos por `Write-WinForgeWingetEcho`. Também no monitor na bandeja.
- **O winget que instala, atualiza, desinstala ou importa nunca é esperado sem fim:** só por `Invoke-WinForgeWatchedNative` (Core.psm1) ou `Invoke-WinForgeLimited -Watch`, com a regra de `Get-WinForgeWingetVerdict` ([seção 12.4](#124-a-espera-pelo-winget)). `Invoke-WinForgeNative` e `Invoke-WinForgeCapture` ficam para as ferramentas que terminam sozinhas.
- **O comando terminar não quer dizer que deu certo:** desinstalar só conta quando o programa sai da lista do winget (`Wait-WinForgeUninstallResults`); atualizar, quando a versão instalada muda (`Confirm-WinForgeWingetUpgrades`); um ajuste, quando a leitura de depois mostra o valor novo. O que não pega não é oferecido de novo para sempre (`StuckUpgrades` e `RefusedTweaks`, em `settings.json`).
- **O Parar cancela o que o Windows Update está fazendo:** interrompida, `Invoke-WinForgeUpdateInstall` marca `$State.Abort`, e o script da instalação, ao sair, pede o `RequestAbort` do download ou da instalação em andamento. O tempo-limite só para de acompanhar, de propósito, e a tela diz que o Windows pode continuar.
- **A primeira letra maiúscula só por `ConvertTo-WinForgeHeadline`** (Security.psm1, usada por todos os módulos), pela regra invariante: o `ToUpper()` sem argumento segue o idioma do Windows (em turco, "i" vira "İ"). Uma frase que começa por uma lacuna leva o texto pronto nela ("{0} neste Windows, e este reparo não o recria."), e não a primeira letra numa lacuna e o resto em outra.
- **Uma parte da janela entra inteira:** monte a parte numa peça e ponha-a na tela de uma vez, como o Início faz (`Add-GuiHomePart`). Uma recusa do WPF vai para o log da janela e para um aviso, e não some.
- **Nenhum `catch` vazio:** no mínimo um `Write-Verbose` com o motivo, ou um comentário que diga por que o erro não importa.
- **Apagar pastas do WinForge** só com `Remove-WinForgeFolder`: o `Remove-Item -Recurse` do PowerShell 5.1 segue junções e, elevado, alcançaria pastas do sistema.
- **Procurar nas subpastas de uma pasta da conta sem entrar em atalhos de pasta:** o `Get-ChildItem -Recurse` do PowerShell 5.1 entra neles. Os atalhos quebrados do Menu Iniciar (`Get-WinForgeShortcutFile`), os duplicados (`Find-WinForgeDuplicateGroups`) e os restos de programas percorrem as pastas por conta própria e pulam o que é atalho de pasta.
- **Limpar uma pasta que outras contas do PC alteram** (a Temp do Windows; `Test-WinForgeSharedFolder` decide pelas permissões, e o perfil da conta não conta) só pela listagem de limpeza (`Get-WinForgeFolderListing -Cleanup`) e pela exclusão sem entrar em pastas (`Clear-WinForgeFolderContents -Shared`, `Remove-WinForgeSharedItem`): os arquivos soltos, as pastas vazias e os atalhos de pasta saem, e as outras pastas ficam. Entrar numa pasta dessas para apagar o que está dentro, pelo caminho, deixa outra conta trocar a pasta por uma junção entre a leitura e a exclusão; conferir antes não resolve. O tamanho prometido antes da pergunta vem da mesma listagem (`Get-WinForgeFolderSize -Cleanup`).
- **Arquivos só na nuvem** (o OneDrive com arquivos sob demanda) se reconhecem por `Get-WinForgeCloudOnlyAttributeMask`: não são abertos para conferir nada (o Windows os baixaria) e não contam no que ocupa o disco (`Local` em `Get-WinForgePathStats`).
- **Caminhos na linha de comando** sempre por `ConvertTo-WinForgeCommandLineArgument`: um caminho que termina em barra invertida engoliria os argumentos seguintes.
- **Um caminho digitado que não serve** (sem a unidade, que não existe ou numa unidade de rede mapeada, que o WinForge elevado não vê) é perguntado de novo, até três vezes, com o motivo logo acima; na terceira, a faixa diz o motivo e o botão "Tentar de novo" abre a mesma tela (Verificar uma pasta e a pasta da cópia da chave do BitLocker). Onde o caminho é uma das opções de uma lista (a Outra pasta do Backup antes de formatar e da Restauração, o arquivo de Importar ajustes), o que não serve termina na primeira vez, na faixa com o motivo e o mesmo botão.
- **O que não veio termina numa faixa que diz isso,** e não na genérica "Não foi concluído": o título próprio, o motivo (`Format-WinForgeReasonNote`) e o botão "Tentar de novo" (`-Next` com o Id da própria ação). Vale para uma leitura (o winget sem resposta no prazo ou que não lista, o DISM dos recursos opcionais, o backup dos valores de antes em Desfazer ajustes do WinForge), para um arquivo que não pôde ser gravado (Exportar ajustes aplicados: "O arquivo não foi salvo") e para uma consulta à internet (Verificar nova versão, com o download que falhou ou chegou diferente do publicado, Conferir dados online e o Pacote de suporte). Sem o botão quando tentar de novo não resolveria: sem o hash publicado, sem o WinForge.zip no release ou com a conta de outro Administrador.
- **A identidade na barra de tarefas** só por `Get-WinForgeAppId -Root`, nunca um texto fixo, e todo atalho que abre a janela a leva (`Get-WinForgeLaunchDefinition`) ([seção 10.6](#106-o-botão-na-barra-de-tarefas)).
- **O REG_DWORD não tem sinal:** o provedor do registro devolve um DWORD acima de 2.147.483.647 como UInt32 (as cores do Windows, com o alfa em FF, passam disso), e `[int]` desse valor dá erro. Grave por `Set-WinForgeRegistryDWord` ou `Set-WinForgeRegistryValue`, que levam o número ao Int32 com os mesmos 32 bits (`ConvertTo-WinForgeRegistryDWord`; o QWORD, `ConvertTo-WinForgeRegistryQWord`), e compare pelo mesmo caminho.
- **Nada de caminho de disco escrito no código** (`C:\...`), fora as reservas do `C:\Windows` e do `C:\ProgramData` quando a variável do Windows falta.

**Segurança**
- **Segredos fora do log:** `Write-WinForgeSecret` grava `[fora do log]` no lugar do valor, na janela; no menu de texto, o log pausa durante a linha.
- **Administrador só onde precisa:** a janela roda elevada; o monitor e a tarefa agendada nunca. A verificação rápida e o atalho não pedem.
- **O que vem de fora do código é conferido** antes de virar mudança no Windows: o diário e os backups (numa pasta em que qualquer programa da conta grava), o catálogo baixado e o pedido de outra abertura da janela.
- **As pastas que a pessoa e o Windows configuram não levam a limpeza ao sistema:** a pasta Downloads (do registro da conta) e a variável TEMP são recusadas dentro do Windows e dos programas (`Test-WinForgeSystemDataPath`, a mesma regra dos duplicados; uma TEMP dentro do Windows só vale se for a Temp do Windows), além da raiz do disco, do perfil e das outras pastas pessoais. As pastas do Windows e dos programas dessas travas vêm das duas fontes (`Get-WinForgeSystemFolderRoots`, Cleanup.psm1): as que o Windows informa e as das variáveis, protegidas as duas. A sobra do Apagar o espaço livre (`EFSTMPWP`, na raiz da unidade, onde qualquer conta cria pastas) só é apagada quando é uma pasta de verdade de uma conta de confiança (`Test-WinForgeCipherLeftoverOwned`).
- **O que o WinForge elevado grava de volta no Windows fica onde só Administrador grava:** o limite de pontos de restauração original, durante a criação de um ponto, e o DNS de antes da troca, que o desfazer põe como o DNS do PC, vão para `HKLM\SOFTWARE\WinForge`, e não para a pasta de dados (`%LOCALAPPDATA%`), que qualquer programa da conta altera. O backup do DNS das versões anteriores, que ficava lá, nunca é lido.
- **Segredos em arquivo só numa pasta fechada:** as senhas do Wi-Fi exportadas em texto (a Senha do Wi-Fi) e a cópia de trabalho da restauração das redes de um backup ficam numa pasta de `New-WinForgePrivateFolder` (Core.psm1): na Temp do Windows, criada já sem herança e só com os Administradores e o SYSTEM (pelos SIDs), com nome aleatório, apagada no fim. A Temp da conta (`%TEMP%`) não serve: os programas da conta, sem Administrador, leem o que está nela.
- **O que o WinForge elevado roda ou junta não passa por uma pasta da conta:** a cópia do Setup que desinstala e a montagem do pacote de suporte ficam numa pasta de `New-WinForgePrivateFolder`, e a versão nova da atualização com um clique e a cópia de segurança dela, numa pasta de `New-WinForgeProtectedUpdateSource`, em Arquivos de Programas ([seção 13.3](#133-atualizar-com-um-clique)). Numa pasta da conta, um programa dela troca um arquivo entre a conferência e o uso, ou põe um atalho de pasta (junção) no caminho. Um arquivo baixado é conferido de novo pelos bytes que vão ser usados. Um caminho que volta por um arquivo da conta (o `result.json`) nunca é apagado, e só aparece na mensagem se for uma das pastas que a troca usa; as pastas de dados juntadas num pacote só entram quando são pastas de verdade (`Test-WinForgeRealFolder`).
- **Fechar programas só por `Stop-WinForgeProcessGroup`,** que recusa sozinho um processo protegido (a tabela `$script:WinForgeProtectedProcessGroups`, com o motivo de cada um) e os serviços (a sessão 0, `Test-WinForgeProcessGroupService`). Programas pesando agora mostra os serviços que pesam no processador, mas eles nunca entram na lista de fechar.
- **O texto que vem do arquivo de um programa** (a descrição e o fabricante, `Get-WinForgeStartupFileInfo`: o nome de um item das chaves Run em Gerenciar inicialização, como no Gerenciador de Tarefas) vira uma linha só e aparece junto do arquivo que abre: qualquer programa escreve o que quiser ali. O conselho "do Windows" vem do lugar do arquivo, e não desse texto.
- **A pasta da fila de impressão que vem do registro** (`DefaultSpoolDirectory`, `Get-WinForgeSpoolFolder`) só vale quando passa pela trava (`Test-WinForgeSpoolFolderUsable`: um caminho completo num disco do PC, que não seja a raiz, sem ".", ".." nem ":" no meio, fora da rede e existente); senão, a padrão. Dela só saem os .SPL e .SHD do primeiro nível, com o Spooler parado, e uma pasta que é atalho para outro lugar não é lida.
- **A pasta do Windows só por `Get-WinForgeWindowsFolder`** (Core.psm1), que a tira da System32 que o próprio Windows informa (`[Environment]::SystemDirectory`): as variáveis `SystemRoot` e `windir` se trocam por uma variável da conta (`HKCU\Environment`, que qualquer programa da conta grava), também no WinForge elevado, e levariam o que ele abre como Administrador (o Diagnóstico de Memória) ou apaga (a fila de impressão) para outra pasta. Só fora do Windows, as variáveis.
- **A pasta ProgramData só por `Get-WinForgeProgramDataFolder`** (a da unidade do Windows), e não pela variável `ProgramData`, pela mesma razão: o Relatório de Wi-Fi copia de lá, como Administrador.
- **A unidade do Windows só por `Get-WinForgeSystemDrive`** (a da System32), e não pela variável `SystemDrive`: o CHKDSK e o reparo agendado, Otimizar a unidade (no Reparo e na etapa do Otimizar), a escolha da unidade de Apagar o espaço livre e a marca do disco do Windows na lista de discos do Diagnóstico (`Get-WinForgeDiskSummary`).
- **O nome do PC e a conta só por `Get-WinForgeComputerName` e `Get-WinForgeUserName`** (`[Environment]::MachineName` e `UserName`; as variáveis só fora do Windows), e não pelas variáveis `COMPUTERNAME` e `USERNAME`: Sobre este PC, o relatório, o arquivo da chave do BitLocker e o Backup antes de formatar.
- **A Área de Trabalho Remota só por `Test-WinForgeRemoteSession`** (o que o Windows diz agora: `GetSystemMetrics` com `SM_REMOTESESSION` e a sessão do console, `GlassSessionId`), com a variável `SESSIONNAME` só como um sinal a mais: ela é a do começo da sessão.
- **Nenhum programa que o WinForge executa como Administrador vem de uma pasta de variável:** o PowerShell que ele abre (o atalho, o monitor, a tarefa agendada, o instalador da atualização e a desinstalação gravada em Aplicativos instalados, por `Get-WinForgePowerShellPath`), o conhost da tarefa e o taskkill do Parar vêm da System32 que o Windows informa; o `MpCmdRun.exe` do Parar vem da pasta das plataformas do Defender (com o `InstallLocation` do registro só quando está dentro dela, `Test-WinForgePathStrictlyInside`) ou da clássica, no disco do Windows.
- **Os módulos e os programas do Windows só das pastas dele:** o Windows PowerShell procura um módulo primeiro em `Documentos\WindowsPowerShell\Modules`, onde qualquer programa da conta grava, e o WinForge elevado carregaria dali um módulo falso com o nome do Defender ou do BitLocker. A primeira instrução dos quatro scripts de entrada (`Gui`, `Console`, `Agent` e `Setup`) deixa no `PSModulePath` só a pasta de Arquivos de Programas e a do Windows, antes de qualquer comando (até o `Get-Process` vem de um módulo), e põe a System32 na frente do `PATH`. Os três `.cmd` fazem o mesmo com o primeiro PowerShell deles, o que também conserta o WinForge aberto de um PowerShell 7, que passa adiante o caminho dos módulos dele. O `WinForge.Unelevated.ps1` fica como está: ele roda sem Administrador.
- **As pastas de Arquivos de Programas só por `Get-WinForgeProgramFilesFolders`** (Core.psm1), que as lê de onde o Windows as anota (`ProgramFilesDir` e `ProgramFilesDir (x86)` em `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion`, na vista de 64 bits e sem expandir variáveis, por `Read-WinForgeMachineValue`): as variáveis `ProgramFiles` e `ProgramFiles(x86)` vêm do perfil da conta, como as outras, e levariam o atualizador que o WinForge executa como Administrador (o do Edge e o do Google, no Otimizar) para uma pasta da conta. Um valor que não é um caminho completo numa unidade, com `..` ou outra variável, ou cuja pasta não existe vale a pasta de sempre na unidade do Windows.
- **O que a Limpeza apaga como Administrador vem das pastas que o Windows informa:** a Temp do Windows (`Get-WinForgeWindowsTempPath`), os relatórios de erro e o cache da Otimização de Entrega (`Get-WinForgeCleanupTargets`), os despejos de memória e a análise de espaço usam `Get-WinForgeWindowsFolder`, `Get-WinForgeProgramDataFolder` e `Get-WinForgeSystemDrive`. A procura que confere caminhos escritos com variáveis (os atalhos quebrados) para antes, com o motivo e o lugar onde conferir, quando uma variável de pasta do Windows (`SystemRoot`, `windir`, `SystemDrive`, `ProgramData`, `ProgramFiles`, `ProgramW6432`, `ProgramFiles(x86)`) aponta para outro lugar (`Assert-WinForgeFolderVariablesTrusted` e `Get-WinForgeRedirectedFolderVariables`, Core.psm1): ela veria como quebrado o que funciona, e o ofereceria para remover. Uma ProgramData mudada pelo Administrador (`ProfileList`, em `HKLM`) não conta; as `CommonProgram*` ficam de fora; fora do Windows (nos testes), nada para. Com elas iguais, a procura continua lendo as variáveis, como antes (a tradução de 32 bits e a pasta Fonts): são as mesmas pastas. As sobras de Gerenciar inicialização seguem a mesma regra (`Test-WinForgeStartupTargetMissing`, Diagnostics.psm1): com uma variável levada, nada é dado como "não existe mais" (o Windows entrega o comando de um item como `%windir%\System32\SecurityHealthSystray.exe` já expandido com ela), e a tela diz por quê; o conselho "do Windows; melhor deixar ligado" vem de `Get-WinForgeWindowsFolder`. As pastas da própria conta (a Temp, os caches, a `LOCALAPPDATA`) continuam pelas variáveis.
- **Um arquivo que guarda um segredo nunca sobrescreve outro:** a cópia da chave do BitLocker é criada com `FileMode.CreateNew` (e " (2)" até " (50)" quando o nome está ocupado), com o nome do PC limpo das letras que um nome de arquivo não aceita (`Get-WinForgeKeyFileComputerName`).
- **As consultas ao Defender só por `Invoke-WinForgeDefenderQuery`** (Security.psm1), com o prazo do `Invoke-WinForgeCimCommand`; depois de uma sem resposta, as próximas desistem na hora, por 5 minutos. O DISM (o SMB 1.0 da auditoria e a lista dos Recursos opcionais, `$script:WinForgeFeatureRead`) roda num runspace à parte, com prazo (`Invoke-WinForgeInBackground`), e devolve texto: os objetos do DISM são de outro runspace.
- **As pastas de quem usa o PC, com o WinForge aberto pela conta de outro Administrador,** vêm do registro dessa pessoa (`Get-WinForgeInteractiveUserFolder`, Core.psm1), lido sem expandir as variáveis (o `Get-ItemProperty` as expandiria com as da conta do WinForge). O SID e a pasta do perfil dela vêm de `Get-WinForgeInteractiveUserProfile`; o Backup antes de formatar lista as pastas e os programas só da conta dela por ela (`Get-WinForgeBackupOwner`), e sem a leitura não lista os da conta do WinForge no lugar.
- **O valor de antes de um ajuste, ao desfazer:** o backup dos originais (`tweak-backup.json`) fica em `%LOCALAPPDATA%`, que qualquer programa da conta altera, e o desfazer grava com Administrador. Os caminhos e os nomes vêm sempre do catálogo; nos valores protegidos (o `HKLM` e as políticas do usuário, `Test-WinForgeTweakProtectedPath`), o valor do arquivo só volta se for ausente, um número ou um texto de até 260 letras (`Test-WinForgeTweakOriginalUsable`, Tweaks.psm1); senão, vale o padrão do Windows. No perfil da própria conta, volta como está.
- **O explorer.exe só por `Get-WinForgeExplorerPath`** (Core.psm1), o da pasta que o próprio Windows informa: ao abrir uma pasta ou uma página, ao mostrar um arquivo e quando o Windows não o relança (`Restart-WinForgeExplorerShell`, que o Parar espera terminar). Pelo nome só, o Windows o procuraria também no PATH e nas App Paths da conta; e a Proteção do Sistema é ligada na unidade do Windows (`Get-WinForgeSystemDrive`).
- **A pasta Documentos da exportação e da importação dos ajustes** é a de quem usa o PC com o WinForge aberto pela conta de outro Administrador (`Get-WinForgeTweakDocumentsFolder`, com o valor `Personal` do registro dela). Quando a pasta recusa a gravação (o Acesso a pastas controladas do Windows), o arquivo vai para Downloads\WinForge (`Get-WinForgeTweakSpareFolder`), a tela diz, e a importação procura nas duas.
- **Atualizar estado nas páginas de ajustes** (o botão e o F5) só por `Request-GuiTweaksRefresh` (`gui/MainWindow.Tweaks.ps1`): a lista lida de novo no mesmo ponto, e o foco de volta ao botão ou à chave em que estava.
- **Os aplicativos do Windows com a conta de outro Administrador:** os endereços da tabela de atalhos (`ms-settings:`, `windowsdefender:` e `ms-windows-store:`, `Test-WinForgeShortcutAppUri`) abrem pelo Explorador da sessão, que é o de quem usa o PC (`Start-WinForgeShellOpen`, Shortcuts.psm1); abertos direto, abririam na conta do outro. Na própria conta, direto. O site, as pastas e a de logs passam sempre por `Start-WinForgeShellOpen`, e os programas do Windows (as consoles, o Gerenciador de Tarefas) abrem direto, na conta do WinForge.
- **O Explorador nunca é aberto à mão com a conta de outro Administrador** (`Restart-WinForgeExplorerShell`): seria a área de trabalho, o Iniciar e a barra de tarefas de quem usa o PC nessa conta, com Administrador. O motivo diz como trazê-lo de volta na conta da pessoa. Quando o Explorador fica fechado (com outra conta, ou o explorer.exe aberto pelo WinForge que não abre ou não aparece), o erro leva a marca `WinForgeExplorerClosed` (`New-WinForgeExplorerClosedError`, Core.psm1); `Request-WinForgeExplorerRestart` lê a marca, e não a frase, e a tela (na própria conta, numa linha a mais) e a faixa da chave dizem como trazê-lo de volta: Ctrl + Shift + Esc e, no Gerenciador de Tarefas, Executar nova tarefa com explorer.
- **O zip de uma versão só é baixado com o hash publicado** e conferido (SHA-256), e só de endereços https do próprio repositório.
- **Decidir pelo estado, e não pela frase:** quem decide compara um estado (`Kind`, `Get-WinForgeFastStartupState`, `Get-WinForgeExpoXmpState`, `Get-WinForgeDiskHeatNote`), nunca o texto traduzido que a tela mostra: a frase muda com o idioma e com a tradução.

**Escrita** (as telas, o CHANGELOG e os READMEs)
- Frases curtas, em palavras do dia a dia. "Programas", e não "software".
- A `Description` de um item tem até 60 caracteres.
- O `Detail` de um resultado começa em minúscula (fora nomes como Lixeira ou DNS) e não tem ponto final: ele entra no meio de outras frases.
- As mensagens da janela só por `Show-GuiMessage`, com a frase em destaque e os verbos dos botões ([seção 10.5](#105-as-mensagens)); nunca a `MessageBox` do Windows direto.

## 21. Como estender

### 21.1 Uma ação nova

1. **A função:** no módulo do assunto, com o nome `Verbo-WinForgeNome` (único entre todos os módulos), seguindo o [contrato de uma ação](#9-o-contrato-de-uma-ação).
2. **O item:** em `Get-WinForgeNavigation`, na página e no grupo certos, do mais seguro ao mais fundo: `-Id "pagina.item"`, `-Label` igual ao título da ação, `-Description` de até 60 caracteres, `-Command`, `-Admin` se precisar e `-Keywords`.
3. **Se ela muda o PC:** `Add-WinForgeChange`, com o `Undo` quando der para desfazer.
4. **A faixa do fim:** `Set-WinForgeResultView` quando o resultado genérico não diz o bastante.
5. **Os textos:** rode `tools/Update-WinForgeTranslations.ps1` e traduza as linhas novas de `lang/en.po` e `lang/es.po`.
6. **Os documentos:** a linha em [funcionalidades.md](funcionalidades.md), a entrada no `docs/historico-de-builds.md` e, se a ação muda o que os READMEs dizem, os três READMEs ([seção 22.1](#221-a-página-do-repositório-no-github)).

### 21.2 Um ajuste novo

1. Em `Get-WinForgeTweakCatalog`, na categoria certa (as categorias e as páginas estão em `Get-WinForgeTweakPages`).
2. Só registro: `New-WinForgeRegistryTweak` com `-Changes` e o `Default` de cada valor. Mais que isso: `New-WinForgeTweak` com `Test`, `Capture`, `Apply` e `Revert`. Os blocos são criados com `GetNewClosure()` e não enxergam as variáveis `$script:` do módulo: uma constante fica numa função ou numa variável local.
3. As marcas, quando valem: `-Recommended`, `-Advanced`, `-RestartExplorer`, `-NeedsReboot`, `-Windows11Only`, `-MinBuild`. Num ajuste de registro, o Administrador é deduzido dos caminhos (`HKLM` ou `HKCU\Software\Policies`); no `New-WinForgeTweak`, é `-RequiresAdmin`.
4. Se a chave deve mostrar o recurso do Windows, e não o nome do ajuste: uma entrada em `Get-WinForgeTweakSwitchLabels`.
5. Os textos e os documentos, como numa ação.

### 21.3 Um módulo novo

1. `modules/Nome.psm1`, em UTF-8 com BOM, com um comentário no alto dizendo o que ele tem e `Export-ModuleMember -Function *` no fim.
2. O nome em `modules/Modules.psd1`, em `Common` (quase sempre), `Console` ou `Gui`.
3. A ordem importa: um módulo que chama funções de outro ao carregar (o Home monta textos no alto do arquivo com `Get-WinForgeText`) vem depois dele. O `Core` e o `Console` vêm primeiro.

### 21.4 Uma etapa no Otimizar

1. `New-WinForgePlanItem` em `Get-WinForgeMaintenancePlanItems`, na fase e no lugar certos, com um comentário dizendo por que ali, e os níveis em que entra (`-Levels`; sem ele, só na Completa). Uma etapa com você ou da fase Depois só cabe na Completa: a Rápida e a Recomendada não têm essas telas.
2. O que a etapa roda, em `Invoke-WinForgeMaintenanceStepAction` (um `switch` pelo Id da etapa).
3. A tela para onde a faixa leva quando a etapa tem problema, em `Get-WinForgeMaintenanceStepTarget`, e onde rodá-la sozinha, pelo nome, em `Get-WinForgeMaintenanceStepReference` (o histórico).

### 21.5 Uma conferência no monitor

1. A entrada em `Get-WinForgeAgentChecks`: `Id`, `EveryMinutes`, `RepeatHours` e `Heavy` (leitura demorada, em segundo plano).
2. A leitura e o aviso em `Agent.psm1`. O monitor só lê.
3. Se o aviso abre uma ação: o Id dela em `Get-WinForgeAgentActionIds`. Sem isso, a janela recusa o pedido.

## 22. Montar e publicar uma versão

1. **A versão:** `$script:WinForgeBuild` em `modules/Core.psm1` (por exemplo `"6.0.2"`). É o único lugar: o instalador, a atualização e o Setup leem dali.
2. **O CHANGELOG:** a seção `## <versão> — <data>` no alto do `CHANGELOG.md`, com a abertura e os destaques em palavras de quem usa; o texto do release é a versão em inglês dela. O detalhe vai na seção `## Build <versão>` do `docs/historico-de-builds.md`: a abertura, os destaques e "Mudou para quem usa", agrupado por página.
3. **As traduções:** `tools/Update-WinForgeTranslations.ps1`, e nenhuma linha sem tradução nos dois `.po`.
4. **Assinar** (quando houver certificado): `tools/Sign-WinForge.ps1 -Certificate <certificado>`. Ele só assina; as assinaturas ficam dentro dos scripts.
5. **Montar o zip:** `tools/New-WinForgePackage.ps1` grava `dist\WinForge.zip` com os arquivos de `Get-WinForgePackageFiles` dentro de uma pasta `WinForge`, o CHANGELOG das cinco versões mais recentes e o `SHA256SUMS.txt` do que está no zip. No fim, mostra o SHA-256 do zip. Com o git, só vai o que está nele: um arquivo que não é do repositório numa das pastas do pacote (um `.bak`, um certificado) para a montagem; sem o git, um aviso. Um zip que não terminou de ser montado sai.
6. **Conferir num PC:** a versão montada, num Windows 10 e num Windows 11, antes de publicar ([seção 23](#23-riscos-e-limitações-conhecidas)).
7. **Publicar no GitHub:** um release publicado (nem rascunho, nem pré-lançamento), com a tag da versão (como `v6.0.2`) e o arquivo com o nome exato `WinForge.zip`. O GitHub publica o SHA-256 de cada arquivo do release, e é ele que a atualização com um clique confere: sem ele, nada é baixado. Ponha também o SHA-256 que a ferramenta mostrou na página da versão, para quem baixa à mão. O release publicado fica travado: o arquivo e a tag não mudam mais, e o nome da tag não pode ser usado de novo. Uma correção depois de publicar sai como versão nova (`6.0.1`, `6.0.2`); nas notas da anterior entra só um aviso apontando para ela.
8. **A versão do zip tem de ser a da tag:** a janela avisa quando o `Core.psm1` do pacote diz outra versão (`v6.0.0` e `6.0` são a mesma).

O link `releases/latest/download/WinForge.zip` dos READMEs sempre leva ao último release, e por isso o nome do arquivo não pode mudar.

### 22.1 A página do repositório no GitHub

O GitHub mostra o `README.md` da raiz na página do repositório, e o da pasta `docs` ao abrir a pasta. O que a página precisa ter:

- **Os READMEs nos três idiomas:** `README.md` (inglês, o que a página do repositório mostra), `README.pt-BR.md` e `README.es.md`, com a linha dos idiomas no alto de cada um, com os mesmos títulos e na mesma ordem. Os nomes das telas são os das traduções do WinForge (`lang/en.po` e `lang/es.po`), para quem lê o README achar o mesmo nome na janela. Um texto que muda num README muda nos três.
- **Os links:** os arquivos que vão no zip (`LICENSE`, `CHANGELOG.md`, os outros READMEs e o ícone), por caminho relativo, que o GitHub ajusta ao branch aberto e que funciona também na pasta extraída; os documentos da pasta `docs`, que não vão no zip, pelo endereço no GitHub; o download e as versões, pelos endereços do release; o site, na linha do download, pela página do idioma de cada README (`usewinforge.com.br`, `/en/` e `/es/`, as mesmas de `Get-WinForgeWebsiteUrl`).
- **Uma ajuda que pede atenção** (os scripts sem assinatura) num alerta do GitHub (`> [!IMPORTANT]`), um só por README; as perguntas frequentes em `<details>`, que abrem com um clique.
- **Os diagramas** em Mermaid, num bloco `mermaid`, que o GitHub desenha nos arquivos Markdown (os deste documento).
- **O "About" do repositório** (a engrenagem ao lado de About), à mão, porque não fica em nenhum arquivo:
  - **a descrição:** "Free, open-source Windows 10/11 maintenance tool in PowerShell: cleanup, repair, updates, security checks and app management via winget, with alerts before problems. Portuguese, English and Spanish.";
  - **o site** (Website): `https://usewinforge.com.br`;
  - **os tópicos** (só letras minúsculas, números e hífens, até 50 caracteres cada e no máximo 20): `windows`, `windows-10`, `windows-11`, `powershell`, `wpf`, `winget`, `windows-update`, `windows-maintenance-utility`, `pc-maintenance`, `system-maintenance`, `system-repair`, `cleanup`, `diagnostics`, `windows-tweaks`, `privacy`, `pc-cleaner`, `debloat`, `system-tools`, `windows-optimizer-pc`, `windows-utility-kit`;
  - **Releases** marcado, para a página mostrar a versão mais recente.
- **A imagem de prévia** (Settings > Social preview), à mão também: a `github-social-preview-1280x640.png` (em inglês) do Brand Kit (`05-redes-sociais`). É a imagem que aparece quando alguém compartilha o link do repositório.
- **As capturas do Início**, uma por idioma (`docs/images/inicio.png`, `inicio-en.png` e `inicio-es.png`, em 1376 x 1001), entram cada uma no README do seu idioma pelo endereço `raw.githubusercontent.com`, com o texto alternativo nesse idioma. Refaça as três quando o Início mudar de aparência e a cada versão: o rodapé da barra lateral mostra a versão ("Versão 6.0.2").
- **Os selos do README** vêm do shields.io, e o da versão lê o último release publicado: sem release, ele não mostra um número.

## 23. Riscos e limitações conhecidas

- **A 6.0 e as seguintes ainda não passaram pela conferência inteira num PC.** A 6.0.1 foi instalada e usada num PC com Windows 11, onde apareceram os três problemas que a 6.0.2 corrige. A 5.0 foi instalada e aberta num PC com Windows 11, que mostrou a janela do instalador caindo no console (corrigido na 5.0.1); a janela do instalador, do atualizador e do desinstalador usa o WPF, que só roda no Windows. A última conferência inteira foi a da 4.5, em dezembro de 2026: o repositório e o zip num PC com Windows 11, e a atualização com um clique numa máquina virtual (da 4.0 para a 4.5, sem e com Administrador, e a recusa de um arquivo com o SHA-256 errado).
- **Antes de divulgar uma versão,** repita a conferência num Windows 10 e num Windows 11: instalar, abrir pelo `WinForge.cmd`, Verificar o PC, Otimizar, atualizar com um clique a partir da versão anterior e desinstalar.
- **As conferências automáticas do repositório não rodam as ações:** a cada envio ao `main` e em cada pull request, o `ci.yml` confere, num Windows do GitHub, a sintaxe, os módulos, o C# e os XAML no PowerShell 5.1, abre a janela em todas as páginas, e passa o PSScriptAnalyzer e os testes de `tests/`. Das ações do WinForge, só Versão e pastas roda ali: uma mudança no código pede a conferência de quem a fez e, antes de publicar, a conferência num PC com Windows.
- **Os scripts não são assinados,** e o Windows pode avisar ao abrir. Os READMEs dizem isso e mostram como conferir o zip pelo SHA-256 publicado.
- **A energia que cai no meio da troca de arquivos:** na atualização com um clique, o WinForge termina a troca ao abrir ([seção 13.3](#133-atualizar-com-um-clique)). No instalador aberto à mão (`WinForge-Setup.cmd`), a versão nova está numa pasta que a pessoa escolheu, e o WinForge não roda nada dela sozinho: ele avisa uma vez, e abrir o `WinForge-Setup.cmd` de novo termina a instalação. Uma queda no primeiro instante da troca vinda de uma versão até a 6.0, antes de o `WinForge.Gui.ps1` novo chegar, também fica para o instalador.
- **A atualização com um clique depende do contrato do Setup** ([seção 13.3](#133-atualizar-com-um-clique)) e do nome `WinForge.zip`. Mudar qualquer um dos dois quebra a atualização das versões já instaladas.
- **A identidade na barra de tarefas também é contrato** ([seção 10.6](#106-o-botão-na-barra-de-tarefas)): outro cálculo daria outra identidade à mesma pasta, e os atalhos e os itens fixados dela deixariam de se juntar à janela. Quem fixou o WinForge na barra numa versão anterior desafixa e fixa de novo, uma vez.
- **O WMI e os serviços do Windows podem não responder.** As leituras têm prazo e a janela não trava, mas um PC com o WMI quebrado mostra muitas delas como "Não foi possível ler".
- **O backup do DNS das versões anteriores não é usado:** quem trocou o DNS numa versão anterior e atualizou volta ao DNS do roteador pelo Automático de Trocar o servidor DNS, como o Desfazer diz; um DNS fixo de antes (o da empresa, um Pi-hole) a pessoa põe de novo à mão.
- **A rede conectada, com a Localização desligada,** vem da API de conectividade do Windows, que dá a conexão preferida: com o cabo e o Wi-Fi ligados ao mesmo tempo, a Senha do Wi-Fi pode não saber qual rede Wi-Fi está conectada, e o padrão fica no Voltar.
- **Programas só da conta pedem o UAC ligado e a mesma conta:** com o UAC desligado, ou com a janela aberta com a conta de outro Administrador, o winget continua recusando desinstalar e atualizar esses programas, e a faixa diz o que fazer ([seção 12.3](#123-rodar-sem-administrador)).
- **O winget pode faltar** (num Windows recém-instalado, ele chega quando a Microsoft Store se atualiza): as ações de programas dizem que falta o Instalador de Aplicativo (`Get-WinForgeWingetMissingResult`), com o botão do reparo (`Repair-WinForgeWinget`); a página Programas avisa no alto, e a restauração de um backup oferece repará-lo ali mesmo (`Register-WinForgeWinget`). Um winget antigo, sem o `winget pin`, faz Manter programas na versão atual dizer isso e levar à atualização pela Microsoft Store.
- **A conferência do relógio é a do cabeçalho `Date` de um servidor HTTP**, com um a dois segundos de folga: até 10 segundos de diferença, o relógio conta como certo. Sem resposta desse servidor (sem internet, um portal de Wi-Fi no caminho), vale o que o `w32tm` respondeu. O Windows fora de domínio não corrige sozinho mais de 15 horas (`MaxPosPhaseCorrection` e `MaxNegPhaseCorrection`); aí o relógio só vai para a hora do servidor com a pessoa concordando, e num PC de domínio o WinForge não o muda por fora.
- **A temperatura máxima de um disco é a que ele informa ao Windows** (`TemperatureMax`): muitos adaptadores USB e controladores não informam (ou dizem 0), e aí valem os limites fixos (70 °C num SSD, 55 °C num HD, 60 °C sem o tipo).
- **O XMP/EXPO é deduzido da velocidade da memória** (`Get-WinForgeExpoXmpState`): o Windows não diz o perfil escolhido na BIOS. A linha do Teste de memória só aparece com a memória acima do que o módulo anuncia ou da velocidade padrão da geração.
- **A ativação do Windows é lida pelo licenciamento do WMI**, que leva alguns segundos: por isso ela aparece em Sobre este PC e no relatório, e não no Início.
- **O que sobrou na inicialização é reconhecido de dois jeitos** (`Get-WinForgeStartupLeftoverReason`): o arquivo que o item abre não existe mais num disco fixo, ou só sobrou o `Update.exe` do Squirrel (o instalador de programas como o Discord, o Slack e o FACEIT), sem o programa nas pastas `app-*` nem na `current`. O resto de outro atualizador que ficou para trás não é reconhecido, e o item continua na lista de ligar e desligar. Numa chave de todos os usuários, um comando com uma pasta da conta (`%LOCALAPPDATA%`...) nunca é dado como sobra: o WinForge só vê a pasta da própria conta. Com as variáveis de pastas do Windows levadas para outro lugar, nada é dado como sobra: os restos de verdade ficam na lista de ligar e desligar até as variáveis voltarem.
- **O backup antes de formatar guarda as senhas do Wi-Fi em texto,** e a tela avisa para proteger o backup.
- **As pastas da Temp do Windows ficam na limpeza.** Numa pasta que outras contas alteram, a Limpeza tira só o que sai sem entrar em outra pasta ([seção 20](#20-regras-de-engenharia)). Apagar uma pasta inteira dali com segurança pede abrir cada pasta e apagar pelo que ficou aberto, e não pelo caminho, com chamadas do Windows em C#; isso só pode ser escrito e conferido num Windows de verdade, e fica para uma versão futura. A sobra do cipher, quando é dele, ainda é apagada pelo caminho. A pasta Temp da própria conta é limpa inteira: outra conta não grava no perfil.
- **Os serviços em Programas pesando agora dependem de o Windows deixar ler o processador deles:** com o WinForge como Administrador, aparecem os que usam a partir de 5%; sem ele, nenhum, como antes. O nome de um item das chaves Run em Gerenciar inicialização é o que o arquivo do programa diz (a descrição); sem ela, o nome do valor.
- **O Spooler de Impressão preso não é forçado:** ligando ou parando por mais de 30 segundos, o Destravar a impressão pede para reiniciar o PC. Encerrar o processo dele resolveria sem reiniciar, mas derrubaria o que outro programa estivesse imprimindo; fica para depois de conferir num PC. O aviso da bateria depende da leitura do Windows (`Win32_Battery`): sem ela, nada muda.
- **As exclusões arriscadas são as da lista da Microsoft** (o disco inteiro, as pastas do Windows, dos programas e temporárias, os tipos e os programas que os ataques usam): uma exclusão legítima pode cair nela (um `.jpg` numa empresa, por exemplo), e a auditoria manda revisar, não apagar. A pasta de um programa instalado (`C:\Program Files\Contoso`), que a Microsoft também desaconselha, não entra: daria aviso em exclusões comuns de jogos e programas de trabalho. Sem Administrador, ou com uma política que as esconde, a linha fica fora da nota.
- **As pastas de quem usa o PC, com o WinForge aberto pela conta de outro Administrador,** só são lidas com a sessão dessa pessoa aberta (o registro dela carregado); senão, a Verificar uma pasta oferece só "Outra pasta ou arquivo".
- **O winget é o da conta:** o WinForge chama o `winget` pelo atalho que o Windows põe na pasta da conta (`%LOCALAPPDATA%\Microsoft\WindowsApps`), também elevado, e essa pasta é da conta. Fica assim, como limitação aceita: o `winget.exe` chamado de dentro da pasta do pacote roda fora dele, com as configurações em outra pasta, e as telas e o terminal da pessoa veriam estados diferentes; e conferir o atalho não protege, porque a pasta dele é da conta.
- **O espaço livre do disco do Windows** (`Get-WinForgeSystemDriveFreeBytes` e `Get-WinForgeSystemDriveSpace`, Core.psm1) ainda vem da variável `SystemRoot`. Só é lido para mostrar (no Início, na Limpeza, na Manutenção, no Diagnóstico e no monitor); para o resto, a unidade do Windows vem de `Get-WinForgeSystemDrive`. Também só para mostrar, o nome do PC no alto do Início e do menu de texto e no cabeçalho do log vem da variável `COMPUTERNAME`, e a conta no aviso de outra conta da Limpeza, da `USERNAME`. Gerenciar inicialização compara a conta das tarefas agendadas com a `USERNAME` e com o SID da conta.
- **A instalação das atualizações pelo caminho síncrono não se cancela:** quando o Windows recusa o pedido assíncrono, o `Download()` e o `Install()` não têm cancelamento; o Parar larga o runspace, e o Windows termina a etapa em andamento.
- **O valor de antes de um ajuste, do mesmo tipo, ainda vem do arquivo da conta:** nos valores protegidos, um número ou um texto curto do `tweak-backup.json` volta ao registro do computador ao desfazer, no caminho e no nome do catálogo. Levar esses originais para o registro do computador, como o limite de pontos e o DNS, mudaria o backup de todos os ajustes e a leitura das versões anteriores: fica para depois da conferência.
- **O Explorador aberto à mão continua com Administrador** na própria conta, quando o Windows não o relança sozinho em 6 segundos (ele vem da pasta do Windows); com a conta de outro Administrador, ele não é aberto. Abri-lo sem Administrador pela tarefa de uma vez só (`Invoke-WinForgeLimited`) precisa de conferência num PC.
- **Com a conta de outro Administrador, a Limpeza trabalha nas pastas da conta do WinForge** (a Temp, a Lixeira, a Downloads, as pastas pessoais da Análise de espaço e dos duplicados, os atalhos pessoais, o AppData), e a tela avisa (`Write-WinForgeOtherAccountNotice`). Verificar uma pasta, a exportação e a importação dos ajustes e o Backup antes de formatar já usam as de quem usa o PC (`Get-WinForgeInteractiveUserFolder`).
- **A Proteção de Administrador do Windows 11** eleva numa conta escondida (`ADMIN_` e o nome), com perfil próprio, e o WinForge a trata como a conta de outro Administrador: a Limpeza limpa a Temp, a Lixeira e a Downloads dessa conta, os ajustes do perfil do usuário aparecem como "Outra conta", e o winget, os dados da janela e o relatório são os dela. O WinForge a reconhece (`Test-WinForgeAdministratorProtection`: `TypeOfAdminApprovalMode` em 2 e o nome da conta; `AdminProtection` em `Get-WinForgeSessionInfo`), e os avisos dizem que foi o Windows que trocou de conta e como usar a própria (`Get-WinForgeAdministratorProtectionText`, Console.psm1); o comportamento é o mesmo. Mudá-lo precisa de conferência num PC com a proteção ligada.
- **As pastas da conta continuam gravadas pelo WinForge elevado** (a de dados, com os logs e as preferências, e a Downloads, com o zip baixado e o pacote de suporte): são da pessoa, por desenho. Um programa que já controla a conta e redireciona essas pastas para fora delas, com técnicas além da junção comum, fica fora dessa proteção.
- **Os caminhos que a inicialização mostra** continuam expandidos com as variáveis do processo (é o que o Windows faz ao abrir o programa). O que a Limpeza apaga e protege, o que o WinForge executa e a unidade em que o CHKDSK e Otimizar a unidade agem vêm do que o Windows informa, e a procura de sobras e de atalhos quebrados para quando as variáveis apontam para outro lugar ([seção 20](#20-regras-de-engenharia)).
- **O `WinForge-Console.cmd` só reconhece a verificação rápida silenciosa quando `-Action Check` vem primeiro.** Os READMEs mostram nessa ordem.
- **A conferência da política nos `.cmd` vê a Diretiva de Grupo e a assinatura do script que abre:** com AllSigned, um WinForge assinado por um editor em que o PC ainda não confia faz o PowerShell perguntar, e escondido a janela não abre. O modo de linguagem restrita (AppLocker, WDAC) não é conferido antes: a regra padrão do AppLocker libera Arquivos de Programas, e a conferência barraria sem motivo a cópia instalada.
- **A pergunta do Modern Standby compila na thread da janela:** `Test-WinForgeModernStandby` (Core.psm1) compila o `GetPwrCapabilities` (Add-Type) na primeira montagem do índice da busca ou da lista de ajustes, uma vez por sessão; num PC com o Windows PowerShell 5.1, pode passar de meio segundo (a medir num PC).

## 24. Glossário

| Termo | O que é |
|---|---|
| **Ação** | Uma função do WinForge chamada por um item da navegação. |
| **Atalho do Windows** | Um item que abre uma janela do próprio Windows (`Shortcut`). |
| **Destaque** | O item principal de uma página (`Accent`), com botão próprio no alto. |
| **Faixa** | O bloco no fim de uma ação, com o título do resultado, a frase e o botão do próximo passo. |
| **Resumo** | O que a ação disse, organizado em seções, abaixo da faixa. |
| **Etapa com você** | Uma etapa do Otimizar que pergunta (fase Antes). |
| **Parte automática** | As etapas do Otimizar que rodam sem perguntar. |
| **Parte** | Um trecho de um fluxo em etapas que não é uma etapa (`Write-WinForgePhase`), como as perguntas antes da parte automática. |
| **Faixa de resumo** | A faixa do alto de uma página, com o estado do assunto dela (`New-GuiPageStatus`). |
| **Nota de saúde** | O número de 0 a 100 do Início. |
| **Monitor** | O ícone na bandeja (`WinForge.Agent.ps1`). |
| **Dados online** | O catálogo de programas essenciais e de datas de suporte do Windows, baixado do repositório. |
| **Trava de estado** | O mutex que protege os arquivos de `%LOCALAPPDATA%\WinForge`. |

## 25. Documentos relacionados

O [índice da pasta docs](README.md) diz o que cada documento tem. Os que mais servem a quem mantém o WinForge:

| Documento | O que tem |
|---|---|
| [funcionalidades.md](funcionalidades.md) | Cada página e cada item, com a frase e o Administrador |
| [CHANGELOG.md](../CHANGELOG.md) | O que mudou para quem usa, versão a versão |
| [historico-de-builds.md](historico-de-builds.md) | O detalhe de cada build |
| [CONTRIBUTING.md](../.github/CONTRIBUTING.md) | Como contribuir |
| [SECURITY.md](../.github/SECURITY.md) | Como relatar uma falha de segurança |
| [brand/README.md](../brand/README.md) | A marca: o logo, as cores, as fontes e as regras de uso |
| [tools/brand-kit/README.md](../tools/brand-kit/README.md) | Como montar o Brand Kit a partir da marca e do código |

O que mudou no código de uma versão para outra está no histórico do git.
