import Foundation

/// A página que o iPhone abre no Safari: a imagem ao vivo em tela cheia,
/// espelhada como um espelho, com o sinal de enquadramento e, durante a
/// preparação, as guias e a orientação do momento.
enum MonitorPage {
    static func html(rules: CoachRules = .standard) -> Data {
        // Guias em coordenadas de um quadro 9×16, as mesmas da tela "Preparar".
        let face = rules.idealFace
        let ovalWidth = face.width * 0.72
        let replacements: [String: String] = [
            "{{CX}}": number(4.5),
            "{{CY}}": number(face.midY * 16),
            "{{RX}}": number(ovalWidth * 9 / 2),
            "{{RY}}": number(face.height * 1.12 * 16 / 2),
            "{{EYE}}": number(rules.idealEyeLine * 16),
        ]
        var page = template
        for (key, value) in replacements {
            page = page.replacingOccurrences(of: key, with: value)
        }
        return Data(page.utf8)
    }

    private static func number(_ value: CGFloat) -> String {
        String(format: "%.3f", Double(value))
    }

    private static let template = """
    <!doctype html>
    <html lang="pt-BR">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover, user-scalable=no">
    <meta name="apple-mobile-web-app-capable" content="yes">
    <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
    <meta name="robots" content="noindex">
    <title>Lente</title>
    <style>
      html, body { margin: 0; height: 100%; background: #000; color: #fff; overflow: hidden;
        font: 600 15px -apple-system, system-ui, sans-serif; -webkit-user-select: none; user-select: none; }
      #stage { position: fixed; inset: 0; display: flex; align-items: center; justify-content: center; }
      /* O quadro inteiro sempre visível, na proporção do vídeo: o que aparece aqui é o que grava. */
      #frame { position: relative; aspect-ratio: 9 / 16; width: min(100vw, calc(100vh * 9 / 16)); }
      @supports (height: 100dvh) { #frame { width: min(100vw, calc(100dvh * 9 / 16)); } }
      #view { width: 100%; height: 100%; object-fit: cover; display: block; background: #111; }
      .mirror { transform: scaleX(-1); }
      #guides { position: absolute; inset: 0; width: 100%; height: 100%; display: none; pointer-events: none; }
      #guides * { fill: none; stroke: currentColor; vector-effect: non-scaling-stroke; }
      #pill { position: fixed; top: calc(env(safe-area-inset-top) + 12px); left: 50%; transform: translateX(-50%);
        padding: 7px 15px; border-radius: 999px; background: rgba(0,0,0,.62); border: 1px solid #666;
        white-space: nowrap; }
      #advice { position: fixed; left: 14px; right: 14px; bottom: calc(env(safe-area-inset-bottom) + 16px);
        padding: 12px 15px; border-radius: 14px; background: rgba(0,0,0,.68); border: 1px solid #555;
        font-weight: 500; font-size: 15px; line-height: 1.35; text-align: center; display: none; }
      .good { color: #30d158; border-color: #30d158 !important; }
      .adjust { color: #ffb428; border-color: #ffb428 !important; }
      .searching { color: #ff5449; border-color: #ff5449 !important; }
      #advice.good, #advice.adjust { color: #fff; }
    </style>
    </head>
    <body>
    <div id="stage">
      <div id="frame">
        <img id="view" class="mirror" alt="Imagem da câmera do Mac">
        <svg id="guides" viewBox="0 0 9 16" preserveAspectRatio="none" aria-hidden="true">
          <ellipse cx="{{CX}}" cy="{{CY}}" rx="{{RX}}" ry="{{RY}}" stroke-width="2" stroke-dasharray="7 7"/>
          <line x1="0.3" x2="2.2" y1="{{EYE}}" y2="{{EYE}}" stroke-width="1.5"/>
          <line x1="6.8" x2="8.7" y1="{{EYE}}" y2="{{EYE}}" stroke-width="1.5"/>
        </svg>
      </div>
    </div>
    <div id="pill" role="status">Conectando…</div>
    <div id="advice" role="status"></div>
    <script>
      const base = location.pathname.replace(/\\/$/, '');
      const view = document.getElementById('view');
      const guides = document.getElementById('guides');
      const pill = document.getElementById('pill');
      const advice = document.getElementById('advice');
      let polling = false, gotFrame = false, online = false;

      // Imagem ao vivo: fluxo contínuo; se o navegador não aceitar, pede quadro a quadro.
      function startStream() { polling = false; gotFrame = false; view.src = base + '/stream.mjpg?' + Date.now(); }
      function nextFrame() { view.src = base + '/frame.jpg?' + Date.now(); }
      view.onload = () => { gotFrame = true; if (polling) setTimeout(nextFrame, 70); };
      view.onerror = () => { if (polling) setTimeout(nextFrame, 600); };
      function watchdog() { if (online && !gotFrame && !polling) { polling = true; nextFrame(); } }

      // Toque na imagem alterna entre espelho e imagem real.
      if (localStorage.getItem('lente-espelho') === 'nao') view.classList.remove('mirror');
      document.getElementById('frame').onclick = () => {
        const mirrored = view.classList.toggle('mirror');
        localStorage.setItem('lente-espelho', mirrored ? 'sim' : 'nao');
      };

      async function refresh() {
        try {
          const response = await fetch(base + '/status.json?' + Date.now(), { cache: 'no-store' });
          if (!response.ok) throw new Error('status');
          const status = await response.json();
          if (!online) { online = true; startStream(); setTimeout(watchdog, 2500); }
          pill.className = status.framing;
          pill.textContent = (status.recording ? '● ' : '') + status.text;
          guides.style.display = status.coaching ? 'block' : 'none';
          guides.style.color = status.placed ? '#30d158' : 'rgba(255,255,255,.85)';
          advice.style.display = status.coaching && status.advice ? 'block' : 'none';
          advice.className = status.ready ? 'good' : 'adjust';
          advice.textContent = status.advice;
        } catch (error) {
          online = false;
          pill.className = 'searching';
          pill.textContent = 'Sem conexão com o Mac';
          guides.style.display = 'none';
          advice.style.display = 'none';
        }
      }
      refresh();
      setInterval(refresh, 700);
    </script>
    </body>
    </html>
    """
}
