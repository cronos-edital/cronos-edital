// Aviso de atualização disponível no Cronos Edital (PWA).
//
// O Flutter registra o service worker sozinho (via flutter_bootstrap.js),
// mas não avisa o usuário quando uma versão nova já foi baixada em segundo
// plano e está só esperando a próxima recarga pra entrar em ação. Sem isso,
// quem usa o app instalado pode ficar dias numa versão antiga sem perceber.
//
// Fica fora da árvore do Flutter de propósito -- mesma ideia do botão de
// instalar: funciona independente do motor do app já ter carregado.
(() => {
  if (!('serviceWorker' in navigator)) return;

  const banner = document.getElementById('pwa-update-banner');
  const reloadBtn = document.getElementById('pwa-update-reload');
  if (!banner || !reloadBtn) return;

  reloadBtn.addEventListener('click', () => {
    window.location.reload();
  });

  const watchRegistration = (registration) => {
    if (!registration) return;

    // Já tem uma versão esperando pra assumir (ficou esperando porque a
    // aba estava aberta quando ela terminou de baixar).
    if (registration.waiting) {
      banner.style.display = 'flex';
    }

    registration.addEventListener('updatefound', () => {
      const newWorker = registration.installing;
      if (!newWorker) return;

      newWorker.addEventListener('statechange', () => {
        if (
          newWorker.state === 'installed' &&
          navigator.serviceWorker.controller
        ) {
          banner.style.display = 'flex';
        }
      });
    });
  };

  navigator.serviceWorker.getRegistration().then(watchRegistration);

  // O navegador só confere se há versão nova quando a pagina navega ou
  // volta a ficar visivel -- forçamos uma checagem ao voltar pra aba, já
  // que apps instalados costumam ficar minimizados por muito tempo.
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') {
      navigator.serviceWorker
        .getRegistration()
        .then((registration) => registration && registration.update());
    }
  });
})();
