# Validação da versão inicial

## Correção 0.1.1 — escala de importação PDF

O renderizador recebia o tamanho do bitmap sem o tamanho total da página na mesma escala. Isso deixava o conteúdo pequeno/deslocado dentro de uma imagem maior. A importação agora informa `fullWidth` e `fullHeight` junto a `width` e `height`.

O teste Windows confere pixels perto da borda de páginas de teste completamente preenchidas, em paisagem e retrato. Essa verificação detecta espaço branco indevido mesmo quando as dimensões finais estão corretas. Também foi importado o documento real relatado pelo usuário, com a primeira página exportada para inspeção em `build/verification/pdf-regression-slide.png`.

## Critérios e evidências

| Requisito | Evidência |
| --- | --- |
| Importar PDF e imagens | `integration_test/app_flow_test.dart`: PDF real com páginas paisagem/retrato e reimportação das imagens resultantes |
| Cancelar e preservar dados após erro | Mesmo teste: cancelamento durante importação e PDF inválido com a apresentação anterior preservada |
| Preparar e reordenar slides | Mesmo teste: troca de posição das imagens e conteúdo confirmado |
| IP direto e QR sem sala/código | `PresenterViewModel` usa URL raiz da interface selecionada; integração confirma URL e tela de compartilhamento; navegador abre `/` diretamente |
| Avançar, voltar, selecionar e tela preta | Integração Windows percorre controles; teste do servidor confirma envio dos estados e teste de navegador confirma sua aplicação no visualizador |
| Entrada durante a apresentação | Testes do servidor e navegador abrem um novo espectador depois da troca de slide |
| Reconexão automática | O teste do navegador interrompe e reinicia o servidor na mesma porta e confirma todos os clientes no estado atual |
| Espectador sem controle | Teste envia um comando forjado pelo WebSocket e confirma que o estado do apresentador permanece inalterado |
| Portas ocupadas | Teste ocupa uma porta e confirma a escolha da próxima disponível |
| Encerramento | Integração confirma diálogo e estado final; navegador confirma a mensagem de encerramento |
| Visualizador sem dependência de internet | Teste bloqueia requisições externas e confirma ausência de CDN, falhas e erros de aplicação |
| Celular, desktop e paisagem | Capturas em 1440×960, 375×844, 1024×768 e 844×390; entrada e saída de tela cheia verificadas no Chrome |
| Executável portátil | `scripts/verify_portable.ps1` extrai o ZIP para outra pasta, executa com PATH limitado ao Windows e verifica PDFium, renderização, HTTP, WebSocket e CanvasKit local |
| Análise estática | `flutter analyze`: sem problemas encontrados |

## Comandos executados

```powershell
flutter analyze
flutter test test
flutter test integration_test/app_flow_test.dart -d windows
.\scripts\build.ps1
.\scripts\verify_portable.ps1
```

## Relatórios e capturas

- `build/verification/browser-report.json`: resultado dos navegadores e lista de verificações.
- `build/verification/portable-report.json`: caminho do executável extraído, recursos servidos, dimensões das páginas e SHA-256 do pacote verificado.
- `build/verification/viewer-desktop.png`, `viewer-mobile.png`, `viewer-landscape.png` e `viewer-black.png`: capturas do visualizador compilado.
- `dist/LocalPresenter-Windows-0.1.1.zip`: distribuição com aplicativo, viewer, PDFium, fonte e runtime C++.

## Alcance dos testes

Os testes de 30 conexões e múltiplos navegadores ocorreram no mesmo computador, por loopback. Eles verificam o comportamento do aplicativo e não medem a capacidade do Wi-Fi de uma sala. O uso em aula ainda exige que a rede permita comunicação entre os aparelhos e que o firewall permita o aplicativo.

O diagnóstico portátil verifica o pacote sem SDKs no PATH e fora da árvore de desenvolvimento. Não equivale a um ensaio em uma instalação limpa do Windows ou em outros modelos de computador.

O arquivo de design FigCraft é uma referência visual. Os testes automatizados confirmam os fluxos implementados; não representam uma auditoria completa de acessibilidade com leitores de tela nem a validação com aparelhos físicos dos alunos.

## Projeção em dois monitores — 6 de novembro de 2026

- `fvm flutter analyze`: sem problemas.
- `fvm flutter test test/projection_test.dart test/server_sync_test.dart`: 11 testes aprovados, incluindo atalhos, etapas de slides, revisão de estado, tela preta e preservação do site após falha/fechamento da projeção.
- `scripts/verify_projection.ps1`: aprovado com duas janelas Windows e engines reais, usando dois destinos simulados no único monitor físico disponível. Verificados tela cheia, estado inicial, troca de slide, tela preta, minimização do gerenciamento, desconexão/reconexão simuladas, fechamento/reabertura, erro de imagem e encerramento antes de liberar os arquivos.
- Compilação Windows de produção concluída com Flutter 3.47.5.
- Pacote entregue: `dist/LocalPresenter-Windows-0.2.0-dual-monitor.zip`. Integridade CRC dos 21.294 arquivos confirmada, incluindo o runtime completo; DLLs de `desktop_multi_window`, `window_manager` e `screen_retriever_windows` incluídas.
- O aplicativo e seus recursos foram extraídos separadamente e executados fora do projeto com PATH restrito ao Windows. O diagnóstico PDF confirmou duas páginas, HTTP, WebSocket e recursos web locais. O runtime LibreOffice permaneceu no ZIP e não foi extraído/executado nessa checagem de PDF.

Evidências: `build/verification/projection-report.json` e `build/verification/dual-monitor-portable-report.json`. O segundo relatório contém o SHA-256 do pacote.

A conferência com dois monitores físicos, escalas diferentes e coordenadas negativas permanece pendente: o sistema reportou somente um monitor. A inspeção visual pelo Controle do Computador foi interrompida pela tecla Esc. A execução adicional de `integration_test/app_flow_test.dart` não concluiu nesta sessão e ficou inconclusiva; ela não é contabilizada entre os testes aprovados acima.

## Versão 0.2.0 — PPTX com etapas

Validação em 6 de novembro de 2026, Flutter 3.47.5 no Windows:

- `flutter analyze`: sem problemas.
- `flutter test`: 29 testes aprovados, incluindo parser, preservação após falha, cancelamento, encerramento da árvore do conversor, navegação, interface, projeção e servidor.
- `integration_test/pptx_flow_test.dart`: o PPTX real produziu 18 slides lógicos e 27 PNGs de 1920 × 1080. A sequência de estados foi `[1,4,3,1,1,1,1,1,1,1,1,1,1,1,3,3,1,1]`, incluindo o clique repetido sem alteração visual.
- A prova do conversor gerou um PDF de 27 páginas. Os estados foram renderizados e inspecionados visualmente, incluindo aparecer/desaparecer e os grupos dos slides 15 e 16. Source Sans Pro e Raleway constam nas fontes incorporadas do PDF.
- `integration_test/app_flow_test.dart`: regressão Windows de PDF paisagem/retrato, imagens, cancelamento, reordenação, compartilhamento e controles aprovada em uma cópia isolada.
- `browser_smoke_test.dart` e `browser_steps_test.dart`: Chrome 156, visualizador de produção, desktop e celular, etapas no mesmo slide, retorno, entrada tardia, reconexão, tela preta e tela cheia. Nenhuma requisição externa ou erro de aplicação no navegador.
- A interface mantém 18 miniaturas no arquivo real. A imagem renderizada e o estado de projeção usam a etapa atual, enquanto as miniaturas usam o último estado.
- O original fornecido permanece intacto. A fixture de regressão tem o mesmo SHA-256: `cf85b1d81a962bc5c3a3b5d4c2ceb533c5918f8a1edb2ba8db47114b4aee9c96`.

As evidências locais ficam em `build/verification/pptx-conversion`, `build/verification/windows/pptx` e nos relatórios `browser-report.json` e `browser-steps-report.json`. Os resultados automatizados de rede representam testes locais; não medem a capacidade do Wi-Fi de uma sala.

### Pacote portátil final

`dist/LocalPresenter-Windows-0.2.0.zip`: 586.876.938 bytes, com 19.661 arquivos. O inventário confirmou o conversor LibreOffice 26.8.2.2, as licenças, todos os checksums das fontes privadas e a igualdade dos binários principais com a compilação de produção.

O pacote foi extraído e executado com diretório de trabalho temporário e PATH restrito aos diretórios do Windows. Os dois diagnósticos foram aprovados: PDF com 2 slides/2 estados e PPTX com 18 slides/27 estados. Uma conexão tardia recebeu a etapa 1 do slide animado. Os relatórios são `build/verification/portable-pdf-report.json` e `build/verification/portable-pptx-report.json`; ambos registram o checksum deste ZIP.

SHA-256 do pacote: `ad1a0d00ea7c48fee9fbd0c71f3d2fccc14a6dec369706c194611dd34974357a`.

A criação do ZIP e a cópia paralela do runtime ficam em `scripts/package_windows.ps1`, chamado pelo build. A verificação portátil usa subpastas por pacote para manter evidências de distribuições diferentes separadas.
