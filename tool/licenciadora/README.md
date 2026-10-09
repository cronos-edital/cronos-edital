# Central de emissão de licenças

Painel privado para administrar licenças Ed25519 do Cronos Editais. Backend e
frontend rodam juntos; dados ficam em PostgreSQL externo com TLS.

Este é um pacote Dart independente dentro do repositório do aplicativo. Tem
`pubspec.yaml` próprio, então o build do app não a inclui e o
`flutter analyze`/`flutter test` do CI não a analisam. Rodar e testar a
licenciadora exige entrar nesta pasta.

## Segurança da chave privada

A chave privada Ed25519 fica **fora do repositório**, exclusivamente como secret
de Production e Preview na Vercel e no cofre autorizado do operador. Quem
consegue ler essa chave consegue emitir licença Premium para qualquer
dispositivo, sem passar pelo painel. Nunca versione `.env`, nunca cole a chave
em commit, log ou artefato de CI, nunca compartilhe.

A chave pública correspondente precisa estar em
`lib/servicos/offline_license.dart` do aplicativo, em `publicKeyBase64`. Sem
correspondência, toda licença emitida é rejeitada pelo app.

## Arquitetura

- `bin/ferramenta_gerar_licenca.dart`: servidor HTTP e API.
- `lib/licenca_generator.dart`: payload assinado e contrato com o aplicativo.
- `lib/banco_licencas.dart`: esquema PostgreSQL, pool e operações.
- `web/`: frontend responsivo.
| `web/vendor/`: Bootstrap e AdminLTE vendorizados (sem CDN, para preservar a
  CSP `script-src 'self'`).
- `lib/configuracoes_site.dart` e `lib/editais.dart`: configuração operacional e
  cadastro de editais, gravados em PostgreSQL.
- `Dockerfile`: imagem Container publicada pela Vercel.
- `gerar_chaves.dart`: gera par de chaves. Rodar uma única vez por ambiente.

## Contrato com o aplicativo

O verificador do aplicativo está em `lib/servicos/offline_license.dart`
(`OfflineLicenseVerifier.verify()`). Ele aceita somente token no formato
`<base64url(payload)>.<base64url(assinatura)>` com assinatura Ed25519 válida e
payload com exatamente:

```json
{
  "deviceCode": "UYTKOOAY_JFNYRDVH9UZBA",
  "expiresAt": "2027-03-04T12:00:00.000Z",
  "products": ["premium_monthly"]
}
```

Regras:

- `deviceCode` deve ser idêntico ao código exibido na tela de licença do app.
  Formato: 22 caracteres `A-Z0-9_-`, derivado de 16 bytes aleatórios em
  base64url sem padding, maiúsculos (`^[A-Z0-9_-]{22}$`). O formato UUID com
  hífen, usado em versões antigas deste gerador, foi rejeitado.
- `expiresAt` é obrigatório e precisa estar no futuro. Licença sem expiração é
  rejeitada, então validade nula no plano cai no padrão de 365 dias.
- `products` é lista não vazia, só com `premium_monthly` ou `premium_yearly`.
  O mapeamento é 1 a 364 dias para `premium_monthly` e 365 dias ou mais para
  `premium_yearly`.

Mudança no verificador do aplicativo exige atualizar
`test/licenca_generator_test.dart`, que replica as regras de verificação.

## Deploy na Vercel

O único runtime de produção é o projeto Container Vercel `licenciadora`, no
host canônico `https://cronoseditais.vercel.app`. Production e Preview exigem
os cinco secrets a seguir:

| Variável | Uso |
| --- | --- |
| `SERVICE_MODE` | Valor exato `combined`. |
| `DATABASE_URL` | URL PostgreSQL Neon com TLS. |
| `LICENCA_CHAVE_PRIVADA` | Seed Ed25519 correspondente à chave pública do aplicativo. |
| `ADMIN_EMAIL` | Administrador inicial, quando ainda não existe um. |
| `ADMIN_SENHA` | Senha inicial do administrador, com pelo menos 8 caracteres. |

O modo `combined` entrega catálogo público, área do assinante e painel
administrativo no mesmo domínio. O acesso administrativo é protegido por sessão
e papel `ADMIN` em cada rota. Não use Vercel SSO Protection nesse projeto: ela
é aplicada por projeto e bloquearia `POST /api/login`,
`GET /api/minha-licenca`, o catálogo e os arquivos consumidos pelo aplicativo.

O Neon é a única fonte de dados. Não execute este painel por Docker Compose,
SQLite, Tailscale, localhost ou outro container local de produção.

## Testar

```bash
dart test
```

Configure backups e retenção diretamente no Neon. O serviço não mantém volume
de dados local.

## Frontend

O painel usa [AdminLTE](https://adminlte.io/) `4.10.0` sobre Bootstrap
`5.3.8`, ambos MIT. Os arquivos são versionados em `web/vendor/`
(`admin-lte` e `bootstrap`, distributions `dist/` minificadas) e servidos pelo
próprio backend. Nenhum asset vem de CDN, porque a CSP do servidor usa
`script-src 'self'` e `style-src 'self'`. O `@import` de Google Fonts também foi
removido: a tipografia usa a pilha de fontes do sistema.

Para atualizar as versões vendorizadas, substitua os quatro arquivos e ajuste
`web/index.html` e `test/adminlte_assets_test.dart`.

## Áreas administrativas

Além de usuários e licenças, o menu Administração tem:

- **Configurações** (`lib/configuracoes_site.dart`, gravada na tabela
  `configuracoes_site`): nome, descrição, e-mail de contato, WhatsApp, rodapé e
  aviso em destaque; planos oferecidos e plano padrão; duração da sessão;
  liberação automática de licença; modo manutenção; e cadastro pelo próprio
  assinante.
- **Cadastrar edital** (`lib/editais.dart`, tabela `editais`): título, órgão,
  cargo, banca, ano, descrição, pasta, arquivo e capa. O painel não hospeda
  arquivos: ele registra onde o edital está na origem oficial de distribuição,
  e o proxy existente busca o conteúdo por lá. O identificador é derivado do
  título e da pasta, então cadastrar o mesmo edital atualiza o registro em vez
  de duplicar.

Rotas administrativas são `ADMIN` por papel: `GET`/`PUT
/api/admin/configuracoes`, `GET`/`POST /api/admin/editais` e `DELETE
/api/admin/editais/:id`. Um valor de configuração inválido é recusado com 400 e
nada é gravado, para não deixar a tabela com meia configuração.

A URL do catálogo pode ser sobrescrita em Configurações, mas precisa continuar
em HTTPS na origem oficial: trocar o host é mudança de segurança do
aplicativo, não configuração do painel.

## Fluxo de licença

1. Administrador cria usuário e escolhe o plano em dias.
2. Usuário informa o código do dispositivo exibido no aplicativo.
3. Administrador confere e libera a licença.
4. Backend assina o payload com Ed25519.
5. Usuário cola a licença na tela de ativação do aplicativo.

A chave privada anteriormente exposta no código foi considerada comprometida.
Se ainda for a mesma, gere um novo par, atualize `publicKeyBase64` no aplicativo
e emita novamente as licenças afetadas.