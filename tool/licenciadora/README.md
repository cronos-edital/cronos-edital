# Central de emissão de licenças

Painel privado para administrar licenças Ed25519 do Cronos Editais. Backend e
frontend rodam juntos; dados ficam em PostgreSQL externo com TLS.

Este é um pacote Dart independente dentro do repositório do aplicativo. Tem
`pubspec.yaml` próprio, então o build do app não a inclui e o
`flutter analyze`/`flutter test` do CI não a analisam. Rodar e testar a
licenciadora exige entrar nesta pasta.

## Segurança da chave privada

A chave privada Ed25519 fica **fora do repositório**, em `.env` local (ignorado
pelo Git) ou em secret do ambiente de execução. Quem consegue ler essa chave
consegue emitir licença Premium para qualquer dispositivo, sem passar pelo
painel. Nunca versione `.env`, nunca cole a chave em commit, log ou artefato de
CI, nunca compartilhe.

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
- `Dockerfile` e `docker-compose.yml`: execução com PostgreSQL gerenciado.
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

## Configurar ambiente

```bash
cp .env.example .env
nano .env
```

Defina `SERVICE_MODE` antes de iniciar. A URL `DATABASE_URL` deve usar TLS. Na
Vercel, conecte a integração Neon ao projeto: ela cria `DATABASE_URL`
automaticamente.

| Modo | Variáveis exigidas | Responsabilidade |
| --- | --- | --- |
| `public` | `SERVICE_MODE`, `DATABASE_URL` | Catálogo, arquivos Premium e licença do assinante. Não configure chave de assinatura. |
| `admin` | `SERVICE_MODE`, `DATABASE_URL`, `LICENCA_CHAVE_PRIVADA`, `ADMIN_EMAIL`, `ADMIN_SENHA` | Operação e emissão de licenças. |
| `combined` | `SERVICE_MODE`, `DATABASE_URL`, `LICENCA_CHAVE_PRIVADA`, `ADMIN_EMAIL`, `ADMIN_SENHA` | Um único serviço em `https://cronoseditais.vercel.app`: catálogo público, área do assinante e painel do administrador. É o modo em produção. |

O modo `public` recusa uma `LICENCA_CHAVE_PRIVADA` configurada. Na Vercel, o
modo em produção é `combined`, e a proteção do painel é a própria autenticação
da aplicação com papel `ADMIN`. Não use Vercel SSO Protection nesse projeto: a
proteção é aplicada por projeto e bloquearia `POST /api/login`,
`GET /api/minha-licenca`, o catálogo e os arquivos consumidos pelo aplicativo.

## Executar localmente

Gere um par de chaves uma única vez:

```bash
dart pub get
dart run gerar_chaves.dart
```

Copie a chave pública impressa para `publicKeyBase64` em
`lib/servicos/offline_license.dart` do aplicativo, e guarde a privada no cofre.
Depois:

```bash
./scripts/iniciar_local.sh
```

Abra http://localhost:8787. As tabelas são criadas no PostgreSQL durante a
inicialização. Para encerrar, `Ctrl+C`.

## Testar

```bash
dart test
```

## Executar com Docker

```bash
cp .env.example .env
nano .env
docker compose up -d --build
```

O Compose carrega `.env` automaticamente. Use uma `DATABASE_URL` de PostgreSQL
gerenciado com TLS; não use SQLite no container.

```bash
docker compose logs -f painel   # logs
docker compose down              # parar sem apagar dados
```

O banco Neon não é apagado por `docker compose down`. Configure backups e
retenção conforme o plano do provedor.

## Acesso em outra máquina

Mantenha o serviço em rede privada. Use VPN, como Tailscale, ou túnel HTTPS sob
seu controle. Não exponha a porta diretamente sem firewall, HTTPS, rate limiting
e controle de acesso.

Faça backup regular do PostgreSQL pelo provedor. Restrinja acesso ao painel:
a aplicação tem autenticação própria, mas não substitui VPN, HTTPS e firewall.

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