# Contribuindo com o Cronos Edital

Obrigado pelo interesse em contribuir! Este é um projeto gratuito e de código
aberto, mantido nas horas vagas.

## Antes de abrir um PR

1. Rode a suíte local completa:
   ```bash
   flutter pub get
   flutter analyze --fatal-warnings --fatal-infos
   flutter test
   ```
2. Formate os arquivos Dart alterados:
   ```bash
   dart format <arquivos alterados>
   ```
3. Se adicionar uma funcionalidade nova, inclua testes. Issues de bug fix
   idealmente vêm com um teste que falha antes do fix e passa depois.

## Ambiente reprodutível

O CI roda numa imagem Docker fixa (Flutter/Dart/Android SDK pinados) pra
evitar diffs de formatação por causa de versão diferente do seu ambiente
local. Se notar diferença de formatação entre sua máquina e o CI, rode o
`dart format` dentro da mesma imagem:

```bash
docker run --rm --user "$(id -u):$(id -g)" \
  -v "$PWD:/workspace" -w /workspace \
  henrique/flutter-android-ci:3.44.9-android-sdk \
  bash -lc 'flutter pub get && flutter analyze --fatal-warnings --fatal-infos && flutter test'
```

## Escopo do projeto

O app é **100% local e gratuito**: sem servidor, sem conta de usuário, sem
anúncio, sem recurso pago. Esse é um princípio de arquitetura, não só uma
política de produto — evite PRs que introduzam dependência de rede como
requisito pra uma funcionalidade central do app.

## Dúvidas

Abra uma issue descrevendo o problema ou a ideia antes de investir tempo
numa mudança grande — evita retrabalho se a direção não fizer sentido pro
projeto.
