# Issue #30 — CI endurecido

## Alterações

- Ações de terceiros dos workflows de CI e release passaram a ser fixadas por SHA imutável.
- `flutter analyze` agora falha para warnings e infos (`--fatal-warnings --fatal-infos`).
- O workflow de pull request executa `dependency-review-action` e bloqueia alterações com severidade alta ou crítica.
- O CI gera um APK debug e compara seu tamanho com o limite versionado em `.github/size-baseline/debug-apk-max-bytes.txt`.
- O teste de inicialização da aplicação continua sendo executado pelo CI junto com a suíte Flutter.

## Critérios preservados

O workflow de release mantém as inspeções existentes de assinatura, manifesto e hashes dos artefatos. Nenhum segredo é incluído no repositório.

## Atualização do limite

O limite inicial foi definido em 200.000.000 bytes, acima do APK debug medido localmente (188.218.693 bytes). Alterações que excedam o limite devem justificar a atualização do baseline na revisão da PR.
