const $ = (selector) => document.querySelector(selector);
const $$ = (selector) => Array.from(document.querySelectorAll(selector));

const PAGINAS = {
  '#/login': {titulo: 'Entrar', eyebrow: 'CENTRAL DE LICENÇAS', papeis: ['ANONIMO']},
  '#/admin/novo': {titulo: 'Novo usuário', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/admin/usuarios': {titulo: 'Usuários', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/admin/editais': {titulo: 'Editais Premium', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/admin/cadastro-editais': {titulo: 'Cadastrar edital', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/admin/configuracoes': {titulo: 'Configurações', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/admin/leads': {titulo: 'Leads de Marketing', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/admin/editais-candidatos': {titulo: 'Fila de Editais', eyebrow: 'ADMINISTRAÇÃO', papeis: ['ADMIN']},
  '#/user/licenca': {titulo: 'Minha licença', eyebrow: 'MINHA CONTA', papeis: ['USUARIO']},
  '#/user/editais': {titulo: 'Editais Premium', eyebrow: 'MINHA CONTA', papeis: ['USUARIO']},
};

// Planos aceitos pelo servidor. O valor vazio representa o plano vitalício.
const PLANOS = [
  {dias: 30, rotulo: '30 dias'},
  {dias: 60, rotulo: '60 dias'},
  {dias: 90, rotulo: '90 dias'},
  {dias: 365, rotulo: '365 dias'},
  {dias: null, rotulo: 'Vitalícia'},
];

let sessao = {papel: 'ANONIMO', nome: ''};
let editalParaNotificacao = null;

async function api(path, options = {}) {
  const response = await fetch(path, {headers: {'Content-Type': 'application/json', ...(options.headers || {})}, ...options});
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.erro || 'Não foi possível concluir a operação.');
  return data;
}

function message(selector, text, error = false) {
  const element = $(selector);
  element.textContent = text;
  element.classList.toggle('is-error', error);
  element.classList.toggle('is-success', !error && Boolean(text));
}

function rotaAtual() {
  const rota = window.location.hash;
  return PAGINAS[rota] ? rota : null;
}

function rotaPadrao() {
  if (sessao.papel === 'ADMIN') return '#/admin/usuarios';
  if (sessao.papel === 'USUARIO') return '#/user/licenca';
  return '#/login';
}

function navegar(rota) {
  if (window.location.hash !== rota) {
    window.location.hash = rota;
    return;
  }
  aplicarRota();
}

// `location.replace` prefixa a URL inteira com o fragmento, o que geraria
// "##/rota" e deixaria a rota fora do mapa. Prefira atribuir o hash.
function irPara(rota) {
  window.location.hash = rota;
}

function aplicarRota() {
  const pagina = PAGINAS[rotaAtual()];
  if (!pagina || !pagina.papeis.includes(sessao.papel)) {
    irPara(rotaPadrao());
    return;
  }

  $$('.view').forEach((view) => { view.hidden = view.dataset.view !== rotaAtual(); });
  $$('.sidebar-menu .nav-link[data-route]').forEach((link) => {
    link.classList.toggle('active', link.dataset.route === rotaAtual());
  });
  $('#page-eyebrow').textContent = pagina.eyebrow;
  $('#page-title').textContent = pagina.titulo;

  if (rotaAtual() === '#/admin/usuarios') loadUsers();
  if (rotaAtual() === '#/admin/editais') loadPremiumEditais('#admin-premium-editais', '#admin-premium-message', true);
  if (rotaAtual() === '#/admin/cadastro-editais') loadEditaisCadastrados();
  if (rotaAtual() === '#/admin/configuracoes') loadConfiguracoes();
  if (rotaAtual() === '#/admin/leads') loadLeads();
  if (rotaAtual() === '#/admin/editais-candidatos') loadEditaisCandidatos();
  if (rotaAtual() === '#/user/licenca') loadLicense();
  if (rotaAtual() === '#/user/editais') loadPremiumEditais('#premium-editais', '#premium-message');
}

function aplicarSessao() {
  const autenticado = sessao.papel !== 'ANONIMO';
  $('#menu-anonymous').hidden = autenticado;
  $('#menu-admin').hidden = sessao.papel !== 'ADMIN';
  $('#menu-user').hidden = sessao.papel !== 'USUARIO';
  $('#logout').hidden = !autenticado;
  $('#session-identity').hidden = !autenticado;
  if (autenticado) $('#session-identity-name').textContent = `${sessao.nome} · ${sessao.papel}`;
}

$('#login-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#login-message', '');
  const button = event.target.querySelector('button');
  button.disabled = true;
  try {
    const user = await api('/api/login', {method: 'POST', body: JSON.stringify({email: $('#login-email').value, senha: $('#login-password').value})});
    sessao = {papel: user.papel, nome: user.nome};
    aplicarSessao();
    navegar(user.papel === 'ADMIN' ? '#/admin/usuarios' : '#/user/licenca');
  } catch (error) {
    message('#login-message', error.message, true);
  } finally { button.disabled = false; }
});

$('#logout').addEventListener('click', async () => {
  try { await api('/api/logout', {method: 'POST'}); } finally {
    sessao = {papel: 'ANONIMO', nome: ''};
    aplicarSessao();
    navigateToLogin();
  }
});

function navigateToLogin() {
  if (window.location.hash === '#/login') {
    aplicarRota();
    return;
  }
  window.location.hash = '#/login';
}

$('#user-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#admin-message', '');
  const plan = $('#user-plan').value;
  try {
    await api('/api/admin/usuarios', {method: 'POST', body: JSON.stringify({nome: $('#user-name').value, email: $('#user-email').value, senha: $('#user-password').value, planoDias: plan === 'vitalicia' ? null : Number(plan)})});
    event.target.reset();
    message('#admin-message', 'Usuário cadastrado com sucesso.');
  } catch (error) { message('#admin-message', error.message, true); }
});

async function loadUsers() {
  const container = $('#users');
  message('#admin-list-message', 'Carregando usuários...');
  try {
    const users = await api('/api/admin/usuarios');
    container.replaceChildren();
    if (!users.length) {
      container.innerHTML = '<p class="history-empty">Nenhum usuário cadastrado.</p>';
      message('#admin-list-message', '');
      return;
    }
    users.forEach((user) => container.append(cartaoUsuario(user)));
    message('#admin-list-message', '');
  } catch (error) {
    message('#admin-list-message', error.message, true);
  }
}

function cartaoUsuario(user) {
  const item = document.createElement('article');
  item.className = 'card user-card mb-3';
  const body = document.createElement('div');
  body.className = 'card-body';
  const header = document.createElement('div');
  header.className = 'd-flex justify-content-between align-items-start gap-3';
  const identity = document.createElement('div');
  const name = document.createElement('h2');
  name.className = 'card-title h6 mb-1';
  name.textContent = user.nome;
  identity.append(name);
  const email = document.createElement('small');
  email.className = 'text-body-secondary';
  email.textContent = user.email;
  identity.append(email);
  header.append(identity, badge(user.plano_dias ? `${user.plano_dias} dias` : 'Padrão (365 dias)'));
  body.append(header);
  const meta = document.createElement('div');
  meta.className = 'user-meta mt-3';
  meta.append(badge(user.device_hash ? `Dispositivo: ${user.device_hash}` : 'Sem dispositivo'));
  if (!user.ativo) meta.append(badge('Inativo'));
  if (user.device_hash && !user.liberado) {
    const release = document.createElement('button');
    release.className = 'btn btn-sm btn-primary';
    release.type = 'button';
    release.textContent = 'Liberar licença';
    release.onclick = async () => {
      release.disabled = true;
      try {
        await api(`/api/admin/usuarios/${user.id}/liberar`, {method: 'POST'});
        // A mensagem vem depois do recarregamento, que a limparia.
        await loadUsers();
        message('#admin-list-message', 'Licença liberada.');
      } catch (error) {
        message('#admin-list-message', error.message, true);
        release.disabled = false;
      }
    };
    meta.append(release);
  } else if (user.liberado) {
    meta.append(badge('Liberada'));
    if (user.valido_ate) {
      const vencida = new Date(user.valido_ate) <= new Date();
      meta.append(badge(`${vencida ? 'Expirada em' : 'Válida até'} ${new Date(user.valido_ate).toLocaleDateString('pt-BR')}`));
    }
    meta.append(botaoAcaoUsuario('Renovar licença', () => {
      if (!window.confirm(`Emitir uma nova licença para ${user.nome}?`)) return null;
      return api(`/api/admin/usuarios/${user.id}/renovar`, {method: 'POST', body: '{}'});
    }, 'Licença renovada.'));
  }
  if (user.device_hash) {
    meta.append(botaoAcaoUsuario('Trocar dispositivo', () => {
      const deviceCode = window.prompt('Novo código do dispositivo (22 caracteres). A licença do aparelho antigo continua válida offline até expirar.');
      if (!deviceCode) return null;
      return api(`/api/admin/usuarios/${user.id}/dispositivo`, {method: 'PUT', body: JSON.stringify({deviceCode})});
    }, 'Dispositivo trocado. Libere a nova licença.'));
  }
  const edit = document.createElement('button');
  edit.className = 'btn btn-sm btn-outline-secondary';
  edit.type = 'button';
  edit.textContent = 'Editar';
  edit.onclick = () => abrirEdicao(user);
  meta.append(edit);
  body.append(meta);
  item.append(body);
  return item;
}

/** Botão de ação do cartão; `executar` retorna `null` quando o admin desiste. */
function botaoAcaoUsuario(rotulo, executar, sucesso) {
  const botao = document.createElement('button');
  botao.className = 'btn btn-sm btn-outline-primary';
  botao.type = 'button';
  botao.textContent = rotulo;
  botao.onclick = async () => {
    botao.disabled = true;
    try {
      const pedido = executar();
      if (pedido === null) {
        botao.disabled = false;
        return;
      }
      await pedido;
      // A mensagem vem depois do recarregamento, que a limparia.
      await loadUsers();
      message('#admin-list-message', sucesso);
    } catch (error) {
      message('#admin-list-message', error.message, true);
      botao.disabled = false;
    }
  };
  return botao;
}

// Edição dos dados gerais do assinante -----------------------------------

let assinanteEmEdicao = null;

function abrirEdicao(user) {
  assinanteEmEdicao = user;
  $('#editar-nome').value = user.nome || '';
  $('#editar-email').value = user.email || '';
  $('#editar-senha').value = '';
  $('#editar-plano').value = user.plano_dias ? String(user.plano_dias) : 'vitalicia';
  $('#editar-ativo').checked = user.ativo !== false;
  message('#editar-message', '');
  bootstrap.Modal.getOrCreateInstance(document.querySelector('#editar-assinante')).show();
}

$('#editar-salvar').addEventListener('click', async () => {
  if (!assinanteEmEdicao) return;
  const botao = $('#editar-salvar');
  botao.disabled = true;
  message('#editar-message', '');
  try {
    const plano = $('#editar-plano').value;
    await api(`/api/admin/usuarios/${assinanteEmEdicao.id}`, {
      method: 'PUT',
      body: JSON.stringify({
        nome: $('#editar-nome').value,
        email: $('#editar-email').value,
        senha: $('#editar-senha').value,
        planoDias: plano === 'vitalicia' ? null : Number(plano),
        ativo: $('#editar-ativo').checked,
      }),
    });
    bootstrap.Modal.getOrCreateInstance(document.querySelector('#editar-assinante')).hide();
    // Recarrega primeiro: `loadUsers` limpa a mensagem da lista, então
    // anunciamos o sucesso depois, não antes.
    await loadUsers();
    message('#admin-list-message', 'Assinante atualizado.');
  } catch (error) {
    message('#editar-message', error.message, true);
  } finally {
    botao.disabled = false;
  }
});

function badge(texto, classeExtra = '') {
  const element = document.createElement('span');
  element.className = `badge text-bg-secondary${classeExtra ? ` ${classeExtra}` : ''}`;
  element.textContent = texto;
  return element;
}

// O catálogo já entrega o caminho com percent-encoding válido. Reescapar com
// `encodeURI` transformava "%20" em "%2520" e o proxy devolvia 404.
function caminhoAsset(caminho) {
  return caminho.startsWith('/') ? caminho : `/${caminho}`;
}

// Configurações do site --------------------------------------------------

async function loadConfiguracoes() {
  message('#config-message', 'Carregando configurações...');
  try {
    const configuracoes = await api('/api/admin/configuracoes');
    preencherConfiguracoes(configuracoes);
    message('#config-message', '');
  } catch (error) { message('#config-message', error.message, true); }
}

function preencherConfiguracoes(configuracoes) {
  $('#config-nome-site').value = configuracoes.nomeSite || '';
  $('#config-descricao').value = configuracoes.descricao || '';
  $('#config-contato-email').value = configuracoes.contatoEmail || '';
  $('#config-whatsapp').value = configuracoes.whatsapp || '';
  $('#config-rodape').value = configuracoes.rodape || '';
  $('#config-aviso').value = configuracoes.aviso || '';
  $('#config-tempo-sessao-horas').value = configuracoes.tempoSessaoHoras;
  $('#config-liberacao-automatica').checked = Boolean(configuracoes.liberacaoAutomatica);
  $('#config-manutencao').checked = Boolean(configuracoes.manutencao);
  $('#config-permitir-auto-cadastro').checked = Boolean(configuracoes.permitirAutoCadastro);

  const ativos = $('#config-planos-ativos');
  ativos.replaceChildren();
  const padrao = $('#config-dias-padrao-plano');
  padrao.replaceChildren();
  PLANOS.forEach((plano) => {
    const valor = plano.dias === null ? '' : String(plano.dias);
    const opcaoAtivo = document.createElement('option');
    opcaoAtivo.value = valor;
    opcaoAtivo.textContent = plano.rotulo;
    opcaoAtivo.selected = (configuracoes.planosAtivos || []).some(
      (dias) => String(dias ?? '') === valor,
    );
    ativos.append(opcaoAtivo);

    const opcaoPadrao = document.createElement('option');
    opcaoPadrao.value = valor;
    opcaoPadrao.textContent = plano.rotulo;
    opcaoPadrao.selected = (configuracoes.diasPadraoPlano ?? null) === plano.dias;
    padrao.append(opcaoPadrao);
  });
}

$('#config-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#config-message', '');
  const button = event.target.querySelector('button[type="submit"]');
  button.disabled = true;
  try {
    const planos = Array.from($('#config-planos-ativos').selectedOptions).map(
      (opcao) => (opcao.value === '' ? null : Number(opcao.value)),
    );
    const padraoValor = $('#config-dias-padrao-plano').value;
    const salvo = await api('/api/admin/configuracoes', {
      method: 'PUT',
      body: JSON.stringify({
        nomeSite: $('#config-nome-site').value,
        descricao: $('#config-descricao').value,
        contatoEmail: $('#config-contato-email').value,
        whatsapp: $('#config-whatsapp').value,
        rodape: $('#config-rodape').value,
        aviso: $('#config-aviso').value,
        planosAtivos: planos,
        diasPadraoPlano: padraoValor === '' ? null : Number(padraoValor),
        tempoSessaoHoras: Number($('#config-tempo-sessao-horas').value),
        liberacaoAutomatica: $('#config-liberacao-automatica').checked,
        manutencao: $('#config-manutencao').checked,
        permitirAutoCadastro: $('#config-permitir-auto-cadastro').checked,
      }),
    });
    preencherConfiguracoes(salvo);
    message('#config-message', 'Configurações salvas.');
  } catch (error) {
    message('#config-message', error.message, true);
  } finally { button.disabled = false; }
});

$('#config-recarregar').addEventListener('click', () => loadConfiguracoes());

// Cadastro de editais -----------------------------------------------------

let editalEmEdicao = null; // id do edital sendo editado, ou null (criação)
let editaisCadastradosCache = [];

$('#edital-form').addEventListener('submit', async (event) => {
  event.preventDefault();
  message('#edital-message', '');
  const button = event.target.querySelector('button[type="submit"]');
  button.disabled = true;
  try {
    const corpo = JSON.stringify({
      titulo: $('#edital-titulo').value,
      orgao: $('#edital-orgao').value,
      banca: $('#edital-banca').value,
      cargo: $('#edital-cargo').value,
      ano: $('#edital-ano').value,
      salario: $('#edital-salario').value,
      materias: $('#edital-materias').value,
      descricao: $('#edital-descricao').value,
      pasta: $('#edital-pasta').value,
      arquivo: $('#edital-arquivo').value,
      imagem: $('#edital-imagem').value,
      premium: $('#edital-premium').checked,
    });
    const salvo = editalEmEdicao
      ? await api(`/api/admin/editais/${encodeURIComponent(editalEmEdicao)}`, {method: 'PUT', body: corpo})
      : await api('/api/admin/editais', {method: 'POST', body: corpo});
    cancelarEdicaoEdital();
    message('#edital-message', `Edital salvo: ${salvo.id}`);
    await loadEditaisCadastrados();
  } catch (error) {
    message('#edital-message', error.message, true);
  } finally { button.disabled = false; }
});

$('#edital-form-cancelar').addEventListener('click', () => cancelarEdicaoEdital());

function cancelarEdicaoEdital() {
  editalEmEdicao = null;
  $('#edital-form').reset();
  $('#edital-premium').checked = false;
  $('#edital-form-submit').textContent = 'Cadastrar edital';
  $('#edital-form-cancelar').hidden = true;
}

function editarEdital(edital) {
  editalEmEdicao = edital.id;
  $('#edital-titulo').value = edital.titulo || '';
  $('#edital-orgao').value = edital.orgao || '';
  $('#edital-banca').value = edital.banca || '';
  $('#edital-cargo').value = edital.cargo || '';
  $('#edital-ano').value = edital.ano || '';
  $('#edital-salario').value = edital.salario || '';
  $('#edital-materias').value = edital.materias || '';
  $('#edital-descricao').value = edital.descricao || '';
  $('#edital-pasta').value = edital.pasta || '';
  $('#edital-arquivo').value = edital.arquivo || '';
  $('#edital-imagem').value = edital.imagem || '';
  $('#edital-premium').checked = !!edital.premium;
  $('#edital-form-submit').textContent = 'Salvar edição';
  $('#edital-form-cancelar').hidden = false;
  $('#edital-titulo').scrollIntoView({behavior: 'smooth', block: 'center'});
}

async function loadEditaisCadastrados() {
  message('#edital-list-message', 'Carregando editais...');
  try {
    editaisCadastradosCache = await api('/api/admin/editais');
    renderEditaisCadastrados();
    message('#edital-list-message', `${editaisCadastradosCache.length} edital(is) cadastrado(s).`);
  } catch (error) {
    message('#edital-list-message', error.message, true);
  }
}

function renderEditaisCadastrados() {
  const container = $('#edital-cadastrados');
  const termo = ($('#edital-busca').value || '').trim().toLowerCase();
  const editais = termo
    ? editaisCadastradosCache.filter((e) =>
        [e.titulo, e.orgao, e.cargo].some((v) => (v || '').toLowerCase().includes(termo)))
    : editaisCadastradosCache;
  container.replaceChildren();
  if (!editais.length) {
    container.innerHTML = `<p class="history-empty">${termo ? 'Nenhum edital corresponde à busca.' : 'Nenhum edital cadastrado.'}</p>`;
    return;
  }
  editais.forEach((edital) => container.append(cartaoEditalCadastrado(edital)));
}

$('#edital-busca').addEventListener('input', () => renderEditaisCadastrados());

function cartaoEditalCadastrado(edital) {
  const item = document.createElement('article');
  item.className = 'card user-card mb-3';
  const body = document.createElement('div');
  body.className = 'card-body';
  const header = document.createElement('div');
  header.className = 'd-flex justify-content-between align-items-start gap-3';
  const identity = document.createElement('div');
  const titulo = document.createElement('h2');
  titulo.className = 'card-title h6 mb-1';
  titulo.textContent = edital.titulo;
  identity.append(titulo);
  const identificador = document.createElement('small');
  identificador.className = 'text-body-secondary font-monospace';
  identificador.textContent = edital.id;
  identity.append(identificador);
  header.append(identity, badge(edital.premium ? 'Premium' : 'Gratuito'));
  body.append(header);

  const meta = document.createElement('div');
  meta.className = 'user-meta mt-2 mb-3';
  [edital.orgao, edital.banca, edital.ano, edital.pasta]
    .filter(Boolean)
    .forEach((valor) => meta.append(badge(valor)));
  body.append(meta);

  const remover = document.createElement('button');
  remover.className = 'btn btn-sm btn-outline-danger';
  remover.type = 'button';
  remover.textContent = 'Excluir';
  remover.onclick = async () => {
    remover.disabled = true;
    try {
      await api(`/api/admin/editais/${encodeURIComponent(edital.id)}`, {method: 'DELETE'});
      message('#edital-list-message', 'Edital excluído.');
      await loadEditaisCadastrados();
    } catch (error) {
      message('#edital-list-message', error.message, true);
      remover.disabled = false;
    }
  };
  const editar = document.createElement('button');
  editar.className = 'btn btn-sm btn-outline-secondary me-2';
  editar.type = 'button';
  editar.textContent = 'Editar';
  editar.onclick = () => editarEdital(edital);
  body.append(editar, remover);
  item.append(body);
  return item;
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
  $('#device-empty').hidden = true;
  $('#device-result').hidden = false;
  const result = $('#device-result');
  result.replaceChildren();
  const title = document.createElement('p');
  title.innerHTML = '<strong>Dispositivo registrado</strong>';
  result.append(title);
  const device = document.createElement('p');
  device.className = 'font-monospace';
  device.textContent = license.device_hash;
  result.append(device);
  if (!license.codigo) {
    const pending = document.createElement('p');
    pending.textContent = 'Aguardando liberação pelo administrador.';
    result.append(pending);
    return;
  }
  const label = document.createElement('p');
  label.textContent = 'Licença emitida:';
  result.append(label);
  const code = document.createElement('textarea');
  code.className = 'form-control font-monospace';
  code.readOnly = true;
  code.rows = 3;
  code.value = license.codigo;
  result.append(code);
  const validity = document.createElement('p');
  validity.className = 'mt-2';
  validity.textContent = `Validade: ${license.valido_ate ? new Date(license.valido_ate).toLocaleDateString('pt-BR') : 'Não informada'}`;
  result.append(validity);
}

async function loadPremiumEditais(listaSeletor, mensagemSeletor, administrativo = false) {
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
    editais.forEach((edital) => container.append(cartaoEdital(edital, mensagemSeletor, administrativo)));
    message(mensagemSeletor, '');
  } catch (error) { message(mensagemSeletor, error.message, true); }
}

function cartaoEdital(edital, mensagemSeletor, administrativo) {
  const card = document.createElement('article');
  card.className = 'card edital-card mb-3';

  if (edital.imagem) {
    const media = document.createElement('img');
    media.className = 'card-img-top';
    media.src = caminhoAsset(edital.imagem);
    media.alt = '';
    media.loading = 'lazy';
    media.decoding = 'async';
    media.onerror = () => media.replaceWith(rotuloEdital(edital));
    card.append(media);
  } else {
    card.append(rotuloEdital(edital));
  }

  const body = document.createElement('div');
  body.className = 'card-body';
  const titulo = document.createElement('h2');
  titulo.className = 'card-title h6';
  titulo.textContent = edital.titulo || edital.orgao || 'Edital Premium';
  body.append(titulo);
  if (edital.cargo) {
    const cargo = document.createElement('p');
    cargo.className = 'card-subtitle';
    cargo.textContent = edital.cargo;
    body.append(cargo);
  }

  const meta = document.createElement('div');
  meta.className = 'user-meta mb-3';
  [edital.banca, edital.orgao, edital.ano].filter(Boolean).forEach((valor) => meta.append(badge(valor)));
  if (meta.childElementCount) body.append(meta);

  const send = document.createElement('button');
  send.className = 'btn btn-sm btn-primary';
  send.type = 'button';
  send.textContent = administrativo ? 'Enviar para assinante' : 'Enviar ao aplicativo';
  send.onclick = () => {
    if (administrativo) {
      abrirEnvioParaAssinante(edital);
      return;
    }
    window.location.assign(`cronoseditais://premium?id=${encodeURIComponent(edital.id)}`);
    message(mensagemSeletor, 'Abrindo Cronos Edital. Instale ou atualize o aplicativo para receber o edital.');
  };
  body.append(send);
  card.append(body);
  return card;
}

async function abrirEnvioParaAssinante(edital) {
  editalParaNotificacao = edital;
  $('#notificacao-edital-titulo').textContent = edital.titulo || edital.orgao;
  const seletor = $('#notificacao-destinatario');
  seletor.replaceChildren();
  try {
    const usuarios = await api('/api/admin/usuarios');
    const elegiveis = usuarios.filter((usuario) => usuario.ativo && usuario.liberado && usuario.ativa && usuario.valido_ate && new Date(usuario.valido_ate) > new Date());
    elegiveis.forEach((usuario) => {
      const opcao = document.createElement('option');
      opcao.value = usuario.id;
      opcao.textContent = `${usuario.nome} · ${usuario.email}`;
      seletor.append(opcao);
    });
    message('#notificacao-message', elegiveis.length ? '' : 'Nenhum assinante elegível.');
    bootstrap.Modal.getOrCreateInstance($('#enviar-notificacao-edital')).show();
  } catch (error) { message('#admin-premium-message', error.message, true); }
}

$('#notificacao-enviar').addEventListener('click', async () => {
  const usuarioId = $('#notificacao-destinatario').value;
  if (!editalParaNotificacao || !usuarioId) return;
  const botao = $('#notificacao-enviar');
  botao.disabled = true;
  try {
    await api(`/api/admin/usuarios/${encodeURIComponent(usuarioId)}/notificacoes-editais`, {
      method: 'POST', body: JSON.stringify({editalId: editalParaNotificacao.id}),
    });
    bootstrap.Modal.getOrCreateInstance($('#enviar-notificacao-edital')).hide();
    message('#admin-premium-message', 'Notificação enviada ao assinante.');
  } catch (error) { message('#notificacao-message', error.message, true); }
  finally { botao.disabled = false; }
});

function rotuloEdital(edital) {
  const fallback = document.createElement('div');
  fallback.className = 'card-img-top d-flex align-items-center justify-content-center bg-body-secondary edital-fallback';
  fallback.textContent = edital.orgao || edital.ano || 'Edital Premium';
  return fallback;
}

window.addEventListener('hashchange', aplicarRota);

// Leads de Marketing -------------------------------------------------------

async function loadLeads() {
  const container = $('#leads');
  message('#leads-message', 'Carregando leads...');
  try {
    const leads = await api('/api/admin/leads');
    container.replaceChildren();
    if (!leads.length) {
      container.innerHTML = '<p class="history-empty">Nenhum cadastro ainda.</p>';
      message('#leads-message', '');
      return;
    }
    leads.forEach((lead) => container.append(cartaoLead(lead)));
    message('#leads-message', `${leads.length} cadastro(s).`);
  } catch (error) {
    message('#leads-message', error.message, true);
  }
}

function cartaoLead(lead) {
  const item = document.createElement('article');
  item.className = 'card user-card mb-3';
  const body = document.createElement('div');
  body.className = 'card-body';
  const header = document.createElement('div');
  header.className = 'd-flex justify-content-between align-items-start gap-3';
  const identity = document.createElement('div');
  const name = document.createElement('h2');
  name.className = 'card-title h6 mb-1';
  name.textContent = lead.nome;
  identity.append(name);
  const email = document.createElement('small');
  email.className = 'text-body-secondary';
  email.textContent = lead.email;
  identity.append(email);
  header.append(identity, badge(new Date(lead.criado_em).toLocaleDateString('pt-BR')));
  body.append(header);
  const meta = document.createElement('div');
  meta.className = 'user-meta mt-3';
  meta.append(badge(lead.whatsapp));
  if (lead.origem) meta.append(badge(lead.origem));
  body.append(meta);
  item.append(body);
  return item;
}

// Fila de editais candidatos -------------------------------------------

let editaisCandidatosCache = [];

async function loadEditaisCandidatos() {
  const stats = $('#editais-candidatos-stats');
  message('#editais-candidatos-message', 'Carregando fila...');
  try {
    editaisCandidatosCache = await api('/api/admin/editais-candidatos');
    renderEstatisticasCandidatos(stats, editaisCandidatosCache);
    renderEditaisCandidatos();
  } catch (error) {
    message('#editais-candidatos-message', error.message, true);
  }
}

function renderEditaisCandidatos() {
  const container = $('#editais-candidatos');
  const termo = ($('#editais-candidatos-busca').value || '').trim().toLowerCase();
  const candidatos = termo
    ? editaisCandidatosCache.filter((c) =>
        [c.titulo, c.resumo].some((v) => (v || '').toLowerCase().includes(termo)))
    : editaisCandidatosCache;
  container.replaceChildren();
  if (!candidatos.length) {
    container.innerHTML = `<p class="history-empty">${termo ? 'Nenhum candidato corresponde à busca.' : 'Nenhum candidato pendente. O buscador roda a cada poucas horas.'}</p>`;
    message('#editais-candidatos-message', '');
    return;
  }
  candidatos.forEach((c) => container.append(cartaoCandidatoEdital(c)));
  message(
    '#editais-candidatos-message',
    termo
      ? `${candidatos.length} de ${editaisCandidatosCache.length} pendente(s) (filtrado).`
      : `${candidatos.length} pendente(s).`,
  );
}

$('#editais-candidatos-busca').addEventListener('input', () => renderEditaisCandidatos());

function renderEstatisticasCandidatos(container, candidatos) {
  const porFonte = {};
  candidatos.forEach((c) => {
    porFonte[c.fonte] = (porFonte[c.fonte] || 0) + 1;
  });
  const cores = ['bg-navy', 'bg-orange', 'bg-slate', 'bg-teal'];
  const caixas = [
    {valor: candidatos.length, rotulo: 'Pendentes', icone: 'bi-inboxes', cor: 'bg-orange'},
    ...Object.entries(porFonte).map(([fonte, total], i) => ({
      valor: total,
      rotulo: fonte.replace(/_/g, ' '),
      icone: 'bi-rss',
      cor: cores[(i + 1) % cores.length],
    })),
  ];
  container.replaceChildren();
  caixas.forEach((c) => {
    const box = document.createElement('div');
    box.className = `small-box ${c.cor}`;
    box.innerHTML = `
      <i class="bi ${c.icone} small-box-icon" aria-hidden="true"></i>
      <div class="small-box-value">${c.valor}</div>
      <div class="small-box-label">${c.rotulo}</div>
    `;
    container.append(box);
  });
}

function cartaoCandidatoEdital(candidato) {
  const item = document.createElement('article');
  item.className = 'card user-card candidate-card mb-3';
  const body = document.createElement('div');
  body.className = 'card-body';

  const header = document.createElement('div');
  header.className = 'd-flex justify-content-between align-items-start gap-3';
  const identity = document.createElement('div');
  const titulo = document.createElement('a');
  titulo.className = 'card-title h6 mb-1 d-block';
  titulo.href = candidato.link_fonte;
  titulo.target = '_blank';
  titulo.rel = 'noopener noreferrer';
  titulo.textContent = candidato.titulo;
  identity.append(titulo);
  if (candidato.resumo) {
    const resumo = document.createElement('small');
    resumo.className = 'text-body-secondary';
    resumo.textContent = candidato.resumo;
    identity.append(resumo);
  }
  header.append(identity, badge(candidato.fonte, 'badge-fonte'));
  body.append(header);

  const meta = document.createElement('div');
  meta.className = 'user-meta mt-3';
  if (candidato.publicado_em) meta.append(badge(candidato.publicado_em));
  meta.append(badge(new Date(candidato.criado_em).toLocaleDateString('pt-BR')));
  body.append(meta);

  const form = document.createElement('div');
  form.className = 'd-flex gap-2 mt-3 flex-wrap';
  const tituloInput = document.createElement('input');
  tituloInput.className = 'form-control form-control-sm';
  tituloInput.placeholder = 'Título final do edital';
  tituloInput.value = candidato.titulo;
  tituloInput.style.flex = '1 1 240px';
  const orgaoInput = document.createElement('input');
  orgaoInput.className = 'form-control form-control-sm';
  orgaoInput.placeholder = 'Órgão';
  orgaoInput.style.flex = '1 1 160px';
  form.append(tituloInput, orgaoInput);
  body.append(form);

  const acoes = document.createElement('div');
  acoes.className = 'd-flex gap-2 mt-3';
  const aprovar = document.createElement('button');
  aprovar.className = 'btn btn-sm btn-success';
  aprovar.textContent = 'Aprovar';
  aprovar.addEventListener('click', () => acaoCandidatoEdital(candidato.id, 'aprovar', {
    titulo: tituloInput.value.trim(),
    orgao: orgaoInput.value.trim(),
  }));
  const rejeitar = document.createElement('button');
  rejeitar.className = 'btn btn-sm btn-outline-danger';
  rejeitar.textContent = 'Rejeitar';
  rejeitar.addEventListener('click', () => acaoCandidatoEdital(candidato.id, 'rejeitar'));
  acoes.append(aprovar, rejeitar);
  body.append(acoes);

  item.append(body);
  return item;
}

async function acaoCandidatoEdital(id, acao, corpo = {}) {
  try {
    await api(`/api/admin/editais-candidatos/${id}/${acao}`, {method: 'POST', body: JSON.stringify(corpo)});
    await loadEditaisCandidatos();
  } catch (error) {
    message('#editais-candidatos-message', error.message, true);
  }
}

(async () => {
  try {
    const user = await api('/api/me');
    if (user.id && user.papel) sessao = {papel: user.papel, nome: user.nome};
  } catch (_) { sessao = {papel: 'ANONIMO', nome: ''}; }
  aplicarSessao();
  if (!window.location.hash) {
    irPara(rotaPadrao());
    return;
  }
  aplicarRota();
})();