// Botão flutuante de instalação do Cronos Edital como PWA.
// Fica fora da árvore do Flutter de propósito: assim funciona mesmo
// antes do motor terminar de carregar, e continua simples de manter.
(() => {
  let deferredPrompt = null;
  const btn = document.getElementById('pwa-install-btn');
  if (!btn) return;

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
})();
