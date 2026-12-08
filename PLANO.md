# Local Presenter — plano do aplicativo

## Objetivo

Apresentar slides em vários dispositivos da mesma rede local. O computador do apresentador hospeda o site e controla a apresentação. Alunos e espectadores escaneiam um QR Code ou digitam o endereço exibido para acompanhar os slides no navegador.

Endereço de exemplo: `http://192.168.1.20:8080/`.

O endereço público abre diretamente a apresentação: sem conta, código de entrada ou seleção de sala. Cada instância do aplicativo mantém uma apresentação ativa.

## Decisões iniciais

- Apresentador: Flutter Desktop para Windows na primeira versão.
- Espectadores: Flutter Web responsivo, acessível em computadores, celulares e tablets.
- Hospedagem: servidor Dart embutido no aplicativo do apresentador.
- Rede: Wi-Fi ou Ethernet com comunicação entre os dispositivos. Internet dispensável durante o uso.
- Conteúdo inicial: PDF e sequência de imagens PNG/JPEG.
- Controle: somente no aplicativo do apresentador. Navegadores recebem o estado da apresentação.
- Preparação dos slides: o usuário pode criar no PowerPoint ou Google Slides e exportar para PDF.
- Evoluções possíveis: importação PPTX com conversão, apresentações com vídeo, anotações e controle remoto autenticado. Editor de slides completo e reprodução de animações de PPTX exigem etapas próprias.

## Experiência do apresentador

1. Abrir o aplicativo e importar um PDF ou selecionar imagens.
2. Conferir a ordem dos slides e a prévia do conteúdo.
3. Clicar em **Iniciar compartilhamento**.
4. Ver o endereço local, QR Code e quantidade de conexões ativas.
5. Exibir o QR em tamanho grande para a turma escanear.
6. Avançar, voltar ou escolher um slide pela lista de miniaturas.
7. Ativar tela preta ou retornar à apresentação quando necessário.
8. Encerrar a apresentação, mantendo o site com uma mensagem de encerramento até parar o compartilhamento ou fechar o app.

Se houver mais de uma placa de rede, o aplicativo sugere um endereço e permite escolher outro. O QR sempre corresponde ao endereço efetivamente anunciado.

## Experiência do espectador

1. Conectar-se à rede utilizada pelo apresentador.
2. Escanear o QR com a câmera do celular ou abrir o endereço manualmente.
3. Receber o slide atual, mesmo entrando no meio da apresentação.
4. Acompanhar as mudanças automaticamente.
5. Solicitar tela cheia por um botão, quando o navegador permitir.

A interface adapta o slide à área disponível, preservando a proporção. Uma mudança de orientação ajusta a visualização. Enquanto reconecta, mantém o último slide carregado com a indicação **Reconectando…**; ao retornar, busca o estado atual.

## Telas

| Tela | Conteúdo e ações |
| --- | --- |
| Preparação | Importação, miniaturas, ordenação das imagens e andamento do processamento |
| Apresentador | Slide atual, prévia do próximo, miniaturas, anterior/próximo, tela preta e conexões ativas |
| Compartilhamento | QR grande, endereço para copiar, seleção de rede e estado do servidor |
| Espectador — `/` | Slide em destaque, indicador discreto de conexão e botão de tela cheia |
| Estados da apresentação | Aguardando início, carregando, reconectando, encerrada e erro recuperável |

As telas de controle pertencem ao app desktop. A raiz do site é sempre a experiência do espectador.

## Arquitetura técnica

```mermaid
flowchart LR
    P[Apresentador · Flutter Windows] --> R[Estado da apresentação]
    R --> S[Servidor Dart embutido]
    S -->|HTTP: site e imagens| V[Espectadores · Flutter Web]
    S -->|WebSocket: estado atual| V
```

O app desktop inicia o servidor HTTP/WebSocket e serve o build de produção do visualizador web junto com as imagens dos slides. O Flutter Web é o cliente; o servidor roda no processo desktop.

O servidor escuta as interfaces locais necessárias e anuncia um IP acessível, como `192.168.1.20`. `localhost` e `0.0.0.0` não são endereços adequados para imprimir no QR dos alunos.

Todos os arquivos necessários ao visualizador, incluindo fontes e recursos do renderer web, devem acompanhar a instalação e ser servidos localmente. O empacotamento precisa evitar dependências de CDN em tempo de execução.

### Distribuição do conteúdo

- O apresentador importa o PDF e renderiza suas páginas em imagens no computador.
- A preparação gera miniaturas e imagens de exibição com resolução e compressão controladas.
- O processamento usa fila e concorrência limitada para preservar memória e responsividade.
- O servidor disponibiliza o manifesto da apresentação e as imagens por HTTP.
- O navegador carrega o slide atual primeiro e antecipa o próximo e o anterior, mantendo um cache limitado.
- As trocas enviam mensagens pequenas de estado por WebSocket. As imagens são obtidas separadamente por HTTP.
- URLs de imagens incluem a versão do conteúdo para evitar mostrar um slide antigo após trocar de arquivo.
- A primeira versão libera a apresentação após concluir a preparação das imagens de exibição; PDFs extensos mostram progresso e permitem cancelar.

Esse fluxo oferece a mesma imagem de slide em todos os dispositivos e evita exigir um leitor de PDF em cada navegador.

### Estado e sincronização

O estado pertence ao computador do apresentador. Contém identidade interna da execução, versão da apresentação, índice do slide, modo de exibição, status e revisão crescente.

A identidade interna serve para reconexão e cache; não aparece como código de acesso ou trecho obrigatório do endereço.

- Abertura ou reconexão: enviar uma fotografia completa do estado atual.
- Avançar, voltar, selecionar slide, tela preta ou encerrar: atualizar o estado e transmitir nova revisão.
- Cliente: aplicar apenas estados atuais; descartar revisões antigas da mesma execução.
- Nova execução do servidor ou troca de arquivo: renovar a identidade/versão e invalidar os dados incompatíveis.
- Queda de conexão: tentar novamente com intervalos progressivos e limite de espera entre tentativas.
- Mudanças rápidas: o cliente prioriza o estado mais recente e não exibe uma imagem atrasada que terminou de carregar depois.
- Heartbeat e timeout: remover conexões inativas da contagem.
- Mensagens dos espectadores servem apenas ao protocolo de conexão; não podem alterar o slide.

### Rotas de infraestrutura propostas

| Rota | Finalidade |
| --- | --- |
| `/` | Abrir o visualizador imediatamente |
| `/assets/...` | Arquivos do build web |
| `/api/presentation` | Manifesto do conteúdo ativo |
| `/slides/<versao>/<arquivo>` | Imagens preparadas para exibição |
| `/ws` | Conexão de atualização do estado |
| `/health` | Diagnóstico de disponibilidade |

São detalhes internos; o espectador utiliza apenas o endereço raiz. Os handlers de arquivo expõem somente os recursos preparados da apresentação, sem permitir navegar pelo disco do computador.

## Organização Flutter

MVVM com camadas `config`, `core`, `domain`, `data` e `ui`, seguindo a preferência de arquitetura do projeto.

```text
lib/
  main.dart                     # entrada desktop do apresentador
  main_viewer.dart              # entrada web do espectador
  config/
    presenter_dependencies.dart
    viewer_dependencies.dart
  core/
    exceptions/
    ui/
  domain/
    entities/                   # Presentation, Slide, PresentationState
  data/
    repositories/
      presentation/             # contrato + implementação
      sharing/                  # contrato + implementação
      viewer/                   # contrato + implementação
    services/
      import/                   # seleção, PDF e processamento de imagens
      storage/                  # arquivos e preferências locais
      server/                   # HTTP, WebSocket e recursos empacotados
      network/                  # interfaces e endereço anunciado
      viewer/                   # HTTP e WebSocket do navegador
  ui/
    preparation/
    presenter/
    sharing/
    viewer/
    widgets/
```

Cada tela tem sua View, um ViewModel e componentes em `widgets/`. Views dependem de ViewModels; ViewModels recebem contratos de repositórios pelo construtor. O estado compartilhado fica nos repositórios.

Estado de tela com `ChangeNotifier`/`ValueNotifier`, injeção com `auto_injector`, resultados com `result_dart` e navegação com Routefly quando necessária. Dependências exclusivas do desktop ficam fora do grafo de imports do ponto de entrada web.

Os arquivos da apresentação e o cache ficam no diretório de dados do aplicativo. Metadados simples podem ser armazenados em JSON e preferências pequenas em armazenamento de preferências; a primeira versão não exige banco estruturado.

### Dependências a avaliar

| Necessidade | Proposta |
| --- | --- |
| HTTP e WebSocket no host | `dart:io`, encapsulado em serviço |
| Seleção de arquivos | `file_selector` |
| Leitura e renderização PDF | `pdfrx`, validando compatibilidade com o SDK e distribuição Windows |
| QR Code | `qr_flutter` |
| Estado e DI | Notifiers nativos e `auto_injector` |
| Resultado de operações | `result_dart` |

Fixar versões somente na implementação, após verificar SDK, licenças e requisitos de empacotamento. A prova inicial precisa demonstrar a renderização de uma página em imagem e a execução do visualizador sem internet.

## Rede e comportamento operacional

- Porta inicial: `8080`. Se estiver ocupada, selecionar outra e atualizar o endereço e QR.
- QR com URL completa, incluindo protocolo e porta, sem caminhos de sala ou códigos.
- Mudança de IP: identificar a alteração e avisar o apresentador para mostrar o novo QR. Conexões existentes podem exigir reabertura pelo endereço novo.
- Endereço estável entre aulas: pode ser obtido com reserva DHCP no roteador, quando desejado.
- Rede com isolamento entre clientes exige ajuste do Wi-Fi ou uso de outra rede.
- No Windows, o app precisa aceitar conexões de entrada na rede utilizada. O fluxo de distribuição deve contemplar a liberação no firewall.
- Qualquer pessoa com acesso à rede e ao endereço pode visualizar a apresentação enquanto o compartilhamento estiver ativo.
- O apresentador mantém o computador ligado e o app aberto durante a aula.
- A contagem representa conexões de navegadores, não pessoas identificadas.

## Etapas de implementação

### 1. Prova do fluxo na rede

Criar host desktop com servidor e uma página visualizadora Flutter Web. Exibir slides de exemplo, gerar QR e propagar mudanças para dois aparelhos reais. Verificar que o visualizador carrega todos os recursos com a internet desligada.

Entrega verificável: escanear o QR, abrir a raiz do IP e observar os slides mudarem nos dispositivos.

### 2. Importação e preparação

Adicionar PDF e imagens, processamento com progresso/cancelamento, miniaturas, ordem das imagens e cache em disco. Validar PDFs com diferentes proporções, fontes e tamanhos, incluindo arquivos inválidos ou protegidos.

Entrega verificável: abrir uma apresentação exportada do PowerPoint/Google Slides e exibir suas páginas corretamente.

### 3. Experiência da aula

Implementar painel do apresentador, teclado, salto para slide, tela preta, QR ampliado, endereço copiável, contador de conexões e estados de início/encerramento.

Entrega verificável: conduzir a apresentação inteira pelo app desktop, com os espectadores acompanhando automaticamente.

### 4. Reconexão e carga

Tratar entradas tardias, quedas de Wi-Fi, atualização da página, troca de arquivo e avanço rápido. Medir tempo de carregamento, atraso de troca e consumo de memória/rede.

Meta inicial de ensaio: 30 conexões simultâneas em um ambiente documentado, combinando clientes automatizados e aparelhos reais. Avaliar depois com a quantidade esperada para a turma. Capacidade depende de hardware, tamanho das imagens e Wi-Fi.

Meta proposta para troca com imagem já carregada: percentil 95 abaixo de 500 ms na rede de teste. Medir carregamento inicial e cache frio separadamente; essas metas precisam ser confirmadas pelo protótipo.

### 5. Distribuição Windows

Automatizar a compilação do visualizador web, incorporá-lo à distribuição desktop e gerar um pacote que inclua o runtime necessário, motor PDF e recursos locais. Validar em um computador Windows sem Flutter instalado.

Entrega verificável: instalar ou extrair o pacote, importar um PDF, compartilhar e abrir pelo QR em outro aparelho.

## Critérios de conclusão da primeira versão

- O QR abre diretamente a raiz do endereço do apresentador.
- O espectador entra sem cadastro, senha ou código.
- PDF e imagens podem ser apresentados pelo app.
- A aparência e proporção dos slides são preservadas nos dispositivos.
- Quem entra durante a aula recebe o slide atual.
- Avançar, voltar, selecionar slide e tela preta refletem nos espectadores conectados.
- Após reconectar, o cliente converge para o estado atual sem reproduzir comandos antigos.
- Troca de arquivo não reutiliza imagens de uma apresentação anterior.
- A apresentação funciona na rede local com a internet desligada.
- O aplicativo informa claramente indisponibilidade de rede, falha de importação e porta ocupada.
- O pacote funciona em Windows sem ferramentas de desenvolvimento instaladas.

## Referências técnicas consultadas

- [Flutter Desktop](https://docs.flutter.dev/platform-integration/desktop)
- [Flutter Web](https://docs.flutter.dev/platform-integration/web)
- [HttpServer do Dart](https://api.dart.dev/dart-io/HttpServer-class.html)
- [WebSocket do Dart](https://api.dart.dev/dart-io/WebSocket-class.html)
- [file_selector](https://pub.dev/packages/file_selector)
- [pdfrx](https://pub.dev/packages/pdfrx)
- [qr_flutter](https://pub.dev/packages/qr_flutter)
