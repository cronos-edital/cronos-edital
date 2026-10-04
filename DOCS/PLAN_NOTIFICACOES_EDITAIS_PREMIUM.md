# Notificações de Editais Premium — Plano de implementação

> **Para agentes:** SUBSKILL OBRIGATÓRIA: usar `superpowers:executing-plans` para implementar este plano tarefa a tarefa. Os passos usam caixas de seleção para acompanhamento.

**Objetivo:** permitir que o administrador envie um edital a um assinante elegível e que o app exiba uma caixa de notificações persistente vinculada ao dispositivo licenciado.

**Arquitetura:** o painel grava entregas no PostgreSQL por dispositivo. As APIs administrativas usam a sessão `ADMIN`; as APIs de dispositivo comparam o token de licença ativo, armazenado no app, e o código do dispositivo com a licença do mesmo dispositivo no banco. O Flutter sincroniza a caixa local no início/retomada e navega ao edital somente após o toque do usuário.

**Tecnologias:** Dart 3.12, Flutter, PostgreSQL/`postgres`, `http`, `shared_preferences`, Vercel Container e AdminLTE/Bootstrap local.

**Especificação:** `DOCS/NOTIFICACOES_EDITAIS_PREMIUM.md`

## Restrições globais

- Não usar FCM, push de sistema, múltiplos dispositivos, exclusão, expiração ou reenvio.
- A licença Ed25519 local continua sendo a única autoridade de Premium.
- O código do dispositivo isolado não autentica a fila; exigir token de licença ativo correspondente e código.
- O painel aceita somente assinante ativo, dispositivo liberado e licença ativa/não expirada.
- Rotas desconhecidas sob `/api/` continuam negadas por `politica_rotas.dart`.
- Não registrar token de licença, senha, connection string ou código completo de dispositivo em logs, testes ou UI administrativa.
- Formatar Dart com `henrique/flutter-android-ci:3.44.9-android-sdk` antes de publicar.

## Foco de revisão

- Token válido de outro dispositivo deve receber 401/403, jamais a fila alheia.
- Licença expirada ou revogada deve impedir tanto leitura quanto marcação de leitura.
- Envio duplicado do mesmo edital é permitido como duas entregas distintas; tocar em cada uma marca apenas sua própria linha.
- Falha de rede não apaga o cache local e 401/403 não é convertido em caixa vazia.
- Edital removido depois do envio permanece no histórico, mas a tentativa de abrir informa indisponibilidade.

---

### Tarefa 1: modelo PostgreSQL e regras de fila na licenciadora

**Arquivos:**
- Modificar: `tool/licenciadora/lib/banco_licencas.dart:62-128`
- Modificar: `tool/licenciadora/lib/banco_licencas.dart:208-417`
- Testar: `tool/licenciadora/test/banco_licencas_test.dart`

**Interfaces:**
- Produz `Future<List<Map<String, Object?>>> listarDestinatariosDeNotificacao()`.
- Produz `Future<Map<String, Object?>> criarNotificacaoEdital({required int usuarioId, required String editalId, required String titulo, required String orgao})`.
- Produz `Future<Map<String, Object?>> caixaDeNotificacoes({required String deviceCode, required String licenseToken})`.
- Produz `Future<Map<String, Object?>> marcarNotificacaoComoLida({required int notificationId, required String deviceCode, required String licenseToken})`.

- [ ] **Passo 1: escrever testes vermelhos para elegibilidade e isolamento por dispositivo**

Cobrir destinatário ativo/licenciado, usuário inativo, dispositivo não liberado, licença expirada, token de outra licença, código diferente e notificação de outro dispositivo.

- [ ] **Passo 2: executar os testes para confirmar falha**

Executar: `cd tool/licenciadora && dart test test/banco_licencas_test.dart`

Esperado: falha por métodos/tabela inexistentes.

- [ ] **Passo 3: adicionar `notificacoes_editais` e seus índices em `_inicializar()`**

Usar as colunas e índices da especificação. A consulta de autenticação deve comparar `dispositivos.device_hash`, `licencas.codigo`, `licencas.ativa` e `licencas.valido_ate > NOW()` para o mesmo dispositivo.

- [ ] **Passo 4: implementar as quatro interfaces da tarefa**

A criação busca o dispositivo do usuário dentro de transação e recusa destinatário inelegível. A caixa retorna `items` em ordem decrescente e `unreadCount`; a leitura é idempotente e só atualiza uma linha pertencente ao dispositivo autenticado.

- [ ] **Passo 5: executar os testes da tarefa**

Executar: `cd tool/licenciadora && dart test test/banco_licencas_test.dart`

Esperado: PASS.

- [ ] **Passo 6: commit**

```bash
git add tool/licenciadora/lib/banco_licencas.dart tool/licenciadora/test/banco_licencas_test.dart
git commit -m "feat(licenciadora): persistir fila por dispositivo"
```

### Tarefa 2: rotas autorizadas de entrega e caixa

**Arquivos:**
- Modificar: `tool/licenciadora/lib/politica_rotas.dart:57-128`
- Modificar: `tool/licenciadora/bin/ferramenta_gerar_licenca.dart:207-304`
- Testar: `tool/licenciadora/test/politica_rotas_test.dart`
- Criar: `tool/licenciadora/test/notificacoes_editais_api_test.dart`

**Interfaces:**
- Consome os métodos de `BancoLicencas` da Tarefa 1.
- Produz `POST /api/admin/usuarios/:usuarioId/notificacoes-editais` com `{editalId}`.
- Produz `GET /api/dispositivo/notificacoes-editais` e `PATCH /api/dispositivo/notificacoes-editais/:id/lida` autenticados por `Authorization` e `X-Device-Code`.

- [ ] **Passo 1: escrever testes vermelhos da política e dos contratos HTTP**

Verificar que só `ADMIN` cria, somente os métodos especificados são permitidos, id/corpo inválidos retornam 400, dispositivo não autenticado retorna 401/403 e o endpoint não aceita `usuarioId`/`deviceId` no corpo como destino.

- [ ] **Passo 2: executar testes vermelhos**

Executar: `cd tool/licenciadora && dart test test/politica_rotas_test.dart test/notificacoes_editais_api_test.dart`

Esperado: falha porque as rotas ainda são negadas ou ausentes.

- [ ] **Passo 3: declarar as rotas na política de acesso**

Criar predicados regex específicos e permitir apenas os métodos e papéis da especificação; manter fallback `denied`.

- [ ] **Passo 4: implementar handlers HTTP**

Para POST, carregar o edital por `editalId` do catálogo normalizado antes de persistir snapshot. Para GET/PATCH, extrair Bearer token e `X-Device-Code`, rejeitar ausentes e nunca retornar erro operacional detalhado em 403.

- [ ] **Passo 5: executar testes da tarefa**

Executar: `cd tool/licenciadora && dart test test/politica_rotas_test.dart test/notificacoes_editais_api_test.dart`

Esperado: PASS.

- [ ] **Passo 6: commit**

```bash
git add tool/licenciadora/lib/politica_rotas.dart tool/licenciadora/bin/ferramenta_gerar_licenca.dart tool/licenciadora/test
git commit -m "feat(licenciadora): expor fila autenticada de editais"
```

### Tarefa 3: seleção de assinante no painel administrativo

**Arquivos:**
- Modificar: `tool/licenciadora/web/index.html:387-498`
- Modificar: `tool/licenciadora/web/app.js:487-549`
- Modificar: `tool/licenciadora/web/styles.css` se a grade/modal exigir classe própria
- Testar: `tool/licenciadora/test/adminlte_assets_test.dart`
- Criar: `tool/licenciadora/test/painel_notificacoes_editais_test.dart`

**Interfaces:**
- Consome `GET /api/admin/usuarios` com estado de elegibilidade e POST administrativo da Tarefa 2.
- Produz `abrirEnvioParaAssinante(edital)` e modal com `<select id="notificacao-destinatario">`.

- [ ] **Passo 1: escrever teste vermelho do painel administrativo**

Garantir que a grade administrativa contém botão `Enviar para assinante`, modal de destino e chamada para `/api/admin/usuarios/<id>/notificacoes-editais`; garantir que a grade do assinante mantém apenas o deep link local.

- [ ] **Passo 2: executar o teste vermelho**

Executar: `cd tool/licenciadora && dart test test/painel_notificacoes_editais_test.dart`

Esperado: FAIL por ausência do modal e da ação administrativa.

- [ ] **Passo 3: implementar modal e ação administrativa**

Preencher seletor apenas com usuários retornados como elegíveis; mascarar o código do aparelho; desabilitar confirmação enquanto envia; renovar a lista e exibir sucesso apenas após 201.

- [ ] **Passo 4: executar o teste da tarefa**

Executar: `cd tool/licenciadora && dart test test/painel_notificacoes_editais_test.dart test/adminlte_assets_test.dart`

Esperado: PASS.

- [ ] **Passo 5: commit**

```bash
git add tool/licenciadora/web tool/licenciadora/test
git commit -m "feat(painel): selecionar assinante para edital premium"
```

### Tarefa 4: cliente e cache local de notificações Flutter

**Arquivos:**
- Modificar: `lib/servicos/offline_license.dart:81-143`
- Criar: `lib/servicos/notificacoes_editais_service.dart`
- Criar: `test/notificacoes_editais_service_test.dart`
- Modificar: `test/offline_license_test.dart`

**Interfaces:**
- Produz `Future<String?> OfflineLicenseService.activeToken()` sem expor token à UI.
- Produz `NotificacaoEdital`, `CaixaNotificacoes`, `NotificacoesEditaisService.carregar()` e `marcarComoLida(int id)`.
- O cliente usa `kPainelAssinanteUrl`, o cabeçalho `Authorization` com o token de licença ativo e `X-Device-Code`.

- [ ] **Passo 1: escrever testes vermelhos do cliente**

Cobrir URL HTTPS permitida, headers corretos, resposta com lista/contador, 401/403 como erro, preservação de cache na falha de rede e PATCH idempotente.

- [ ] **Passo 2: executar teste vermelho**

Executar: `flutter test test/notificacoes_editais_service_test.dart`

Esperado: falha por serviço e `activeToken()` inexistentes.

- [ ] **Passo 3: implementar acesso mínimo ao token ativo e o serviço**

`activeToken()` só devolve token que ainda passa pela verificação local. Persistir a última caixa em `SharedPreferences`; uma resposta autorizada substitui cache, falha mantém cache e erro separado.

- [ ] **Passo 4: executar testes do cliente**

Executar: `flutter test test/notificacoes_editais_service_test.dart test/offline_license_test.dart`

Esperado: PASS.

- [ ] **Passo 5: commit**

```bash
git add lib/servicos/offline_license.dart lib/servicos/notificacoes_editais_service.dart test/notificacoes_editais_service_test.dart test/offline_license_test.dart
git commit -m "feat(app): sincronizar notificacoes de editais"
```

### Tarefa 5: caixa de notificações e ciclo de vida no app

**Arquivos:**
- Criar: `lib/telas/tela_notificacoes_editais.dart`
- Modificar: `lib/main.dart:37-94`
- Modificar: `lib/telas/tela_inicial.dart`
- Criar: `test/tela_notificacoes_editais_test.dart`
- Modificar: `test/widget_test.dart` ou criar teste de integração de navegação

**Interfaces:**
- Consome `NotificacoesEditaisService` da Tarefa 4.
- Produz `TelaNotificacoesEditais` e entrada na tela inicial com badge de não lidas.

- [ ] **Passo 1: escrever testes vermelhos da caixa e navegação**

Cobrir contador, estado vazio, histórico lido/não lido, falha de sincronização preservando itens, toque que chama PATCH antes de navegar e indisponibilidade do edital sem remover histórico.

- [ ] **Passo 2: executar teste vermelho**

Executar: `flutter test test/tela_notificacoes_editais_test.dart`

Esperado: falha por tela/entrada inexistente.

- [ ] **Passo 3: implementar tela, badge e sincronização de ciclo de vida**

Registrar observador de ciclo de vida em `CronosEditalApp`; chamar sincronização após licença inicializada e em `resumed`. A tela não abre item automaticamente; seu toque marca como lido e navega para `TelaEditaisPremium(buscaInicial: editalId)`.

- [ ] **Passo 4: executar testes da tarefa**

Executar: `flutter test test/tela_notificacoes_editais_test.dart test/widget_test.dart`

Esperado: PASS.

- [ ] **Passo 5: commit**

```bash
git add lib/main.dart lib/telas/tela_inicial.dart lib/telas/tela_notificacoes_editais.dart test
git commit -m "feat(app): exibir caixa de notificacoes premium"
```

### Tarefa 6: validação completa e publicação

**Arquivos:**
- Modificar: `DOCS/NOTIFICACOES_EDITAIS_PREMIUM.md` somente para registrar decisão de entrega, validações e riscos residuais se a implementação divergir da especificação.
- Modificar: `graft/PROJECT_MEMORY.md` com interfaces finais e cobertura de testes.

**Interfaces:**
- Consome todas as tarefas anteriores.
- Produz branch publicada, MR e deploy Vercel verificado.

- [ ] **Passo 1: rodar verificações da licenciadora na imagem de CI**

Executar no diretório `tool/licenciadora`: `dart format --output=none --set-exit-if-changed .`, `dart analyze --fatal-warnings --fatal-infos` e `dart test` usando Dart 3.12.2 da imagem CI.

- [ ] **Passo 2: rodar verificações Flutter na imagem de CI**

Executar formatter nos Dart alterados, `flutter test` e `flutter analyze --fatal-warnings --fatal-infos` na raiz.

- [ ] **Passo 3: validar fluxo local sem credenciais de produção**

Com banco/credenciais de teste, criar uma entrega como ADMIN, consultar com licença e dispositivo corretos, marcar como lida, e demonstrar que código ou token divergentes falham.

- [ ] **Passo 4: atualizar documentação/memória e commit final**

```bash
git add DOCS/NOTIFICACOES_EDITAIS_PREMIUM.md graft/PROJECT_MEMORY.md
git commit -m "docs: registrar entrega de notificacoes premium"
```

- [ ] **Passo 5: publicar branch, abrir MR e aguardar CI**

Usar SSH para publicar. Criar MR descrevendo causa do deep link local, modelo autenticado da fila, testes e ausência deliberada de push. Só mesclar após pipeline verde.

- [ ] **Passo 6: deploy Vercel e validação pós-publicação**

Antes do deploy, listar projeto/variáveis apenas por nome. Depois de deploy de produção, fixar alias `cronoseditais.vercel.app`, confirmar `/catalog.json` sem credenciais e testar rotas protegidas sem token/sem sessão para 401/403. Não criar ou expor token de licença de produção durante a verificação.

## Auto-revisão

- Cobertura da especificação: Tarefas 1–2 cobrem dados, autenticação e APIs; Tarefa 3 cobre seleção administrativa; Tarefas 4–5 cobrem caixa, cache e navegação; Tarefa 6 cobre validação e publicação.
- Consistência: todas as interfaces usam `editalId`, `deviceCode`, token de licença e o mesmo recurso `notificacoes-editais`.
- Foco de revisão: os cinco riscos listados aparecem em Tarefas 1, 2, 4 e 5.
- Escopo: não adiciona push, múltiplos dispositivos, exclusão, expiração ou reenvio.
