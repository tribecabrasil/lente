<p align="center">
  <img src="docs/icone.png" width="128" alt="Lente app icon">
</p>

<h1 align="center">Lente</h1>

<p align="center">
  Vertical video recorder for macOS with a teleprompter that keeps your eyes on the lens.<br>
  Gravador de vídeos verticais para macOS com um teleprompter que mantém o seu olhar na lente.
</p>

<p align="center">
  <strong>Lente by <a href="https://instagram.com/flvp">@flvp</a></strong> · <a href="https://instagram.com/flvp">instagram.com/flvp</a>
</p>

<p align="center">
  <a href="#english">English</a> · <a href="#português-brasil">Português (Brasil)</a>
</p>

<p align="center">
  <img src="docs/teleprompter.png" width="300" alt="Teleprompter screen with the green framing signal">
  &nbsp;&nbsp;
  <img src="docs/preparar.png" width="300" alt="Prepare screen with the framing checklist">
</p>

---

## English

Lente records talking-head videos in 9:16 on a Mac. The script scrolls right under the camera, and you never see your own face while recording: a green signal tells you whether you are framed, so nothing pulls your attention away from what you are saying.

The interface is in Brazilian Portuguese.

### What it does

- **Vertical recording.** Saves 1080×1920 H.264 + AAC `.mp4` files to `~/Movies/Lente`. Uses the camera's native vertical format when the Mac offers one; otherwise it crops the center of the frame.
- **Mac or iPhone camera.** Pick the built-in camera, an iPhone through Continuity Camera, or an external webcam, plus the microphone.
- **Teleprompter next to the lens.** The line being read sits near the top of the window. Speed is set in words per minute; the space bar starts and pauses; the trackpad scrolls by hand.
- **Automatic text layout.** Paste any script. Lente redistributes it into balanced lines that break where speech naturally pauses, keeps numbers together and never leaves a word like "de" or "que" hanging at the end of a line. The rules are written for Portuguese.
- **No self-view while recording.** A green, amber or red signal (a strip under the camera, a label and markers on the reading line) shows whether your face is framed, with a short instruction when it is not.
- **Prepare screen.** Before recording, Lente shows the camera image with guides and checks five things live, one instruction at a time: camera angle, distance, position in the frame, head tilt and light on the face.
- **Watch yourself on an iPhone.** An optional monitor serves the live image to Safari on a phone in the same Wi-Fi network. Nothing to install on the phone: scan the QR code.

### Requirements

- macOS 14 or later.
- Xcode with the Swift 5.10 tools or later, to build.
- Developed and tested on macOS 27 with Xcode 27.2 on Apple Silicon. Other setups are untested.

### Build and run

```sh
git clone https://github.com/tribecabrasil/lente.git
cd lente
Scripts/build-app.sh
open build/Lente.app
```

The script compiles the package, assembles `build/Lente.app` and signs it. It uses `CODESIGN_IDENTITY` if set, otherwise the first code-signing identity in your keychain, otherwise an ad-hoc signature. With an ad-hoc signature macOS asks for camera permission again after every build.

On first launch macOS asks for camera and microphone access.

### How to use

1. **Prepare.** The app opens on the Prepare screen. Follow the instruction on the right until the five checks turn green, then choose "Estou pronto".
2. **Script.** Click the pencil to paste or open your text.
3. **Record.** Press the red button or `⌘R`. After a three-second countdown the recording starts and the script begins to scroll.
4. **Stop.** Press `⌘R` again. The file is saved and can be revealed in Finder.

| Shortcut | Action |
|---|---|
| `⌘R` | Record / stop |
| Space | Scroll / pause the script |
| `⌘↩` | Back to the top of the script |
| `⌥⌘↑` / `⌥⌘↓` | Faster / slower |
| `⌘=` / `⌘-` | Larger / smaller text |
| `⌘E` | Edit the script |
| `⌘O` | Open a script file |
| `⇧⌘P` | Prepare screen |
| `⇧⌘O` | Open the videos folder |

### iPhone: camera or monitor

These are two different things:

- **iPhone as the camera.** Choose it in the camera menu. This is Apple's Continuity Camera: the phone must be nearby, locked, signed in to the same Apple account, with Wi-Fi and Bluetooth on.
- **iPhone as a monitor.** Click the phone icon, choose "Ligar" and scan the QR code with the iPhone camera. Safari shows the live image, mirrored, with the framing signal and, during Prepare, the guides and the current instruction.

### Privacy

- Everything is recorded and processed on your Mac. Lente has no analytics and makes no network requests of its own.
- The iPhone monitor is off by default and has to be turned on every time the app opens. While it is on, the camera image is served over plain HTTP inside your local network, and anyone on that network who has the link can see it. The link carries a random code; "Novo link" replaces it and invalidates the old one.

### Known limitations

- The camera-angle check reads the MacBook's lid angle from a sensor that Apple does not document. On Macs without it, and with cameras that are not on the screen, Lente estimates the angle from the tilt of your face, which is less reliable.
- The iPhone monitor does not keep the phone awake. Set Auto-Lock to "Never" while using it.
- macOS may ask whether Lente can accept incoming connections when the monitor is turned on.
- The interface and the line-breaking rules exist only in Portuguese.

### Project layout

```
Sources/Lente/
  App/        app state and recording flow
  Capture/    camera session, device discovery, format selection
  Recording/  vertical crop, H.264 writer, output files
  Framing/    face detection, framing signal, Prepare coach, light meter
  Prompter/   script parsing, line breaking, scrolling
  Monitor/    local web server and page for the iPhone monitor
  UI/         SwiftUI views
  Utilities/  crop geometry, lid-angle sensor, preferences, helpers
Tests/LenteTests/
Scripts/      build-app.sh, make-icon.sh
```

### Tests

```sh
swift test
```

The suite covers the pure logic and also records a real video from synthetic frames and exercises the monitor server over real HTTP. Two extra tools run only when asked:

```sh
# Render the screens (and the iPhone page, in WebKit) to PNG files
LENTE_SNAPSHOT_DIR=/tmp/lente-screens swift test --filter SnapshotTests

# Print what the Prepare coach says about each image in a folder
LENTE_FOOTAGE_DIR=/path/to/frames swift test --filter FootageCoachTests
```

To redraw the app icon, edit `Scripts/make-icon.swift` and run `Scripts/make-icon.sh`.

### License

MIT. See [LICENSE](LICENSE).

---

## Português (Brasil)

O Lente grava vídeos falados em 9:16 no Mac. O roteiro rola logo abaixo da câmera, e você não vê o próprio rosto durante a gravação: um sinal verde avisa se você está enquadrado, então nada tira a sua atenção do que está dizendo.

### O que ele faz

- **Gravação vertical.** Salva arquivos `.mp4` em 1080×1920, H.264 + AAC, em `~/Movies/Lente` (Filmes › Lente). Usa o formato vertical nativo da câmera quando o Mac oferece; senão, recorta o centro do quadro.
- **Câmera do Mac ou do iPhone.** Escolha a câmera embutida, um iPhone pela Câmera de Continuidade ou uma webcam externa, além do microfone.
- **Teleprompter ao lado da lente.** A linha a ser lida fica perto do topo da janela. A velocidade é dada em palavras por minuto; a barra de espaço começa e pausa; o trackpad rola à mão.
- **Distribuição automática do texto.** Cole qualquer roteiro. O Lente o redistribui em linhas equilibradas, que quebram onde a fala respira, mantém os números juntos e nunca deixa uma palavra como "de" ou "que" pendurada no fim da linha.
- **Sem se ver durante a gravação.** Um sinal verde, âmbar ou vermelho (uma faixa abaixo da câmera, um rótulo e marcas na linha de leitura) mostra se o rosto está enquadrado, com uma instrução curta quando não está.
- **Tela Preparar.** Antes de gravar, o Lente mostra a imagem da câmera com guias e confere cinco pontos ao vivo, uma instrução de cada vez: ângulo da câmera, distância, posição no quadro, cabeça reta e luz no rosto.
- **Veja-se no iPhone.** Um monitor opcional envia a imagem ao vivo para o Safari de um telefone na mesma rede Wi-Fi. Não precisa instalar nada no telefone: basta ler o QR code.

### Requisitos

- macOS 14 ou mais recente.
- Xcode com as ferramentas do Swift 5.10 ou mais recentes, para compilar.
- Desenvolvido e testado no macOS 27 com o Xcode 27.2, em Apple Silicon. Outras combinações não foram testadas.

### Compilar e abrir

```sh
git clone https://github.com/tribecabrasil/lente.git
cd lente
Scripts/build-app.sh
open build/Lente.app
```

O script compila o pacote, monta `build/Lente.app` e assina o app. Ele usa `CODESIGN_IDENTITY`, se definida; senão, a primeira identidade de assinatura do chaveiro; senão, uma assinatura ad-hoc. Com assinatura ad-hoc, o macOS pede a permissão de câmera de novo a cada compilação.

Na primeira abertura, o macOS pede acesso à câmera e ao microfone.

### Como usar

1. **Preparar.** O app abre na tela Preparar. Siga a instrução à direita até os cinco pontos ficarem verdes e escolha "Estou pronto".
2. **Roteiro.** Clique no lápis para colar ou abrir o seu texto.
3. **Gravar.** Aperte o botão vermelho ou `⌘R`. Depois de uma contagem de três segundos, a gravação começa e o roteiro passa a rolar.
4. **Parar.** Aperte `⌘R` de novo. O arquivo é salvo e pode ser mostrado no Finder.

| Atalho | Ação |
|---|---|
| `⌘R` | Gravar / parar |
| Espaço | Rolar / pausar o roteiro |
| `⌘↩` | Voltar ao início do roteiro |
| `⌥⌘↑` / `⌥⌘↓` | Mais rápido / mais devagar |
| `⌘=` / `⌘-` | Aumentar / diminuir o texto |
| `⌘E` | Editar o roteiro |
| `⌘O` | Abrir um arquivo de roteiro |
| `⇧⌘P` | Tela Preparar |
| `⇧⌘O` | Abrir a pasta de vídeos |

### iPhone: câmera ou monitor

São duas coisas diferentes:

- **iPhone como câmera.** Escolha-o no menu de câmera. É a Câmera de Continuidade da Apple: o telefone precisa estar por perto, bloqueado, na mesma conta Apple, com Wi-Fi e Bluetooth ligados.
- **iPhone como monitor.** Clique no ícone de telefone, escolha "Ligar" e leia o QR code com a câmera do iPhone. O Safari mostra a imagem ao vivo, espelhada, com o sinal de enquadramento e, durante o Preparar, as guias e a instrução do momento.

### Privacidade

- Tudo é gravado e processado no seu Mac. O Lente não tem métricas de uso e não faz nenhuma requisição de rede por conta própria.
- O monitor no iPhone começa desligado e precisa ser ligado a cada abertura do app. Enquanto está ligado, a imagem da câmera é servida por HTTP simples dentro da sua rede local, e quem estiver nessa rede e tiver o link consegue vê-la. O link leva um código aleatório; "Novo link" troca o código e invalida o anterior.

### Limitações conhecidas

- A conferência do ângulo da câmera lê a abertura da tela do MacBook por um sensor que a Apple não documenta. Em Macs sem ele, e com câmeras que não ficam na tela, o Lente estima o ângulo pela inclinação do rosto, o que é menos confiável.
- O monitor no iPhone não mantém a tela do telefone acesa. Ponha o Bloqueio Automático em "Nunca" enquanto usa.
- O macOS pode perguntar se o Lente pode receber conexões de entrada quando o monitor é ligado.
- A interface e as regras de quebra de linha existem só em português.

### Estrutura do projeto

```
Sources/Lente/
  App/        estado do app e fluxo de gravação
  Capture/    sessão da câmera, descoberta de dispositivos, escolha de formato
  Recording/  recorte vertical, gravador H.264, arquivos de saída
  Framing/    detecção de rosto, sinal de enquadramento, treinador do Preparar, medidor de luz
  Prompter/   leitura do roteiro, quebra de linhas, rolagem
  Monitor/    servidor web local e página do monitor no iPhone
  UI/         telas em SwiftUI
  Utilities/  geometria do recorte, sensor da tela, preferências, utilitários
Tests/LenteTests/
Scripts/      build-app.sh, make-icon.sh
```

### Testes

```sh
swift test
```

A suíte cobre a lógica pura e também grava um vídeo de verdade a partir de quadros sintéticos e exercita o servidor do monitor por HTTP real. Há ferramentas extras que só rodam sob pedido:

```sh
# Gera as telas (e a página do iPhone, no WebKit) em arquivos PNG
LENTE_SNAPSHOT_DIR=/tmp/lente-telas swift test --filter SnapshotTests

# Mostra o que o treinador do Preparar diz sobre cada imagem de uma pasta
LENTE_FOOTAGE_DIR=/caminho/dos/quadros swift test --filter FootageCoachTests
```

Para redesenhar o ícone do app, edite `Scripts/make-icon.swift` e rode `Scripts/make-icon.sh`.

### Licença

MIT. Veja [LICENSE](LICENSE).

---

<p align="center">
  <strong>Lente by <a href="https://instagram.com/flvp">@flvp</a></strong> · <a href="https://instagram.com/flvp">instagram.com/flvp</a>
</p>
