// Botão flutuante de instalação do Cronos Edital como PWA.
// Fica fora da árvore do Flutter de propósito: assim funciona mesmo
// antes do motor terminar de carregar, e continua simples de manter.
(() => {
  let deferredPrompt = null;
  const btn = document.getElementById('pwa-install-btn');
  if (!btn) return;

  // iOS Safari nunca dispara 'beforeinstallprompt' — não existe prompt
  // nativo de instalação lá. O único caminho é o usuário tocar em
  // Compartilhar -> "Adicionar à Tela de Início" manualmente. Detectamos
  // isso e mostramos instruções em vez de tentar um prompt que não existe.
  const ehIOS = /iphone|ipad|ipod/i.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const jaInstalado = window.matchMedia('(display-mode: standalone)').matches ||
    window.navigator.standalone === true;

  // Quem já leu as instruções não precisa do botão de novo (fica escondido).
  const CHAVE_DISPENSADO = 'cronos_pwa_instrucoes_ios_vistas';
  let dispensado = false;
  try { dispensado = localStorage.getItem(CHAVE_DISPENSADO) === '1'; } catch (_) {}

  if (ehIOS && !jaInstalado) {
    if (dispensado) return;
    btn.textContent = '📥 Instalar app';
    btn.style.display = 'block';
    btn.addEventListener('click', () => {
      mostrarInstrucoesIOS();
    });
    return;
  }

  window.addEventListener('beforeinstallprompt', (event) => {
    // Evita o mini-infobar padrão do Chrome e mostra nosso botão,
    // que é bem mais visível.
    event.preventDefault();
    deferredPrompt = event;
    btn.style.display = 'block';
  });

  btn.addEventListener('click', async () => {
    if (!deferredPrompt) return;
    btn.style.display = 'none';
    deferredPrompt.prompt();
    await deferredPrompt.userChoice;
    deferredPrompt = null;
  });

  window.addEventListener('appinstalled', () => {
    btn.style.display = 'none';
    deferredPrompt = null;
  });

  function mostrarInstrucoesIOS() {
    if (document.getElementById('ios-install-tip')) return;
    const tip = document.createElement('div');
    tip.id = 'ios-install-tip';
    tip.style.cssText =
      'position:fixed;left:16px;right:16px;' +
      'bottom:calc(136px + env(safe-area-inset-bottom, 0px));z-index:10000;' +
      'background:#1b1b1b;color:#fff;padding:14px 16px;border-radius:10px;' +
      'font:14px/1.4 system-ui,-apple-system,sans-serif;' +
      'box-shadow:0 4px 16px rgba(0,0,0,.3);';
    tip.innerHTML =
      'Pra instalar no iPhone/iPad: toque no ícone de ' +
      '<strong>Compartilhar</strong> (quadrado com seta pra cima) na barra ' +
      'do Safari e escolha <strong>"Adicionar à Tela de Início"</strong>.' +
      '<div style="text-align:right;margin-top:8px">' +
      '<button id="ios-install-tip-ok" style="background:none;border:none;' +
      'color:#8ab4ff;font:inherit;cursor:pointer">Entendi</button></div>';
    document.body.appendChild(tip);
    document.getElementById('ios-install-tip-ok').addEventListener(
      'click',
      () => {
        tip.remove();
        btn.style.display = 'none';
        try { localStorage.setItem(CHAVE_DISPENSADO, '1'); } catch (_) {}
      },
    );
  }
})();

// Pede armazenamento persistente assim que a página carrega, em qualquer
// navegador que suporte (Chrome/Edge concedem quase sempre; Safari segue
// sua própria heurística de engajamento). Reduz o risco do Safari limpar
// o IndexedDB/SQLite do app por inatividade (ITP, ~7 dias sem uso).
if (navigator.storage && navigator.storage.persist) {
  navigator.storage.persist().catch(() => {});
}
