# Controle de acesso operacional da licenciadora

Data: 2026-10-03
Issue: #19
Status: implementado e verificado em produção

## Objetivo

Definir quem pode emitir licenças no serviço público do Cronos Edital sem
quebrar o fluxo do assinante. O painel administrativo e a área do assinante
coexistem no mesmo host, `https://cronoseditais.vercel.app`, e a fronteira de
administração passa a ser o papel `ADMIN` da própria aplicação.

## Contexto e restrições

- O aplicativo usa esse host para `POST /api/login` e `GET /api/minha-licenca`,
  além de consultar `GET /catalog.json` e os arquivos referenciados pelo
  catálogo.
- A Vercel SSO Protection é aplicada por projeto. Habilitá-la bloquearia o
  catálogo, os arquivos e as APIs consumidos pelo aplicativo, portanto não é
  compatível com um host único.
- Decisão do responsável: um único projeto Vercel e um único domínio para
  administrador e assinante; os demais projetos foram excluídos.
- O catálogo e seus arquivos permanecem públicos e não exigem sessão.
- O painel administrativo deve adotar AdminLTE 4.10.0 e Bootstrap 5.3.8, ambos
  distribuídos localmente. AdminLTE é licenciado sob MIT.
- Nenhum segredo, token, URL de banco com credenciais ou senha será versionado,
  documentado em issue ou registrado em logs.

## Arquitetura

Um único projeto Vercel, `licenciadora`, executando em `SERVICE_MODE=combined`
com o alias `https://cronoseditais.vercel.app`. Segredos do projeto:
`DATABASE_URL`, `LICENCA_CHAVE_PRIVADA`, `ADMIN_EMAIL` e `ADMIN_SENHA`.

O modo `combined` atende as duas audiências na mesma instância. A consequência
deliberada é que a chave de emissão existe no mesmo processo que serve o
catálogo público; a segregação de infraestrutura é substituída por:

- sessão `HttpOnly`, `SameSite=Strict`, com expiração;
- verificação de papel no login e em cada rota protegida;
- `403` sem detalhe operacional para rota não autorizada;
- rotas administrativas inacessíveis a `USUARIO`, mesmo autenticado;
- rotas de assinante inacessíveis a `ADMIN`.

Matriz de rotas em `lib/politica_rotas.dart`:

| Rota | Acesso |
| --- | --- |
| `GET /catalog.json` | público |
| `GET` de arquivos/imagens premium com caminho validado | público |
| `/`, `/app.js`, `/styles.css`, `/vendor/**` | público |
| `POST /api/login` | anônimo; aceita `USUARIO` e `ADMIN` |
| `POST /api/logout`, `GET /api/me` | anônimo |
| `GET`/`POST /api/minha-licenca` | sessão `USUARIO` |
| `GET /api/meus-editais-premium` | sessão `USUARIO` ou `ADMIN` |
| `GET`/`POST /api/admin/usuarios` | sessão `ADMIN` |
| `PATCH /api/admin/usuarios/:id` | sessão `ADMIN` |
| `POST /api/admin/usuarios/:id/liberar` | sessão `ADMIN` |
| qualquer outra `/api/**` | negada |

Os modos `public` e `admin` permanecem implementados para operação local
isolada, mas não são usados em produção.

### Dados e sessões

A instância conecta ao mesmo Neon PostgreSQL. Cookies são `HttpOnly`,
`SameSite=Strict` e limitados ao host que os emitiu. Cada rota protegida
verifica o papel da sessão, independentemente da audiência.

## Interface administrativa

O bundle local em `web/vendor/` contém os artefatos minificados e licenciados do
AdminLTE 4.10.0 e do Bootstrap 5.3.8 (`dist/`), sem mapas de origem e sem
assets de demonstração. Não há CDN: a CSP do servidor é
`default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self';
frame-ancestors 'none'`.

A interface contém:

- cabeçalho (`app-header`) com alternador de sidebar, identidade do operador e
  saída;
- menu lateral (`app-sidebar`) com a marca e uma árvore por papel:
  Administração (Novo usuário, Usuários, Editais Premium) para `ADMIN`, Minha
  conta (Minha licença, Editais Premium) para `USUARIO` e Entrar para
  anônimo;
- `app-content-header` com o título da página e `app-content` com um card por
  área;
- navegação por hash (`#/admin/usuarios`, `#/user/licenca`, …), com guarda de
  papel no cliente que redireciona para a rota padrão do papel;
- estados acessíveis de carregamento, sucesso e erro.

O layout segue a estrutura do AdminLTE 4 (`app-wrapper`, `app-header`,
`app-sidebar`, `app-main`, `app-content-header`, `app-content`, `app-footer`),
com o botão de recolher da sidebar via `data-lte-toggle="sidebar"` e a árvore do
menu via `data-lte-toggle="treeview"`. O `styles.css` ficou restrito às cores e
a poucos ajustes; grid, cards, formulários e menu são os do Bootstrap e do
AdminLTE.

O `@import` de Google Fonts foi removido; a tipografia usa a pilha de fontes do
sistema.

## Tratamento de erros

- `SERVICE_MODE` ausente ou inválido impede a inicialização.
- Em `admin` e `combined`, chave privada, banco e credenciais administrativas
  ausentes impedem a inicialização.
- Em `public`, uma chave privada definida é falha de configuração e impede a
  inicialização.
- Uma rota proibida retorna negação sem revelar detalhe operacional.
- Logs não incluem corpo de login, cookie de sessão, chave, senha ou URL de
  conexão.

## Testes e verificação

Testes automatizados em `tool/licenciadora/test` validam:

1. matriz de rota por `SERVICE_MODE`, incluindo o modo único `combined`;
2. aceitação de `USUARIO` e rejeição de `ADMIN` no modo público, e o inverso no
   administrativo;
3. exigência de sessão e papel em cada rota administrativa;
4. negação de APIs desconhecidas antes da verificação de papel;
5. configuração por modo e recusa de chave de assinatura no modo público;
6. painel referenciando apenas assets locais, sem CDN, com CSP compatível com as
   imagens inline do AdminLTE e com o proxy de editais fora de `/vendor/`;
7. análise Dart e testes da licenciadora passam na imagem de CI.

Verificado em produção antes de encerrar a issue:

- `GET /` e os quatro assets de `/vendor/` respondem 200 no alias público;
- `GET /catalog.json` responde 200 com 113 editais e sem cookie;
- CSP servida sem `style-src` externo e sem Google Fonts;
- projeto Vercel único, com o alias apontando para o deployment corrente.

## Não objetivos

- Alterar o contrato de token Ed25519 aceito pelo aplicativo.
- Trocar Neon, produto de assinatura ou autenticação dos assinantes.
- Tornar catálogo, arquivos ou imagens privados.
- Implementar MFA próprio no aplicativo.
- Manter um segundo projeto Vercel apenas para separar o painel.