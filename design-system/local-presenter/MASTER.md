# Local Presenter — sistema visual v1

## Direção

Ferramenta de apresentação com composição sóbria, fundo claro e hierarquia funcional. Verde escuro identifica as ações principais; lime serve de acento nas superfícies escuras. A experiência do espectador usa fundo escuro para dar destaque ao slide.

As buscas locais da skill UI/UX retornaram sugestões de estilo minimalista/flat aplicáveis ao produto, mas padrões de landing page inadequados a esta tarefa. O layout foi desenhado especificamente para o fluxo do apresentador e dos alunos.

## Tokens de cor

| Token | Valor | Uso |
| --- | --- | --- |
| canvas | `#F6F7F3` | Fundo desktop |
| surface | `#FFFFFF` | Painéis e áreas de conteúdo |
| text.primary | `#1E3029` | Texto principal |
| text.secondary | `#5F7068` | Texto secundário |
| border | `#DDE4DE` | Separadores decorativos e bordas de superfícies |
| action.primary | `#245C43` | Botões principais e seleção |
| accent | `#D9EDAB` | Ações e detalhes sobre fundo escuro |
| selected.surface | `#EAF1E7` | Seleção leve e badges |
| viewer.canvas | `#111D18` | Fundo do espectador |
| viewer.secondary | `#B4C4BA` | Texto secundário no visualizador |
| warning.text | `#85541C` | Avisos no tema claro |
| warning.surface | `#FFF0D7` | Fundo de aviso |
| danger.text | `#A73D32` | Ação de encerramento |
| danger.surface | `#FBECE8` | Fundo da ação de encerramento |

Bordas claras não devem ser usadas como único indicador de controle ou foco. Campos que dependam da borda para identificação precisam de contorno com contraste próprio.

## Tipografia

Inter Regular e SemiBold. O arquivo FigCraft usa as fontes disponíveis no seu renderer; a implementação Flutter deve empacotar uma versão licenciada da família para uso offline.

| Papel | Tamanho / entrelinha |
| --- | --- |
| Título de projeção | 60 / 72 |
| Título de tela | 30–32 / 36–38 |
| Título de seção | 19–21 / 24–26 |
| Corpo | 16 / 22 |
| Controle | 14–15 / 20–21 |
| Metadados | 12 / 17 |

Os textos internos dos slides de demonstração escalam com o documento. Eles não substituem a escala tipográfica da interface.

## Geometria

- Espaçamentos: 4, 8, 12, 16, 24, 32 e 48.
- Botão: altura 48, raio 12, texto SemiBold, ícone 24 com espaço de 8.
- Superfícies: raio 12–20 conforme o tamanho.
- Desktop: cabeçalho 80, trilho lateral 220 e espaçamento principal 24–32.
- Celular: margem 20; conteúdo fluido com proporção preservada.
- Ícones: desenho linear coerente, traço aproximado de 1,7 px em 24 px.

## Estados de controles

- Primário: verde / branco. Hover escurece suavemente; pressionado reduz luminosidade sem mudar a geometria.
- Secundário: branco / texto escuro, com fundo verde muito claro no hover.
- Foco: contorno de 2 px, separado por 2 px; usar lime no tema escuro.
- Desabilitado: cor neutra, sem ação, com semântica de desabilitado. Não usar apenas opacidade para indicar estado.
- Destrutivo: fundo vermelho claro com texto vermelho escuro e confirmação quando afeta a turma.
- Estado de conexão: badge com indicador e rótulo; erros de conexão preservam o último conteúdo.

## Componentes no FigCraft

Quatro componentes-base editáveis na tela do sistema visual: ação primária, secundária, destrutiva e seletor com foco. Variáveis e estilos de cor estão armazenados no documento. Os estados de tela reutilizam os mesmos parâmetros pelo gerador de comandos; ainda não constituem uma biblioteca Flutter.
