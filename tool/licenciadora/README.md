# Central de emissão de licenças

Painel privado para administrar licenças Ed25519 do Track Concursos. Backend,
frontend e SQLite no mesmo ambiente, sob controle do operador. Não usa banco de
dados externo.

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
- `lib/banco_licencas.dart`: esquema SQLite e operações.
- `web/`: frontend responsivo.
- `data/licencas.sqlite`: banco local persistente.
- `Dockerfile` e `docker-compose.yml`: execução self-hosted com volume persistente.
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

Preencha `LICENCA_CHAVE_PRIVADA`, `ADMIN_EMAIL` e `ADMIN_SENHA`.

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

Abra http://localhost:8787. O banco é criado em `data/licencas.sqlite`.
Para encerrar, `Ctrl+C`.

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

O Compose carrega `.env` automaticamente. O volume `licencas_data` preserva o
SQLite quando o container reinicia ou é recriado.

```bash
docker compose logs -f painel   # logs
docker compose down              # parar sem apagar dados
```

Nunca execute `docker compose down -v` sem confirmar backup. Esse comando
remove o volume do banco.

## Acesso em outra máquina

Mantenha o serviço em rede privada. Use VPN, como Tailscale, ou túnel HTTPS sob
seu controle. Não exponha a porta diretamente sem firewall, HTTPS, rate limiting
e controle de acesso.

Faça backup regular de `data/licencas.sqlite` ou do volume Docker.

## Fluxo de licença

1. Administrador cria usuário e escolhe o plano em dias.
2. Usuário informa o código do dispositivo exibido no aplicativo.
3. Administrador confere e libera a licença.
4. Backend assina o payload com Ed25519.
5. Usuário cola a licença na tela de ativação do aplicativo.

A chave privada anteriormente exposta no código foi considerada comprometida.
Se ainda for a mesma, gere um novo par, atualize `publicKeyBase64` no aplicativo
e emita novamente as licenças afetadas.