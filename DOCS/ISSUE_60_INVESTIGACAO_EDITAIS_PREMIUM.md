# Issue #60 — Investigação da listagem de editais premium

> Documento histórico. Desde a #50 o app aceita somente a origem própria (`api.tapiocageek.com.br`).

## Sintoma

Na tela `TelaEditaisPremium`, o botão abre a tela, mas os editais não são listados após as alterações recentes.

## Investigação realizada

- A branch foi baseada na `main` atualizada (`77c3e41`, integração da issue #26).
- O catálogo remoto configurado em `lib/telas/tela_editais_premium.dart` foi consultado em:
  `<repositorio-de-terceiro>`.
- A resposta foi HTTP 200, com 97 editais e aproximadamente 84 KiB.
- O formato retornado é legado, com as chaves raiz `atualizadoEm` e `editais`.
- Os 97 itens não possuem `sha256` nem `tamanhoBytes`.
- O catálogo também não possui o envelope exigido: `version`, `payload` e `signature`.

## Causa raiz

A implementação da issue #57 passou a executar `CatalogoPremiumSecurity.validarCatalogo()` antes de chamar `_popularItens()`, tanto para o cache quanto para a resposta da rede.

`validarCatalogo()` rejeita corretamente qualquer catálogo que não tenha:

- envelope versionado;
- payload versionado;
- assinatura Ed25519 válida;
- metadados de integridade nos editais.

Como o repositório publicador ainda entrega o catálogo legado, a validação lança `FormatException`. O `catch` de `_carregarCatalogo()` registra o erro e, quando não há cache válido, deixa a tela no estado de erro/sem itens. Portanto, os editais deixam de ser listados mesmo com a resposta HTTP bem-sucedida.

A comparação do histórico confirma que a validação foi adicionada no commit `69fb394` (`feat: validar segurança do catálogo premium (#57)`), enquanto a migração SQLite foi integrada depois no commit `77c3e41`. Não há evidência de que a alteração de integridade referencial do SQLite seja a causa da falha de listagem.

## Evidências de teste

- Consulta real do catálogo: HTTP 200; 97 itens; formato sem envelope assinado.
- Todos os itens remotos estão sem `sha256` e `tamanhoBytes`.
- `flutter test test/catalogo_premium_security_test.dart`: 3 testes passaram. Os testes confirmam que catálogos sem envelope são rejeitados conforme o contrato de segurança.

## Contorno seguro implementado

Foi criado um caminho explícito `validarCatalogoParaListagem()`:

- catálogos assinados continuam passando pela validação criptográfica original;
- catálogos legados podem somente alimentar a exibição da lista;
- o catálogo legado continua limitado a 2 MiB e 500 itens;
- cada item legado precisa ter `id`, `arquivo` e origem HTTPS permitida ou caminho relativo;
- objetos que contenham `version`, `payload` ou `signature` não podem cair no caminho legado;
- a instalação continua exigindo `sha256`, `tamanhoBytes`, validação do hash e schema do arquivo;
- portanto, o contorno não transforma conteúdo legado em conteúdo confiável para importação.

## Conclusão e próximo passo

A falha é uma incompatibilidade de contrato entre o aplicativo da issue #57 e o catálogo publicado pelo repositório `<repositorio-de-terceiro>`.

A correção definitiva ainda deve ser feita no publicador: gerar o envelope assinado compatível com `CatalogoPremiumSecurity`, incluindo `version`, `payload`, `signature`, `sha256` e `tamanhoBytes` para cada edital, além de substituir a chave pública provisória pela chave oficial de produção. O contorno no aplicativo é transitório e restrito à visualização; não desabilita a proteção da instalação.

Enquanto o catálogo publicador não for atualizado, a listagem funciona pelo caminho transitório restrito acima; a instalação permanece bloqueada até que o publicador entregue metadados de integridade válidos.
