# Local Presenter — UI/UX em FigCraft

Design criado com **FigCraft 0.15.0**, pela API oficial de comandos, e exportado pelo renderer do próprio aplicativo.

## Entregas

- [Arquivo editável](local-presenter.figcraft): telas, camadas vetoriais, texto editável, variáveis de cor, estilos, quatro componentes e interações de protótipo.
- [Visão geral](overview.png).
- [Painel do apresentador](previews/03%20%C2%B7%20Apresentador%20ao%20vivo.png).
- [QR para a turma](previews/04%20%C2%B7%20QR%20para%20a%20turma.png).
- [Aluno no celular](previews/06%20%C2%B7%20Aluno%20no%20celular.png).
- [Especificação de UX](UX.md).
- [Sistema visual](../design-system/local-presenter/MASTER.md).

Os 17 frames estão exportados individualmente em `previews/`. O conteúdo dos slides, a contagem de conexões e o IP são exemplos de design. O QR contém exatamente `http://192.168.1.20:8080/`; não representa um servidor iniciado nesta tarefa.

## Abrir e navegar

A versão portátil está em `C:\Users\alexl\.codex\tools\figcraft\0.15.0\figcraft-0.15.0-windows-x64-portable\figcraft.exe`.

Abra o FigCraft e use **File → Open** para abrir `local-presenter.figcraft` desta pasta. No painel Prototype, escolha o fluxo **Apresentador / Preparar e compartilhar** ou **Aluno / Acompanhar a aula** e inicie a apresentação do protótipo.

Fluxo principal: escolher arquivo → preparar slides → iniciar compartilhamento → QR → voltar à apresentação. Há navegação entre os quatro slides de exemplo, tela preta, diálogo de encerramento e exemplos de tela cheia e reconexão do aluno.

O protótipo demonstra transições entre telas prontas. Importação de arquivos, clipboard, rede, sincronização e responsividade em execução pertencem à implementação Flutter. A tela mostra um exemplo de apresentação de 12 slides; os quatro primeiros têm estados navegáveis no protótipo.

## Reprodução

`build_design.py` gera `figcraft-commands.json`. O script de comandos pode ser executado com o CLI para reconstruir o arquivo editável:

```powershell
$figCli = 'C:\Users\alexl\.codex\tools\figcraft\0.15.0\figcraft-0.15.0-windows-x64-portable\figcraft-cli.exe'
python .\build_design.py
& $figCli run .\figcraft-commands.json --out .\local-presenter.figcraft
& $figCli export .\local-presenter.figcraft -o .\previews --scale 1
```

O gerador usa `qrcode`, instalado somente na pasta auxiliar de ferramentas do Codex. O aplicativo Flutter não recebeu dependências nesta etapa.

## Revisão realizada

- Renderização dos 17 frames pelo FigCraft.
- Inspeção visual das telas principais de desktop e celular, sistema visual e confirmação de encerramento.
- Correção de sobreposição nas legendas dos slides e centralização do QR com margem livre.
- Reabertura do arquivo pelo CLI sem avisos ou fontes ausentes.
- Decodificação do QR exportado e cálculo dos contrastes principais registrados em `validation.json`.

Referências: [FigCraft](https://github.com/storytold/figcraft), [API de comandos e CLI](https://github.com/storytold/figcraft/blob/main/docs/cli.md).
