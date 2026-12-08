# Apresentaqui

Versão inicial em Flutter para apresentar slides sincronizados em vários aparelhos da mesma rede local. O computador Windows do apresentador hospeda o site. Os espectadores abrem o IP diretamente ou escaneiam o QR Code, sem conta, sala ou código.

## Usar o aplicativo

1. Extraia **todo** o pacote `dist/Apresentaqui-Windows-0.2.0+3.zip` para uma pasta.
2. Abra `apresentaqui.exe`, mantendo a pasta `data` e as DLLs ao lado dele.
3. Clique em **Abrir arquivo**, arraste um PPTX, PDF ou imagens PNG/JPG, ou selecione um item em **Arquivos recentes**. O exemplo permite experimentar o fluxo.
4. O painel de apresentação abre no primeiro slide. Navegue pelas miniaturas, slides e etapas e projete localmente se houver um monitor selecionado. Em PDFs, o painel abre assim que a primeira página estiver pronta.
5. Clique em **Reorganizar slides** para ajustar a ordem e ampliar as prévias. Depois, use **Voltar à apresentação**. Recentes reabre os arquivos de origem. A reorganização vale para a apresentação aberta.
6. Clique em **Iniciar compartilhamento** para ver o QR Code e o endereço no painel. Os alunos acessam pela mesma rede e entram diretamente no slide e na etapa atuais.
7. Use **Voltar à apresentação** para retomar os controles. Durante a aula, clique no endereço para copiá-lo ou pressione **Q** para abrir e fechar o QR no painel. O telão e os aparelhos conectados continuam mostrando os slides.

Para exibir o código em tamanho grande, escolha **Abrir QR em outra janela** no convite inicial ou no menu do QR. Com a janela em foco, pressione **Espaço** para alternar entre os monitores e **Esc** para fechar. A janela volta ao último monitor escolhido, se ele estiver conectado.

Em **Configurações → Aparência**, escolha uma das oito paletas no seletor **Tema visual**. **Índigo e ciano** é o padrão. Ao aplicar, a escolha é salva neste computador e passa a valer para o painel, o convite no telão e os navegadores conectados.

Em **Configurações → Alunos**, escolha **Somente ao vivo**, **Revisar até onde a aula chegou** ou **Navegação livre**. O modo de revisão mantém disponíveis as posições que a aula já alcançou quando o professor volta. Na revisão e na navegação livre, cada aluno pode trocar de slide e usar **Voltar ao vivo** para acompanhar o professor novamente. O modo pode ser alterado durante a aula.

O site e seus recursos são servidos pelo próprio aplicativo; o uso na rede local dispensa internet. O app mantém uma cópia de sessão de PNGs e JPEGs estáticos de até 1920 px no maior lado, preservando a codificação original. Imagens maiores são reduzidas proporcionalmente. As cinco conversões de PPTX usadas mais recentemente ficam em cache local, inclusive entre execuções. Editar o arquivo ou trocar o modo de animação exige outra preparação. PPTX aceita aparecer/desaparecer por clique, inclusive grupos e efeitos simultâneos. O apresentador avança pelas etapas antes de mudar de slide. Para efeitos incompatíveis, o app explica quais slides foram afetados e oferece uma versão estática mediante escolha explícita. Apresentações do Google Slides também podem ser exportadas em PPTX ou PDF.

As teclas ←/→ percorrem as etapas e os slides, **B** alterna a tela preta e **Q** abre e fecha o QR no painel. Para ir direto ao início de um slide, clique no contador ou pressione **Ctrl+G**, digite o número e confirme com **Enter**.

Slides com animações exibem uma barrinha por etapa e o total abaixo da miniatura. A trilha abaixo do slide principal indica a etapa atual. `Etapa 0` é o estado antes do primeiro avanço.

**Laser virtual.** Pressione **K** ou clique em **Laser** no painel ao vivo. Mova o mouse sobre o slide para apontar no projetor e nos navegadores conectados. Com o laser ativo, segure o botão principal e arraste para deixar um rastro que se apaga sozinho em cerca de um segundo. As marcas somem ao sair da imagem ou trocar de slide ou etapa. Abra a engrenagem ao lado de **Laser** para escolher outra tecla ou um botão do mouse. O botão escolhido funciona ao clicar sobre o slide no painel. A configuração fica salva.

Na engrenagem, o laser também pode assumir a forma de **ponto, seta, mouse, mão, mira ou marcador**. A prévia mostra a cor e o tamanho em fundos claros e escuros. O formato salvo aparece no projetor e nos navegadores.

**Anotações sobre o slide.** A barra abaixo da imagem tem Retângulo (**R**), Elipse (**O**), Seta (**A**), Linha (**L**), Caneta (**P**), Texto (**T**) e Borracha (**E**). Clique e arraste para traçar ou selecione **Texto** e clique no slide para digitar no lugar. Pressione **Enter** ou clique fora do campo para confirmar. **Esc** cancela a edição. Com o cursor, dê dois cliques em um texto para editá-lo. Use o seletor de cor antes de desenhar ou selecione uma marca com o cursor para mudar a cor dela. **V** volta ao cursor. Fora da edição de texto, **Esc** sai da ferramenta e, quando a borracha está ativa, retoma a ferramenta anterior. Use **Ctrl+Z** para desfazer e **Ctrl+Shift+Z** para refazer. As anotações aparecem no telão e nos navegadores, ficam vinculadas à etapa atual e duram até o encerramento da apresentação.

**Navegação e zoom do espectador.** Quando o professor liberar a navegação, clique ou toque na borda direita do slide para avançar e na esquerda para voltar. Também dá para deslizar um dedo para a esquerda ou direita. No celular, use a pinça para ampliar ou reduzir e arraste para explorar a imagem ampliada. No desktop, o menu **Zoom do slide**, na lupa junto ao controle de tela cheia, oferece **Ampliar**, **Reduzir** e **Ajustar à tela**. Com a área do slide em foco, use **+** e **−** para ajustar o zoom, as setas para percorrer a imagem e **0** para restaurar o tamanho. O zoom acompanha as etapas e volta ao tamanho original ao trocar de slide. **Ao vivo** indica acompanhamento. Durante a leitura individual, aparece **Em revisão** com o botão **Voltar ao vivo**. Em caso de queda, **Sem conexão** identifica que o visualizador está tentando reconectar.

**Controle remoto pelo celular.** Clique em **Controle pelo celular** no painel para gerar um QR Code privado e um link copiável (`?token=...`) exclusivos do professor, mantidos separados do QR Code dos alunos. Use **Gerar novo código** para revogar o token anterior ou **Desativar controle** para encerrar o acesso remoto. No smartphone na mesma rede, a página sincroniza em tempo real via WebSocket, mantém a tela ativa durante a aula (*Wake Lock*) e exibe a hora atual, cronômetro interativo da aula, prévia do slide atual, miniatura do próximo slide ou etapa e notas do apresentador.

A navegação sem olhar para a tela funciona deslizando horizontalmente sobre a prévia ou abrindo o **Modo Passador** em tela cheia, com áreas de toque ampliadas para **Anterior** e **Próximo** e vibração diferenciada ao avançar etapa, mudar de slide ou chegar ao último slide. O controle também oferece lista rápida para ir direto a qualquer slide, alternância do QR Code dos alunos no telão (`Shift+Q`), **Laser pelo celular** usando a prévia do slide como touchpad (com opção de rastro) e atalhos para **Tela preta** e **Quadro branco**.

**Encerrar apresentação** mantém uma mensagem de encerramento no site. **Parar compartilhamento**, nas configurações de rede, desliga o site e mantém a apresentação local na mesma posição. Fechar o app também desliga o site.

**Quadro branco.** Abra um quadro avulso na tela inicial ou use **W** durante a aula. Na barra de anotações, navegue ou crie páginas, escolha um fundo e cole imagens com **Ctrl+V**. Selecione **Texto** para ajustar o tamanho ou use o **Cursor** para mudar o tamanho de um texto existente. **H** ativa o marca-texto e **S** ativa o holofote.

**Notas e exportação.** Use os botões de tamanho e expansão no cartão **Notas**. No diálogo de encerramento, **Exportar aula em PNG** salva os slides visíveis, suas etapas e as páginas do quadro com as anotações em uma nova pasta. Ao trocar o arquivo com conteúdo no quadro ou anotações, confirme o descarte.

**Ferramentas da turma.** A barra direita separa as abas **Aula** e **Interação**, com botão para abrir uma janela pop-up ampliada contendo **Dúvidas**, **Mãos levantadas**, **Enquete**, **Mural** e **Tempo**. O professor recebe avisos visuais e sonoros discretos (silenciáveis) quando um aluno levanta a mão ou envia uma dúvida, pode projetar uma dúvida selecionada no telão e reutilizar enquetes pelo histórico da aula. No controle remoto, abra **Timer e enquete** para acompanhar e controlar as atividades. O cronômetro da aula e sua meta são sincronizados entre o painel do professor e o celular. Em **Configurações → Aparência**, ative **Modo sala escura** para reduzir o brilho do painel.

**Visualizador do aluno.** Os alunos podem levantar a mão (acompanhando a posição na fila e o aviso quando chamados), enviar dúvidas (identificadas ou anônimas, vinculadas ao slide atual) e apoiar (+1) dúvidas de colegas, votar e trocar o voto em enquetes quando liberado, favoritar slides, escrever notas pessoais e baixar o slide anotado em PNG quando permitido. Em telas pequenas, a pílula de zoom mostra a ampliação por alguns segundos e **Ajustar** volta ao enquadramento normal.

Quando a aula usa apenas o controle remoto, **Encerrar apresentação** também fecha o servidor local. O controle remove o token da barra de endereços após abrir a sessão.

## Apresentar em dois monitores

Conecte o projetor ou outro monitor e escolha **Estender** no Windows (`Win + P`). Clique no ícone de projeção no cabeçalho, escolha o monitor na lista e clique em **Ativar projeção**. Com o compartilhamento ativo, abra o QR no painel e escolha **Mostrar QR no telão** para exibi-lo no canto inferior direito do slide. Use **Ocultar QR do telão** para remover o código.

As setas, Page Up/Page Down, espaço e **B** funcionam nas duas janelas durante a aula. **Shift+Q** alterna o QR no canto do telão. A tela preta também oculta o código. **Esc** na projeção fecha somente essa janela. Também é possível abrir, fechar ou trocar o monitor pelo gerenciamento, sem interromper o site dos alunos. Ao encerrar a aula, a projeção permanece preta para não revelar a área de trabalho.

Se o monitor for desconectado, a projeção é ocultada. Depois de reconectar, clique em **Ativar projeção**. Com apenas um monitor, o gerenciamento e o site continuam disponíveis. A seleção de monitor vale durante a execução do app.

A projeção usa outra janela Flutter e imagens locais; o `assets/viewer.zip` continua sendo usado somente pelo site dos alunos.

## Rede

- O QR abre a raiz do IP, sem caminhos de sala ou códigos.
- Abra **Configurações → Rede** para selecionar Wi-Fi ou Ethernet, copiar o endereço da turma ou parar o compartilhamento. Use **Mostrar QR no painel** para abrir o convite durante a aula.
- A porta inicial é 8080; se estiver ocupada, o aplicativo tenta até 8089 e mostra a porta escolhida.
- O Firewall do Windows precisa permitir o aplicativo na rede utilizada. Wi-Fi de convidados pode bloquear a comunicação entre dispositivos.
- Quem entrar durante a apresentação recebe o slide atual. Após uma queda de conexão, o navegador tenta reconectar e recupera o estado mais recente.
- A contagem representa conexões de navegadores, não pessoas identificadas.

## Implementação passo a passo

1. **Estrutura:** MVVM com `config`, `core`, `domain`, `data` e `ui`; contratos de repositórios, `auto_injector`, `result_dart` e notifiers nativos.
2. **Importação:** seleção/arraste de arquivos, expansão de etapas PPTX, conversão local com LibreOffice, renderização PDF com PDFium, processamento de imagens, progresso e cancelamento. Uma falha preserva a apresentação anterior.
3. **Servidor local:** HTTP para o site e as imagens; WebSocket para o estado compartilhado. O servidor aceita espectadores somente para leitura.
4. **Interface:** preparação, painel ao vivo, miniaturas, próximo slide, tela preta, QR ampliado, seleção de rede e confirmação de encerramento.
5. **Visualizador:** Flutter Web responsivo, cache limitado de imagens, antecipação dos slides vizinhos, tela cheia e reconexão automática.
6. **Distribuição:** build web embutido em `assets/viewer.zip`, aplicativo Windows com LibreOffice, fontes privadas, PDFium e runtime C++ incluídos no pacote portátil.

Os arquivos [PLANO.md](PLANO.md), [design/UX.md](design/UX.md) e o [guia de marca do Apresentaqui](design-system/apresentaqui/README.md) registram as decisões de produto e design.

## Desenvolver e compilar

SDK fixado em `.fvmrc`: **Flutter 3.47.5**. No Windows, a compilação exige as ferramentas C++ do Visual Studio e o modo de desenvolvedor para os links dos plugins. Esses componentes são necessários na máquina de desenvolvimento, não para executar o pacote portátil.

```powershell
# Compila o visualizador, incorpora os recursos e gera o ZIP Windows.
.\scripts\build.ps1

# Também aceita um SDK em outro local.
.\scripts\build.ps1 -Flutter 'C:\caminho\flutter\bin\flutter.bat'
```

O script procura `flutter` no PATH e depois a versão do FVM no perfil do usuário. A compilação dos recursos web e a do Windows são sequenciais.

Para desenvolver o painel, compile primeiro o visualizador com `scripts/build.ps1 -WebOnly` e execute `flutter run -d windows`. Para atualizar o site embutido após alterar o visualizador, refaça o build web.

Ao alterar a inicialização ou a comunicação das janelas secundárias, encerre a sessão de depuração e inicie `flutter run -d windows` novamente. As janelas secundárias carregam o bundle do disco.

## Verificações

```powershell
flutter analyze
flutter test test/server_sync_test.dart
flutter test integration_test/app_flow_test.dart -d windows
flutter test test/projection_test.dart
.\scripts\verify_projection.ps1

# Verificação do visualizador real no Chrome instalado, sem janela visível.
npm ci --prefix scripts/browser
flutter test test/browser_smoke_test.dart

# Extrai o ZIP e verifica o executável com PATH restrito aos diretórios do Windows.
.\scripts\verify_portable.ps1
```

O teste do servidor cobre 30 conexões, entrada tardia, reconexão, tela preta, encerramento, portas ocupadas e rejeição de comandos enviados por espectadores. O teste Windows cobre PDF paisagem/retrato, imagens, cancelamento, preservação após erro, reordenação e os controles do apresentador.

O teste de navegador usa o build de produção e o servidor real. Ele bloqueia requisições externas, abre múltiplos espectadores, verifica tela cheia/reconexão e exporta capturas e relatório para `build/verification`. `CHROME_PATH` permite escolher outro executável Chrome; `PLAYWRIGHT_MODULE` permite usar outra instalação de Playwright.

Para diagnosticar uma instalação portátil sem abrir a interface:

```powershell
.\apresentaqui.exe --self-check 'C:\apresentacao.pdf' 'C:\resultado.json'
```

O diagnóstico importa o PDF, verifica HTTP/WebSocket e os recursos web locais, grava o relatório e termina. Ele não exige ferramentas de desenvolvimento no PATH.

O script `verify_projection.ps1` compila uma entrada de diagnóstico isolada e verifica janelas Windows e comunicação entre engines reais, simulando dois destinos no monitor físico disponível. Ele cobre tela cheia, sincronização, tela preta, minimização do gerenciamento, reconexão, erro de imagem e fechamento. Escalas diferentes e posicionamento em dois monitores físicos exigem uma conferência com o hardware conectado.

## Escopo desta versão

Uma apresentação ativa por computador, com PPTX, PDF ou imagens. No PPTX, o aplicativo preserva etapas compatíveis de aparecer, desaparecer, esmaecer e revelar parágrafos. Cada etapa mostra o estado final do clique. Transições entre slides são ignoradas durante a importação. O texto interno das páginas renderizadas ainda não tem leitura estruturada por leitor de tela. A interface identifica os slides por título e número.

A capacidade em sala depende do Wi-Fi, do computador e do tamanho dos slides. As verificações automatizadas locais não substituem um ensaio com os dispositivos da turma na rede do local.


## PPTX e pacote offline

O pacote inclui o LibreOffice 26.8.2.2 completo, Source Sans Pro e Raleway, com manifesto de URLs, versões e SHA-256 em `scripts/runtime-manifest.json`. Não é necessário instalar Office, LibreOffice, fontes ou ferramentas de desenvolvimento para apresentar. O runtime maior aumenta o tamanho do ZIP e o tempo de extração. Extraia todo o conteúdo, incluindo `runtime/libreoffice`, antes de executar.

O desenvolvimento prepara esse runtime com `scripts/prepare_runtime.ps1` (download apenas na preparação do build). O build Windows copia o runtime para junto do executável. A conversão usa um perfil temporário exclusivo e tem limite de cinco minutos. O arquivo original não é alterado. Após conversão, todos os espectadores recebem imagens locais, sem precisar de um leitor de PowerPoint.

O PPTX de regressão tem 18 slides e 27 estados. As nove etapas pertencem aos slides 2, 3, 15 e 16. Um clique repetido sem alteração visual continua existindo. Miniaturas mostram o estado final; escolher uma miniatura abre o estado inicial. Voltar no estado inicial retorna ao estado final do slide anterior. Tela preta mantém a posição, e iniciar redefine a apresentação para o primeiro slide.

```powershell
# Testes de parser, etapas, processo e projeção.
flutter test test/pptx_parser_test.dart test/presentation_steps_test.dart test/libreoffice_service_test.dart test/projection_test.dart test/server_sync_test.dart

# Testes Windows em uma cópia isolada, preservando o executável aberto no editor.
.\scripts\prepare_runtime.ps1
.\scripts\verify_windows.ps1

# Visualizador de produção, incluindo reconexão dentro do mesmo slide.
.\scripts\build.ps1 -WebOnly
flutter test test/browser_smoke_test.dart test/browser_steps_test.dart

# Pacote extraído: importa PDF e PPTX com PATH restrito ao Windows.
.\scripts\verify_portable.ps1
```

O diagnóstico `--self-check` também aceita PPTX. O relatório inclui slides, estados, etapas por slide e confirmação da posição recebida por uma entrada tardia. A compatibilidade visual do LibreOffice pode diferir do PowerPoint em outros arquivos; confira as miniaturas antes da aula. O app não promete reprodução de todos os efeitos do formato PPTX.

## Protocolo de sincronização

O HTTP `/api/presentation` e o WebSocket `/ws` enviam mensagens de estado com `protocolVersion: 1`. Mensagens de laser também carregam essa versão e continuam restritas aos clientes que solicitaram `laser=1`. O decodificador aceita mensagens sem `protocolVersion` como legado e rejeita versões desconhecidas; clientes antigos podem ignorar o campo adicional. `viewer-build.json` mantém sua própria versão de recursos web, independente da versão do protocolo de mensagens.

A mensagem de estado preserva as regras de visibilidade de navegação: somente etapas liberadas são anunciadas e servidas. Sua URL principal aponta para a etapa atual quando ela está disponível. A projeção local usa um protocolo privado separado.
