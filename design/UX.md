# Especificação de UX — Local Presenter

## Princípio do produto

O apresentador controla a aula no computador. O aluno abre diretamente o IP pelo QR e acompanha o conteúdo. O site tem uma apresentação ativa por computador, sem login, sala ou código de entrada.

## Fluxos e decisões

| Contexto | Ação | Resultado esperado na implementação |
| --- | --- | --- |
| Sem arquivo | Escolher arquivo ou arrastar | Abrir PDF ou imagens e mostrar progresso da preparação |
| Preparando conteúdo | Cancelar | Interromper processamento e retornar ao estado anterior válido |
| Erro de importação | Tentar outro arquivo | Manter o erro perto do seletor e preservar a apresentação anterior, se houver |
| Slides preparados | Iniciar compartilhamento | Iniciar servidor e mostrar QR com o IP/porta efetivos |
| Compartilhando | Mostrar QR | Abrir tela ampliada para projetar à turma |
| Apresentador | Anterior / próximo / miniatura | Mudar o estado compartilhado para todos |
| Apresentador | Tela preta | Exibir preto aos espectadores e indicar explicitamente esse estado no painel |
| Apresentador | Encerrar | Abrir confirmação antes de interromper o acompanhamento |
| Confirmação | Continuar aula | Fechar diálogo e devolver foco ao botão de encerramento |
| Confirmação | Encerrar apresentação | Mostrar encerramento tanto no painel quanto nos espectadores |
| Aluno entra durante a aula | Abrir endereço raiz | Receber imediatamente o slide atual |
| Aluno sem conexão | Reconectar | Manter último slide com indicação de desatualização; recuperar o estado atual ao retornar |
| Aluno antes do início | Aguardar | Mostrar mensagem de espera; entrar no primeiro slide automaticamente |
| Aluno | Tela cheia | Solicitar modo fullscreen após gesto do usuário; permitir sair pelo controle e recursos do navegador |

## Telas e hierarquia

### Preparação

O arquivo é a ação principal. A sequência preparar → compartilhar → apresentar fica visível sem exigir onboarding. Os formatos aceitos aparecem junto ao seletor. O progresso de importação deve substituir o conteúdo da área de arquivo, mantendo Cancelar acessível.

Após a importação, as miniaturas confirmam visualmente o documento. A ação principal fica no rodapé fixo, sem cobrir a última linha de slides. Para imagens, reordenação deve oferecer alternativa por botões ou teclado ao arraste.

### Apresentador

O slide atual ocupa o centro. A coluna esquerda permite selecionar slides; a direita mostra próximo slide, conexões e compartilhamento. Anterior e Próximo ficam em posições previsíveis abaixo do conteúdo. Tela preta permanece no centro dos controles para evitar confusão com Encerrar.

O contador representa conexões de navegadores. Nome de arquivo, índice do slide e IP devem admitir comprimentos variáveis, com quebra ou truncamento acompanhado de acesso ao valor completo.

Atalhos planejados: setas para navegação, B para tela preta, Q para QR. A implementação deve ignorá-los durante edição de texto e respeitar os atalhos do sistema. Os atalhos B/Q estão demonstrados em parte dos estados do protótipo; a execução completa será implementada no Flutter.

### Compartilhamento

QR grande, com fundo branco e margem livre de pelo menos quatro módulos. Mostrar sempre o endereço completo e copiável, incluindo protocolo e porta. O site usa a raiz do endereço do apresentador.

O IP mostrado no design é um exemplo. Na implementação, ele vem da interface de rede selecionada. Redes múltiplas exigem seleção com rótulos compreensíveis, como Wi-Fi e Ethernet; esse ajuste pode ficar no painel de compartilhamento/configurações.

### Espectador

O conteúdo é preservado sem corte e sem navegação independente na primeira versão. Os controles ficam discretos e nunca cobrem o slide. No celular em retrato, o slide mantém sua proporção; em paisagem/tela cheia, recebe o máximo de espaço disponível.

A tela de reconexão identifica que o conteúdo é o último recebido, preservando sua utilidade sem apresentá-lo como atualizado. O aluno pode tentar novamente manualmente enquanto a reconexão automática segue em andamento.

## Comportamento adaptativo a implementar

- Desktop apresentador: referência 1440 × 960; abaixo de 1280, recolher a coluna do próximo slide e transformar detalhes de compartilhamento em painel sob demanda.
- Largura próxima de 1024: usar trilho de miniaturas recolhível para preservar o tamanho do slide e controles principais.
- Espectador desktop/tablet: conteúdo centralizado, largura fluida, proporção original.
- Espectador celular: referência 390 × 844; validar também 375 px, texto ampliado e barras móveis do navegador.
- Celular em paisagem: priorizar slide; controles aparecem por gesto e continuam acessíveis por teclado/leitor de tela.
- Usar SafeArea no app e insets equivalentes no visualizador para controles próximos às bordas.

Os frames são referências visuais estáticas; a distribuição adaptativa precisa ser exercitada no Flutter e nos navegadores de destino.

## Acessibilidade e estados

- Botões com altura de 48 px e alvo mínimo de 48 × 48 para ícones interativos, mesmo quando o desenho do ícone tem 24 px.
- Foco visível com anel verde e separação da borda do componente. No fundo escuro, usar lime.
- A ordem de foco segue a leitura visual. Diálogos capturam foco e permitem Escape para cancelar.
- Cor sempre acompanhada de texto: Ao vivo, Reconectando, Apresentação pronta e Tela preta ativa.
- Texto de status deve ser anunciado sem interromper a leitura; mudanças de slide podem anunciar número e título, conforme preferência.
- Ícones decorativos ao lado de texto ficam fora da árvore semântica; ícones isolados recebem nomes acessíveis.
- Slide renderizado como imagem deve ter descrição com título/índice. Acesso ao texto completo extraído do documento é uma evolução necessária para acessibilidade de conteúdo, além da interface.
- Transições discretas de 160–200 ms; respeitar redução de movimento, usando mudanças imediatas.
- Estados de hover, pressionado, foco e desabilitado devem usar tokens próprios. A captura de um protótipo não verifica acessibilidade semântica do app final.

## Validação para a implementação

Validar leitura do QR a diferentes distâncias, entrada tardia, queda de Wi-Fi, avanço rápido, trocar documento e encerrar com alunos conectados. Confirmar também foco do diálogo, navegação por teclado, 375 px, paisagem, texto ampliado, leitor de tela e redução de movimento.
