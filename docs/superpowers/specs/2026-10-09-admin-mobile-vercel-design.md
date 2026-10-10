# APK Administrativo Flutter na Vercel — Design

## Objetivo

Restaurar e versionar o aplicativo Android administrativo em Flutter, distribuído internamente como APK, para operar exclusivamente contra `https://cronoseditais.vercel.app`.

## Contexto e causa

O aplicativo Kotlin anterior existiu somente em um diretório temporário e não foi commitado. A implementação usava `https://fedora.tail14818a.ts.net` como `AdminEndpoint.defaultUrl` e uma política que recusava hosts públicos. O diretório temporário foi removido, e não há commit ou objeto Git recuperável contendo `tool/admin-mobile/`.

O painel, as rotas administrativas e a API de assinantes agora são servidos pelo mesmo projeto Vercel em `SERVICE_MODE=combined`. Portanto o cliente administrativo precisa aceitar exclusivamente a origem canônica da Vercel, e não uma URL configurável por operador.

## Arquitetura

O módulo independente `tool/admin-mobile/` será um projeto Flutter com destino Android e identidade própria `com.cronoseditais.admin`. A UI usa Material 3, `ChangeNotifier` como ViewModel e repositório/serviço HTTP separados. Ele se comunica por HTTPS somente com `https://cronoseditais.vercel.app`, usando as rotas administrativas existentes e uma sessão por cookie.

O cliente não acessa Neon/PostgreSQL diretamente, não contém chave de licenciamento e não armazena senha. O servidor Vercel continua sendo o único componente que aplica autenticação, autorização `ADMIN`, persistência e emissão de licenças.

## Segurança e contrato de origem

- A origem administrativa é uma constante: `https://cronoseditais.vercel.app`.
- Não existe tela nem preferência para trocar endpoint.
- Qualquer URL fora da origem exata deve ser recusada antes de criar o cliente HTTP, incluindo `localhost`, IPs, Tailscale, outros hosts HTTPS, HTTP, paths, query, fragment e userinfo.
- O cliente só persiste o valor do cookie `sessao` em armazenamento protegido; a senha fica somente na memória durante o login.
- Corpo de erro, cookie, token, credencial, `DATABASE_URL` e `LICENCA_CHAVE_PRIVADA` não podem aparecer em interface, logs, fontes ou APK.
- O aplicativo deve enviar somente o cookie `sessao`, sem repetir atributos de `Set-Cookie`.

## Fluxos

1. Na abertura, o app cria o cliente para a origem canônica e verifica a sessão atual em rota segura.
2. Sem sessão válida, exibe login administrativo e faz `POST /api/login`.
3. Com sessão de papel `ADMIN`, carrega as rotas administrativas existentes para usuários, licenças, configurações, editais e notificações.
4. Um `401` remove a sessão local e retorna ao login. Um `403` mostra mensagem genérica de acesso negado. Falhas de rede mostram mensagem recuperável sem corpo remoto.
5. O logout chama `POST /api/logout` e remove o cookie local.

## Recuperação do módulo

A restauração deve partir das interfaces e rotas efetivamente existentes no projeto atual, não de código copiado cegamente da transcrição da conversa. O módulo será criado e versionado em `tool/admin-mobile/`, com `pubspec.yaml` próprio, camadas `data`, `domain` e `ui`, e testes Flutter. O projeto Flutter principal não será alterado.

## Testes e verificação

- Testes unitários para a origem canônica permitida e toda variação proibida.
- Testes de cliente HTTP injetável para login, extração/envio do cookie `sessao`, logout e mapeamento seguro de erros.
- Testes de contrato para rotas administrativas consultadas pelo cliente, baseados nos handlers atuais da licenciadora.
- `flutter test`, `flutter analyze` e `flutter build apk --debug` no módulo Flutter.
- Inspeção do APK: package, assinatura quando aplicável e ausência dos nomes de segredos proibidos.
- Smoke test remoto não autenticado: `GET /api/me` deve responder JSON com HTTP 200; rota administrativa sem sessão deve responder HTTP 401.

## Critérios de aceite

- O repositório contém `tool/admin-mobile/`; o módulo Flutter possui `pubspec.yaml` e compila sem depender do app Flutter principal.
- A origem compilada é exatamente `https://cronoseditais.vercel.app`.
- Não há suporte residual a endpoint Tailscale, HTTP, loopback, LAN ou host público alternativo.
- Login, persistência de sessão, logout e o bloqueio de sessão inválida são testados.
- O APK debug é compilado e passa pelo scanner de segredos.
- Nenhum segredo de infraestrutura ou credencial administrativa entra no Git ou no APK.
