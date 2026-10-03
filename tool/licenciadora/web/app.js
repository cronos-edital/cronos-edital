const $ = (selector) => document.querySelector(selector);
const views = {login: $('#login-view'), admin: $('#admin-view'), user: $('#user-view')};

async function api(path, options = {}) {
  const response = await fetch(path, {headers: {'Content-Type': 'application/json', ...(options.headers || {})}, ...options});
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.erro || 'Não foi possível concluir a operação.');
  return data;
}

function showView(name) {
  Object.values(views).forEach((view) => { view.hidden = true; });
  views[name].hidden = false;
  $('#logout').hidden = name === 'login';
}

function message(selector, text, error = false) {
  const element = $(selector);
  element.textContent = text;
  element.classList.toggle('is-error', error);
}

$('#login-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#login-message', '');
  const button = event.target.querySelector('button');
  button.disabled = true;
  try {
    const user = await api('/api/login', {method: 'POST', body: JSON.stringify({email: $('#login-email').value, senha: $('#login-password').value})});
    showView(user.papel === 'ADMIN' ? 'admin' : 'user');
    user.papel === 'ADMIN' ? loadUsers() : loadLicense();
  } catch (error) {
    message('#login-message', error.message, true);
  } finally { button.disabled = false; }
});

$('#logout').addEventListener('click', async () => {
  try { await api('/api/logout', {method: 'POST'}); } finally { showView('login'); }
});

$('#user-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#admin-message', '');
  const plan = $('#user-plan').value;
  try {
    await api('/api/admin/usuarios', {method: 'POST', body: JSON.stringify({nome: $('#user-name').value, email: $('#user-email').value, senha: $('#user-password').value, planoDias: plan === 'vitalicia' ? null : Number(plan)})});
    event.target.reset();
    message('#admin-message', 'Usuário cadastrado com sucesso.');
    await loadUsers();
  } catch (error) { message('#admin-message', error.message, true); }
});

async function loadUsers() {
  const users = await api('/api/admin/usuarios');
  const container = $('#users');
  container.replaceChildren();
  if (!users.length) { container.innerHTML = '<p class="history-empty">Nenhum usuário cadastrado.</p>'; return; }
  users.forEach((user) => {
    const item = document.createElement('article'); item.className = 'user-card';
    const identity = document.createElement('div');
    const name = document.createElement('strong'); name.textContent = user.nome; identity.append(name);
    const email = document.createElement('small'); email.textContent = user.email; identity.append(email); item.append(identity);
    const plan = document.createElement('span'); plan.className = 'badge'; plan.textContent = user.plano_dias ? `${user.plano_dias} dias` : 'Padrão (365 dias)'; item.append(plan);
    const meta = document.createElement('div'); meta.className = 'user-meta';
    const device = document.createElement('span'); device.className = 'badge'; device.textContent = user.device_hash ? `Dispositivo: ${user.device_hash}` : 'Sem dispositivo'; meta.append(device);
    if (user.device_hash && !user.liberado) {
      const release = document.createElement('button'); release.className = 'button'; release.type = 'button'; release.textContent = 'Liberar licença';
      release.onclick = async () => { release.disabled = true; try { await api(`/api/admin/usuarios/${user.id}/liberar`, {method: 'POST'}); message('#admin-message', 'Licença liberada.'); await loadUsers(); } catch (error) { message('#admin-message', error.message, true); release.disabled = false; } };
      meta.append(release);
    } else if (user.liberado) { const released = document.createElement('span'); released.className = 'badge'; released.textContent = 'Liberada'; meta.append(released); }
    item.append(meta); container.append(item);
  });
}

$('#device-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#user-message', '');
  try { await api('/api/minha-licenca', {method: 'POST', body: JSON.stringify({deviceCode: $('#device-code').value})}); message('#user-message', 'Dispositivo registrado. Aguarde a liberação pelo administrador.'); await loadLicense(); }
  catch (error) { message('#user-message', error.message, true); }
});

async function loadLicense() {
  const license = await api('/api/minha-licenca');
  if (!license.device_hash) return;
  $('#device-empty').hidden = true; $('#device-result').hidden = false;
  const result = $('#device-result'); result.replaceChildren();
  const title = document.createElement('p'); title.innerHTML = '<strong>Dispositivo registrado</strong>'; result.append(title);
  const device = document.createElement('p'); device.textContent = license.device_hash; result.append(device);
  if (!license.codigo) { const pending = document.createElement('p'); pending.textContent = 'Aguardando liberação pelo administrador.'; result.append(pending); return; }
  const label = document.createElement('p'); label.textContent = 'Licença emitida:'; result.append(label);
  const code = document.createElement('textarea'); code.className = 'license-code'; code.readOnly = true; code.value = license.codigo; result.append(code);
  const validity = document.createElement('p'); validity.textContent = `Validade: ${license.valido_ate ? new Date(license.valido_ate).toLocaleDateString('pt-BR') : 'Não informada'}`; result.append(validity);
}

function showUserTab(name) {
  const license = name === 'license';
  $('#license-tab').hidden = !license;
  $('#premium-tab').hidden = license;
  $('#tab-license').classList.toggle('button-quiet', !license);
  $('#tab-premium').classList.toggle('button-quiet', license);
  $('#tab-license').setAttribute('aria-selected', String(license));
  $('#tab-premium').setAttribute('aria-selected', String(!license));
  if (!license) loadPremiumEditais('#premium-editais', '#premium-message');
}

$('#tab-license').addEventListener('click', () => showUserTab('license'));
$('#tab-premium').addEventListener('click', () => showUserTab('premium'));

function showAdminTab(name) {
  const users = name === 'users';
  $('#admin-users-tab').hidden = !users;
  $('.users-panel').hidden = !users;
  $('#admin-premium-tab').hidden = users;
  $('#tab-admin-users').classList.toggle('button-quiet', !users);
  $('#tab-admin-premium').classList.toggle('button-quiet', users);
  $('#tab-admin-users').setAttribute('aria-selected', String(users));
  $('#tab-admin-premium').setAttribute('aria-selected', String(!users));
  if (!users) loadPremiumEditais('#admin-premium-editais', '#admin-premium-message');
}

$('#tab-admin-users').addEventListener('click', () => showAdminTab('users'));
$('#tab-admin-premium').addEventListener('click', () => showAdminTab('premium'));

async function loadPremiumEditais(listaSeletor, mensagemSeletor) {
  const container = $(listaSeletor);
  container.replaceChildren();
  message(mensagemSeletor, 'Carregando editais...');
  try {
    const editais = await api('/api/meus-editais-premium');
    if (!editais.length) {
      container.innerHTML = '<p class="history-empty">Nenhum edital premium disponível.</p>';
      message(mensagemSeletor, '');
      return;
    }
    editais.forEach((edital) => container.append(cartaoEdital(edital, mensagemSeletor)));
    message(mensagemSeletor, '');
  } catch (error) { message(mensagemSeletor, error.message, true); }
}

function cartaoEdital(edital, mensagemSeletor) {
  const card = document.createElement('article'); card.className = 'edital-card';

  const media = document.createElement('div'); media.className = 'edital-card-media';
  if (edital.imagem) {
    const img = document.createElement('img');
    img.src = encodeURI(edital.imagem);
    img.alt = '';
    img.loading = 'lazy';
    img.decoding = 'async';
    img.onerror = () => { media.replaceChildren(rotuloEdital(edital)); };
    media.append(img);
  } else {
    media.append(rotuloEdital(edital));
  }
  card.append(media);

  const body = document.createElement('div'); body.className = 'edital-card-body';
  const titulo = document.createElement('h3');
  titulo.textContent = edital.titulo || edital.orgao || 'Edital Premium';
  body.append(titulo);

  if (edital.cargo) {
    const cargo = document.createElement('p'); cargo.className = 'edital-card-orgao';
    cargo.textContent = edital.cargo; body.append(cargo);
  }

  const meta = document.createElement('div'); meta.className = 'edital-card-meta';
  [edital.banca, edital.orgao, edital.ano].filter(Boolean).forEach((valor) => {
    const badge = document.createElement('span'); badge.className = 'badge';
    badge.textContent = valor; meta.append(badge);
  });
  if (meta.childElementCount) body.append(meta);

  const send = document.createElement('button');
  send.className = 'button'; send.type = 'button'; send.textContent = 'Enviar ao aplicativo';
  send.onclick = () => {
    window.location.assign(`cronoseditais://premium?id=${encodeURIComponent(edital.id)}`);
    message(mensagemSeletor, 'Abrindo Cronos Edital. Instale ou atualize o aplicativo para receber o edital.');
  };
  body.append(send);
  card.append(body);
  return card;
}

function rotuloEdital(edital) {
  const fallback = document.createElement('span');
  fallback.className = 'edital-card-fallback';
  fallback.textContent = edital.orgao || edital.ano || 'Edital Premium';
  return fallback;
}

(async () => { try { const user = await api('/api/me'); if (!user.autenticado && !user.id) return showView('login'); showView(user.papel === 'ADMIN' ? 'admin' : 'user'); user.papel === 'ADMIN' ? loadUsers() : loadLicense(); } catch (_) { showView('login'); } })();
