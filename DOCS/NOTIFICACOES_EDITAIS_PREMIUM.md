# Notificações de editais Premium

## Objetivo

Permitir que um administrador escolha um assinante elegível na tela de
Editais Premium e envie uma notificação persistente para o dispositivo já
vinculado a ele. O assinante vê uma caixa de notificações no aplicativo,
com itens não lidos e histórico; ao abrir um item, o aplicativo marca a
notificação como lida e abre a biblioteca Premium filtrada para aquele
edital.

A notificação não abre automaticamente o aplicativo, não depende de push e
continua disponível quando o dispositivo ficou offline.

## Estado atual e causa

O botão atual `Enviar ao aplicativo` apenas navega o navegador que executa o
painel para `cronoseditais://premium?id=<id>`. Ele portanto abre o app no
dispositivo do administrador, sem selecionar assinante, persistir uma
entrega ou alcançar outro aparelho.

O painel já associa no máximo um dispositivo a cada assinante e emite uma
licença Ed25519 vinculada ao seu código. O app guarda o token de licença
ativo localmente, mas não há tabela, API ou interface de fila de entregas.

## Limites e decisões

- Entrega é uma caixa de entrada no app, consultada ao iniciar e ao voltar ao
  primeiro plano. Não haverá Firebase Cloud Messaging nesta fase.
- O administrador só pode escolher assinante `USUARIO` ativo, com dispositivo
  vinculado, liberado e licença ativa ainda válida.
- Uma notificação é vinculada ao dispositivo, não apenas ao usuário; não se
  transfere se o dispositivo for trocado.
- O app autentica a leitura e a marcação usando o token Ed25519 já armazenado
  e o código do dispositivo. O serviço compara o token com a licença ativa
  persistida para aquele dispositivo. Código de dispositivo isolado nunca é
  uma credencial da fila.
- A fila armazena uma cópia de apresentação do edital (id, título e órgão)
  junto com a entrega. O catálogo ainda é a fonte para abrir o conteúdo.
- Notificações lidas permanecem no histórico. A primeira versão não terá
  exclusão nem reenvio automático.
- Se o edital sair do catálogo, a notificação continua no histórico e o app
  mostra indisponibilidade ao tentar abri-lo; não deve fingir que foi
  entregue conteúdo que não existe.

## Modelo de dados

Criar `notificacoes_editais` no PostgreSQL:

| Campo | Regra |
| --- | --- |
| `id` | `BIGSERIAL` primário |
| `usuario_id` | assinante destinatário, FK `usuarios` |
| `dispositivo_id` | dispositivo destinatário, FK `dispositivos` |
| `edital_id` | identificador validado no catálogo |
| `titulo` | snapshot de apresentação |
| `orgao` | snapshot de apresentação, pode ser vazio |
| `criado_em` | `TIMESTAMPTZ` |
| `lido_em` | `TIMESTAMPTZ`, nulo enquanto não lida |

Índices: `(dispositivo_id, criado_em DESC)` para a caixa de entrada e
`(dispositivo_id) WHERE lido_em IS NULL` para o contador de não lidas.

## APIs

### Administração

`POST /api/admin/usuarios/:usuarioId/notificacoes-editais`

Corpo: `{ "editalId": "..." }`.

A rota exige sessão `ADMIN`, valida o formato do id, procura o edital no
catálogo normalizado e confirma que o destinatário é elegível. Em seguida
insere a notificação com o dispositivo do assinante e devolve o item criado.
Não aceita id de dispositivo enviado pelo navegador.

### Dispositivo

`GET /api/dispositivo/notificacoes-editais`

Devolve a lista do dispositivo em ordem decrescente e o total de não lidas.
Exige `Authorization: Bearer <token-da-licenca>` e `X-Device-Code`. O servidor
confere ambos contra a licença ativa e não expirada da mesma linha de
dispositivo.

`PATCH /api/dispositivo/notificacoes-editais/:id/lida`

Usa a mesma autenticação e atualiza somente item pertencente ao dispositivo
autenticado. A operação é idempotente: repetir a leitura não muda o horário
original nem retorna acesso a item de outro aparelho.

Essas rotas precisam constar explicitamente em `politica_rotas.dart`; rotas
API desconhecidas continuam negadas.

## Painel administrativo

Na grade de Editais Premium, o botão administrativo passa a ser `Enviar para
assinante`. Ele abre modal com lista de assinantes elegíveis, identificados por
nome, e-mail e código parcialmente mascarado do dispositivo. A confirmação
chama a rota administrativa e mostra sucesso apenas depois da resposta.

A área do assinante no navegador conserva o botão atual de abrir o próprio
aplicativo; ela não pode escolher outra pessoa.

## Aplicativo Flutter

Criar serviço de notificações separado do catálogo e do licenciamento. Ele lê
o token de licença e o código do dispositivo de `OfflineLicenseService`, chama
a fila pelo host HTTPS já permitido do painel e mantém estado carregando,
lista, contador e erro transitório.

A aplicação consulta a caixa depois da inicialização da licença e quando o
ciclo de vida retorna a `resumed`. Sem rede, exibe a última lista local ou uma
mensagem de atualização indisponível e não altera itens pendentes.

Adicionar área `Notificações` acessível da tela inicial, com badge de não
lidas. Cada item exibe título, órgão, data e estado. Ao tocar:

1. solicita a marcação como lida;
2. atualiza a interface local;
3. abre `TelaEditaisPremium(buscaInicial: editalId)`.

Se a busca não encontrar o edital, o item permanece lido no histórico e a UI
informa que o edital não está mais disponível.

## Testes e aceitação

### Painel/servidor

- só `ADMIN` cria entrega;
- destinatário sem dispositivo, licença inativa, expirada ou usuário inativo é
  recusado;
- edital inexistente ou malformado é recusado;
- criação persiste o snapshot e o dispositivo selecionado;
- token de outra licença, código diferente e item de outro dispositivo são
  recusados;
- leitura é idempotente e contador diminui apenas uma vez;
- a política de rotas permite somente os métodos e papéis definidos.

### App

- cliente envia token e código apenas para a raiz HTTPS permitida;
- caixa mostra itens, contador e histórico;
- atualizar sem rede não apaga estado local;
- tocar em item marca como lido e navega com o id correto;
- resposta 401/403 não é tratada como caixa vazia.

### Operação

- testes próprios de `tool/licenciadora/`: `dart format`, `dart analyze` e
  `dart test` na imagem de CI;
- testes Flutter, formatador da imagem de CI e análise do repositório raiz;
- deploy Vercel em produção somente após os testes; conferir `GET /catalog.json`
  sem credenciais e as rotas protegidas com respostas de autorização esperadas.

## Fora de escopo

- push notification, FCM, notificações do sistema e entrega com o app fechado;
- múltiplos dispositivos por assinante;
- exclusão, expiração ou reenvio de notificações;
- alteração da autoridade Premium: a licença Ed25519 local continua sendo a
  única concessão de acesso Premium.

## Decisões de entrega e validação

Implementado em `feat/notificacoes-editais-premium`, sobre a especificação
deste documento e o plano `DOCS/PLAN_NOTIFICACOES_EDITAIS_PREMIUM.md`.

Duas divergências em relação ao texto original, decididas durante a
implementação:

1. **Falha de sincronização é sinalizada, não lançada.** A especificação diz
   que 401/403 "não é tratada como caixa vazia". A implementação vai além:
   `NotificacoesEditaisService.carregar()` nunca lança por erro de rede ou de
   autorização — devolve o histórico preservado com
   `CaixaNotificacoes.erroDeSincronizacao = true`, e a tela mostra a faixa
   "Mostrando o histórico salvo". Só uma caixa vazia legítima continua
   significando ausência de entregas. `marcarComoLida()` continua lançando:
   ali a falha precisa ser visível no toque, porque navegar como se tivesse
   sido lido apagaria o registro.
2. **Sincronização no ciclo de vida mora em `CronosEditalApp`.**
   `_CronosEditalAppState` é `WidgetsBindingObserver` e sincroniza em
   `resumed`; a primeira carga acontece em `_inicializarAplicacao()`, depois
   de `OfflineLicenseService.initialize()`. Sem licença ativa o serviço não
   toca a rede, então um usuário Free não gasta requisição.

O `activeToken()` foi mantido como única forma de o app obter o token: ele
revalida assinatura, expiração e vínculo com o dispositivo antes de devolver,
e a interface nunca recebe o valor.

### Verificação executada

Licenciadora, na imagem `henrique/flutter-android-ci:3.44.9-android-sdk`
(Dart 3.12.2):

- `dart format --output=none --set-exit-if-changed .` — 0 alterado;
- `dart analyze --fatal-warnings --fatal-infos` — sem problemas;
- `dart test` — 78 aprovados (1 ignorado sem `TEST_DATABASE_URL`);
- `dart test test/banco_licencas_test.dart` contra PostgreSQL 16 efêmero com
  `ssl=on` e `sslmode=require` — 3 aprovados.

Aplicativo, na mesma imagem:

- `dart format` idempotente nos 15 arquivos alterados do diff — 0 alterado;
- `flutter analyze --fatal-warnings --fatal-infos` — sem problemas;
- `flutter test` — 196 aprovados.

Fluxo ponta a ponta, com usuário, dispositivo e licença de teste contra o
PostgreSQL efêmero: entrega criada, caixa com `unreadCount=1`, marcação como
lida e `unreadCount=0`. Token de outra licença e código de outro dispositivo
foram recusados com `StateError`. A política de rotas foi exercitada nos três
modos: o envio administrativo só existe em `admin`/`combined`, as rotas de
dispositivo só em `public`/`combined`, e rotas desconhecidas ou métodos não
previstos continuam negados.

### Riscos residuais

- A validação de fluxo usou banco e credenciais de teste. Não houve deploy em
  produção nem verificação pós-deploy: `/catalog.json` e as rotas protegidas
  continuam sem confirmação no ambiente Vercel.
- O cache local é um JSON único em `SharedPreferences`
  (`notificacoes_editais_cache_v1`). Ele é por dispositivo, mas não é
  versionado por esquema; uma mudança de formato precisa ler a versão antes
  de descartar o valor.
- O painel envia com base em `GET /api/admin/usuarios` filtrado no navegador.
  A elegibilidade é reconfirmada no servidor na criação, mas a lista exibida
  ao administrador pode ficar desatualizada entre a carga e o envio.
