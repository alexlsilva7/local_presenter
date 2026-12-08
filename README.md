<div align="center">
  <h1>
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="design-system/apresentaqui/logo-escuro.svg">
      <img src="design-system/apresentaqui/logo-claro.svg" alt="Apresentaqui" width="340">
    </picture>
  </h1>

  <p><strong>Apresente no computador. A turma acompanha pelo navegador.</strong></p>
  <p>Slides sincronizados, interação e controle em uma única rede local.</p>

  <p>
    <a href="#começar-uma-apresentação">Começar</a> ·
    <a href="#durante-a-aula">Durante a aula</a> ·
    <a href="#rede-e-solução-de-problemas">Rede</a> ·
    <a href="#desenvolvimento">Desenvolvimento</a>
  </p>
</div>

---

Apresente slides no Windows e compartilhe a aula em tempo real com celulares, tablets e computadores na mesma rede local. O próprio computador do professor hospeda o visualizador: os alunos entram pelo QR Code ou endereço exibido, sem instalar aplicativo ou criar conta. Depois de preparado o pacote, a apresentação funciona sem internet.

**Apresentador:** Windows &nbsp; · &nbsp; **Turma:** navegador na rede local &nbsp; · &nbsp; **Arquivos:** PPTX, PDF e PNG/JPG

![Painel do Apresentaqui com miniaturas, slide atual, prévia da próxima etapa e controles da aula](docs/images/painel-apresentador.png)

<p align="center"><sub>O painel do professor reúne a apresentação, as próximas etapas e os controles da turma.</sub></p>

## O que você pode fazer

- Apresentar em um projetor ou segundo monitor enquanto controla os slides no computador.
- Compartilhar o slide e a etapa atuais, com reconexão automática dos navegadores.
- Anotar slides, usar laser e quadro branco e exportar a aula anotada em PNG.
- Controlar a apresentação pelo celular com um link privado, prévias e notas do apresentador.
- Abrir dúvidas, mãos levantadas, enquetes, mural e timer para a turma.
- Permitir que alunos acompanhem ao vivo, revisem o conteúdo já apresentado ou naveguem livremente.

## Começar uma apresentação

1. Extraia todo o pacote portátil Windows e abra `apresentaqui.exe`. Mantenha a pasta `data`, as DLLs e a pasta `runtime` junto ao executável.
2. Clique em **Abrir arquivo**, arraste um PPTX, PDF ou imagens, escolha um arquivo recente ou experimente o exemplo. Em PDFs, a apresentação pode abrir assim que a primeira página estiver pronta.
3. Use as miniaturas e os controles para navegar. Em **Reorganizar slides**, ajuste a ordem e amplie as prévias; a alteração vale para a apresentação aberta.
4. Clique em **Iniciar compartilhamento**. Os alunos conectados à mesma rede podem escanear o QR Code ou acessar o endereço mostrado no painel.
5. Para usar um projetor, configure o Windows para **Estender** (`Win + P`), abra o controle de projeção no cabeçalho, escolha o monitor e clique em **Ativar projeção**.

O QR da turma pode ser aberto no painel com **Q**, exibido em uma janela maior ou colocado no canto do telão com **Shift+Q**. Na janela ampliada, **Espaço** alterna entre monitores e **Esc** a fecha.

Em **Configurações → Alunos**, escolha entre **Somente ao vivo**, **Revisar até onde a aula chegou** e **Navegação livre**. Nos modos de revisão, os alunos podem retornar ao ponto atual com **Voltar ao vivo**. Em **Configurações → Aparência**, escolha uma paleta ou ative o modo para sala escura.

## Durante a aula

### Controles e anotações

| Ação | Atalho |
| --- | --- |
| Etapa ou slide anterior / próximo | ← / → |
| Ir para um slide | Ctrl+G |
| Tela preta | B |
| QR no painel / no telão | Q / Shift+Q |
| Laser / quadro branco | K / W |
| Cursor / borracha | V / E |
| Retângulo / elipse / seta / linha | R / O / A / L |
| Caneta / texto / marca-texto / holofote | P / T / H / S |
| Desfazer / refazer | Ctrl+Z / Ctrl+Shift+Z |

O laser aparece no projetor e nos navegadores; arraste sobre o slide para deixar um rastro temporário. Na engrenagem ao lado de **Laser**, ajuste o atalho, o formato, a cor e o tamanho.

As anotações ficam associadas à etapa atual durante a apresentação. O quadro branco permite criar páginas, escolher fundos e colar imagens com **Ctrl+V**. No diálogo de encerramento, **Exportar aula em PNG** salva os slides, as etapas e as páginas do quadro com suas anotações.

### Controle pelo celular

No painel, abra **Controle pelo celular** para gerar um QR e um link privados, separados do convite dos alunos. Na mesma rede, o professor pode navegar, consultar notas e prévias, usar laser, tela preta e quadro branco, além de controlar timer e enquete. O **Modo Passador** oferece áreas de toque maiores para avançar ou voltar.

Use **Gerar novo código** para revogar o token anterior ou **Desativar controle** para encerrar o acesso. Trate o link do controle como privado: quem o possui pode controlar a apresentação.

### Participação dos alunos

A aba **Interação** reúne dúvidas, mãos levantadas, enquetes, mural e timer. Dependendo das opções da aula, os alunos podem enviar e apoiar dúvidas, votar, favoritar slides, escrever notas pessoais e baixar o slide anotado. O visualizador também oferece zoom e, quando a navegação é liberada, revisão individual com retorno ao vivo.

![Painel da aula com a aba Interação aberta e opções de dúvidas, mãos, enquete, mural e tempo](docs/images/interacao-turma.png)

<p align="center"><sub>As ferramentas de interação ficam ao lado do slide, durante a apresentação.</sub></p>

**Encerrar apresentação** mostra uma mensagem de encerramento no site; quando apenas o controle remoto está em uso, também fecha o servidor. **Parar compartilhamento**, nas configurações de rede, desliga o site e mantém a apresentação local na mesma posição. Fechar o aplicativo também desliga o site.

## Rede e solução de problemas

- Em **Configurações → Rede**, selecione Wi-Fi ou Ethernet e copie o endereço da turma. O aplicativo tenta as portas de **8080 a 8089** e informa a escolhida.
- Se os alunos não conseguirem acessar, confira se estão na mesma rede e se o Firewall do Windows permite o aplicativo. Redes de convidados podem impedir a comunicação entre dispositivos.
- O endereço da turma não exige conta ou senha. Pessoas com acesso à rede e ao endereço podem abrir o visualizador; compartilhe-o de acordo com o contexto da aula.
- Após uma queda, o navegador tenta reconectar e recuperar o estado mais recente. O contador mostra conexões de navegadores, não pessoas identificadas.
- Se o projetor for desconectado, reconecte-o e use **Ativar projeção** novamente. A apresentação local e o site continuam disponíveis com um único monitor.

A capacidade depende da rede, do computador e do tamanho dos slides. Faça um ensaio com os dispositivos e a rede da sala antes da aula.

## Compatibilidade de arquivos

O PPTX é convertido localmente usando o LibreOffice incluído no pacote. Etapas compatíveis de aparecer, desaparecer, esmaecer e revelar parágrafos são apresentadas por clique; as transições entre slides são ignoradas. Quando há efeitos incompatíveis, o aplicativo informa os slides afetados e oferece a importação estática mediante escolha do usuário. Confira as prévias: a aparência pode variar em relação ao PowerPoint.

O arquivo original não é alterado. As cinco conversões PPTX mais recentes ficam em cache local; alterações no arquivo ou no modo de animação exigem nova preparação. Imagens são mantidas em cópias de sessão de até 1920 px no maior lado. Apresentações do Google Slides podem ser exportadas para PPTX ou PDF antes da importação.

O conteúdo das páginas é renderizado como imagem e ainda não oferece leitura estruturada do texto por leitor de tela. A interface identifica os slides por título e número.

## Desenvolvimento

### Pré-requisitos

- Windows com as ferramentas C++ do Visual Studio e o modo de desenvolvedor habilitado para os links dos plugins Flutter.
- Flutter **3.47.5**, conforme [`.fvmrc`](.fvmrc). O script de build procura `flutter` no PATH e, em seguida, a versão do FVM no perfil do usuário.
- Acesso à internet para obter dependências e preparar os componentes do pacote. Node.js, npm e Chrome são necessários para os testes de navegador.

Na raiz do projeto, em PowerShell:

```powershell
# Prepara o visualizador embutido e inicia o painel Windows.
.\scripts\build.ps1 -WebOnly
flutter run -d windows
```

Depois de alterar o visualizador, execute novamente o build web para atualizar `assets/viewer.zip`. Após alterar a inicialização ou a comunicação das janelas secundárias, encerre e reinicie a sessão de depuração: essas janelas carregam o bundle do disco.

Para gerar o pacote portátil completo:

```powershell
.\scripts\build.ps1

# Opcional: informar outro SDK Flutter.
.\scripts\build.ps1 -Flutter 'C:\caminho\flutter\bin\flutter.bat'
```

O script compila o visualizador e o aplicativo Windows, prepara o runtime e gera o ZIP em `dist/`. O nome usa a versão de [`pubspec.yaml`](pubspec.yaml). O pacote inclui uma distribuição reduzida do LibreOffice, fontes, PDFium e runtime C++; não é necessário instalar essas ferramentas para apresentar. As URLs, versões e somas SHA-256 do runtime estão em [`scripts/runtime-manifest.json`](scripts/runtime-manifest.json).

### Testes e diagnósticos

```powershell
flutter analyze

# A suíte inclui testes de navegador que usam o build web e o Playwright.
.\scripts\build.ps1 -WebOnly
npm ci --prefix scripts/browser
flutter test

# Fluxo de interface no Windows.
flutter test integration_test/app_flow_test.dart -d windows

# Executar somente os testes de navegador.
flutter test test/browser_smoke_test.dart test/browser_steps_test.dart

# Verificações específicas de projeção e pacote extraído.
.\scripts\verify_projection.ps1
.\scripts\verify_portable.ps1  # Requer o ZIP gerado pelo build completo.
```

Os testes de navegador usam o servidor e o build de produção e gravam capturas e relatório em `build/verification`. `CHROME_PATH` permite indicar outro executável Chrome; `PLAYWRIGHT_MODULE`, outra instalação do Playwright. A verificação de projeção procura o Flutter no diretório do FVM ou aceita `-Flutter` com o caminho do SDK. Ela simula dois destinos no monitor disponível; escalas e posicionamento em dois monitores físicos ainda precisam de conferência com o hardware conectado.

Para testar a instalação portátil sem abrir a interface:

```powershell
.\apresentaqui.exe --self-check 'C:\apresentacao.pdf' 'C:\resultado.json'
```

O diagnóstico também aceita PPTX, verifica a importação e a comunicação local e grava um relatório JSON.

## Organização do projeto

| Caminho | Responsabilidade |
| --- | --- |
| `lib/main.dart` e `lib/main_viewer.dart` | Entradas do aplicativo Windows e do visualizador web |
| `lib/ui/` | Painel, projeção, convite e visualizador |
| `lib/domain/` | Entidades e regras da apresentação |
| `lib/data/` | Importação, servidor local, rede, projeção e repositórios |
| `lib/config/` | Configuração de dependências |
| `assets/remote.html` e `assets/viewer.zip` | Controle remoto e visualizador servidos localmente |
| `test/` e `integration_test/` | Testes automatizados e fluxos de integração |
| `scripts/` | Build, preparação do runtime e verificações |

O servidor local fornece o visualizador e as imagens por HTTP e sincroniza o estado por WebSocket. O protocolo público de estado usa `protocolVersion: 1`; a projeção local possui comunicação separada. O servidor também recebe as interações habilitadas dos alunos e os comandos autenticados do controle remoto.

Para mais contexto, consulte [PLANO.md](PLANO.md), [VALIDACAO.md](VALIDACAO.md), [design/UX.md](design/UX.md) e o [guia de marca](design-system/apresentaqui/README.md). O guia distribuído com o pacote está em [LEIA-ME.txt](LEIA-ME.txt).
