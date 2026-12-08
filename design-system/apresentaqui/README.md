# Apresentaqui

*Apresente no computador. A turma acompanha pelo navegador.*

O Apresentaqui compartilha os slides ao vivo na rede local. O professor conduz a apresentação pelo computador. A turma entra pelo QR Code ou pelo endereço exibido. A identidade atende aulas, treinamentos e palestras presenciais.

## Como reconhecer a marca

O símbolo combina uma moldura aberta no canto superior esquerdo com um slide sólido à frente, deslocado para baixo e para a direita. O primeiro plano representa a apresentação que chega à tela do público. O espaço entre as duas formas mantém cada plano reconhecível em uma cor só. Em materiais de divulgação, o mesmo deslocamento pode aparecer em tamanhos maiores como uma sequência de quadros com um slide em destaque.

Use **Apresentaqui** em uma palavra, com inicial maiúscula. Painel do professor, projeção e visualizador são superfícies do mesmo produto e usam a mesma assinatura. O nome acompanha o símbolo no cabeçalho, no convite e na apresentação da marca. O símbolo sozinho identifica o aplicativo no Windows e a aba do navegador.

Use a assinatura completa a partir de 112 px de largura. Reserve ao redor dela pelo menos o equivalente a um quarto da altura do símbolo exportado. A partir de 32 px, use o símbolo principal. Entre 16 e 24 px, use o desenho compacto, com abertura ampliada e cantos mais firmes. Use fundo uniforme e escolha a assinatura clara, escura ou monocromática conforme a superfície.

## Cor e tipografia

| Cor | Valor | Aplicação |
| --- | --- | --- |
| Índigo | `#4438CF` | Símbolo em fundo claro e ações principais do professor com texto branco |
| Ciano | `#57F1F4` | Símbolo, foco e ações principais em fundo escuro, com texto escuro nos botões |
| Escuro | `#0D1229` | Fundo do convite no telão e do visualizador |
| Claro | `#F4F5FF` | Fundo do painel do professor |
| Branco | `#FFFFFF` | Painéis claros, texto em fundo escuro e base do QR Code |
| Texto principal | `#1B203B` | Texto em fundo claro |
| Texto secundário claro | `#525B7B` | Metadados e instruções no painel |
| Texto secundário escuro | `#AEBADD` | Metadados e instruções na projeção e no visualizador |

**Índigo e ciano** é o tema padrão. O painel do professor oferece outras sete paletas no seletor **Tema visual**, em **Configurações → Aparência**. Os temas compartilham a mesma geometria, tipografia e hierarquia. Estados como **Ao vivo**, **Em revisão** e **Reconectando** têm rótulo visível junto ao indicador. [Primeiras paletas exploradas](exploracao-de-cores.md) · [Paletas tecnológicas](paletas-tecnologicas.md)

A família **Inter** do projeto atende tanto a interface quanto a marca. A assinatura usa peso 700 com espaçamento mais fechado. Títulos usam 700, controles usam 600–650 e texto corrente usa 400. A assinatura em SVG contém letras em curvas. A fonte usada nas prévias é a Inter já licenciada no projeto. [Licença da Inter](../../assets/fonts/OFL.txt)

## Aplicações

| Superfície | Decisão visual | Prévia |
| --- | --- | --- |
| Divulgação | Assinatura em destaque sobre fundo escuro e sequência ampliada das molduras deslocadas | [Prancha de identidade](identidade-visual.png) |
| Painel do professor | Assinatura compacta na barra superior. Índigo nas ações. O slide ocupa o centro | [Painel](painel-professor.png) |
| Convite no telão | QR em preto e branco com margem de pelo menos quatro módulos, instruções grandes e endereço legível para acesso manual | [Convite](convite-telao.png) |
| Navegador da turma | Marca e estado no cabeçalho. Fundo escuro ao redor do slide e ação em ciano | [Celular](navegador-turma.png) |

O QR da prévia codifica `http://192.168.1.20:8080/`, um endereço de demonstração. Na projeção em aula, use o QR gerado a partir do endereço ativo do apresentador.

## Arquivos da marca

- [Assinatura para fundo claro](logo-claro.svg) · [fundo escuro](logo-escuro.svg) · [uma tinta](logo-mono.svg)
- [Símbolo](simbolo.svg) · [símbolo compacto](simbolo-compacto.svg)
- [Ícone Windows](apresentaqui.ico) · [favicon PNG](favicon.png)

## Verificação

- A inspeção da primeira prancha revelou uma hierarquia tipográfica fraca. A exportação final define explicitamente os dois eixos da Inter, o que recuperou a diferença de peso entre título, assinatura e texto corrente.
- O desenho compacto amplia o espaço entre as formas e reforça o contorno para as versões de 16, 20 e 24 px. O ICO inclui dez tamanhos, de 16 a 256 px, conferidos no arquivo exportado. A prancha mostra o ícone em escala real e a versão de uma tinta. Os SVGs foram renderizados no Chrome em fundos claro e escuro, com leitura conferida a 112 px para a assinatura e a 16 px para o símbolo compacto.
- Texto branco sobre índigo tem contraste de **7,74:1**, ciano sobre escuro de **13,47:1** e texto secundário sobre claro de **6,16:1**. Os pares de texto e controle verificados atingiram pelo menos 4,5:1.
- O QR foi decodificado no PNG exportado. As três aplicações são prévias estáticas. A leitura à distância no projetor depende da montagem da sala e requer verificação no local.

O [gerador](render_brand.py) recria os arquivos a partir da Inter do projeto com Pillow, fontTools, qrcode e zxing-cpp.

O estudo do GitHub ajudou a definir quando a assinatura completa e o símbolo isolado entram em uso. O IBM Design Language orientou a continuidade entre aplicações por meio de cor, tipografia e composição. O estudo da identidade do Google serviu de referência para o desenho adaptado aos tamanhos pequenos. [GitHub Brand Toolkit](https://brand.github.com/foundations/logo) · [IBM Design Language](https://www.ibm.com/design/language/) · [Google Design](https://design.google/library/evolving-google-identity)
