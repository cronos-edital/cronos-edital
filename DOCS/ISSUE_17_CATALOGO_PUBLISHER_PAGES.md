# Issue #17 — Catálogo premium assinado: publicizador e ambiente de distribuição

> Documento histórico. Desde a #50 o app aceita somente a origem própria (`api.tapiocageek.com.br`).

Branch: `docs/17-catalogo-assinado-publicador`
Issue: **[P3] Criar o catálogo premium assinado em ambiente próprio (GitHub Pages x Cloudflare Pages)**

Substitui o item "P3 — Backlog de auditoria técnica" de #16. A correção app-side já
foi feita em #16 (`fix/16-block-legacy-catalog-import`): o catálogo legado sem envelope
não é mais importado. O que falta é o publicizador.

Este documento continua sendo a análise e o passo a passo para o publicizador e
para o catálogo assinado. A correção defensiva de exibição do app foi implementada
depois da medição, no merge `1e8b96c`: ela neutraliza o resíduo legado antes de
montar a lista, mas não substitui o publicizador correto e assinado.

A medição de 2026-10-03 abaixo foi refeita contra o estado real do deploy vivo;
onde a versão anterior deste documento divergia, a correção está anotada na seção
1.1.

## 1. Situação verificada em 2026-10-03

Endpoint consumido pelo app: `https://cronoseditais.vercel.app/catalog.json`
(`lib/telas/tela_editais_premium.dart:18`). O painel **encaminha** para o repositório
publicador, que é a fonte de verdade do conteúdo.

| Item | Painel (`cronoseditais.vercel.app`) | Origem (`raw.githubusercontent.com`) |
| --- | --- | --- |
| `/catalog.json` | HTTP 200, 84.118 bytes, `cache-control: public, max-age=300`, `access-control-allow-origin: *` | HTTP 200, 98.601 bytes, `cache-control: max-age=300`, `etag: "4ea6f09b…"` |
| SHA-256 do corpo | `cecd5aef20ea0977ff56b1e9eae1091b729964c6890957ee28e5d8a38afe0151` | `051275e4206ea6f4d610a887a2daa90b16ee57fa1535d6d70e1ee87c1dd7aafd` |
| Envelope | ausente — chaves do topo são apenas `atualizadoEm` e `editais` | ausente |
| Editais | 113 | 113 |
| Campos por edital | 12 | 12 |
| Integridade por edital | ausente — sem `sha256` e sem `tamanhoBytes` | ausente |
| URLs de arquivo | 0 absolutas; 113 relativas, percent-encoded | idem |
| Arquivos de edital | 113 `.json`, 11.466.920 bytes no total; maior 400.477 bytes (limite do app: 100 MiB); `sha256` conferido byte a byte, todos 200 | idem |

Os dois corpos têm o mesmo conteúdo de editais e números diferentes de bytes porque o
painel reescreve o JSON ao encaminhar. Isso importa: **comparar hash entre painel e
origem não faz sentido**; a verificação de integridade tem de ser por edital
(`sha256` do arquivo), não pelo corpo do catálogo.

### 1.1 Correções sobre a versão anterior deste documento

1. **São 113 editais, não 112**, e **10 itens quebrados, não 9**. O item
   `motorista-especializado-setec-campinas` passou a ser contado junto; a contagem
   anterior de 9 foi feita antes da última publicação do publicizador.
2. **O endpoint do app não é `raw.githubusercontent.com`.** É o painel. O
   `raw.githubusercontent.com` é a *origem* que o painel repassa.
   `CatalogoPremiumSecurity._origemPermitida` aceita os dois hosts
   (`lib/servicos/catalogo_premium_security.dart:20-25` e `:213`), e `tela_editais_premium.dart:18`
   aponta para o painel. A seção 3 foi reescrita a partir disso.
3. **O `ETag` não é o SHA-256 do conteúdo** — nunca foi. `etag: "4ea6f09b…"` contra
   `sha256 051275e4…`. O `ETag` do GitHub é opaco (Fastly); serve só para revalidação
   condicional. O painel **não** devolve `ETag` hoje, então nem o caminho de 304 está
   disponível pela porta da frente.
4. **O tamanho canônico medido é 95.126 bytes**, SHA-256
   `ea489f1fca9499c31f610a71b0db11eb93d4e63b7664867b80b64804234cc38c` — payload com
   `atualizadoEm` no envelope e `sha256`/`tamanhoBytes` reais nos 113 itens. Margem
   sobre o limite do app: 22x. A conclusão não muda; o número era errado.
5. **O `catalog.json` do painel não é normalizado na resposta.** O corpo servido
   ainda tem os 10 itens com `titulo`/`orgao` vazios e `banca` com resíduo de
   `====`. A lista do painel já aplicava `catalogoPremiumResumo`
   (`tool/licenciadora/lib/catalogo_premium.dart`), mas o app não. Desde o merge
   `1e8b96c`, o app aplica `CatalogoPremiumSecurity.limparParaExibicao` antes de
   exibir: sobre os 113 itens o resultado é 0 resíduos, 0 sem título, 0 sem órgão,
   0 sem ano e 17 sem banca. Isso é defesa de exibição, não correção do catálogo.

### 1.2 Dados do catálogo legado que não podem ser migrados como estão

- **10 itens com `titulo` ou `orgao` vazios** e `banca` com resíduo de linha decorativa
  (`====...`).
- **`ano` errado nos mesmos itens**: todos com `ano: 2026`, enquanto vários descrevem
  edital de 2022 na `descricao` (`TJPI - EDITAL Nº 01/2022`, `TJMG - EDITAL 01/2022`,
  `SEFAZ-BA - EDITAL 001/2022`). Mesmo default `new Date().getFullYear()`.
- **`cargo` cheio de lixo nos mesmos itens**: `"FICHA INFORMATIVA - EDITAL PREMIUM
  <marca de terceiro>"`. `cargo` nunca está vazio no catálogo — está errado.
- **103 de 113 itens com `descricao` idêntica**: texto fixo de chamada para
  importação, com marca de terceiro. Não é descritivo.
- **7 itens com `banca: "A definir"`** — placeholder de `parseInfo` quando não acha
  ano na linha de banca. Total de 17 sem banca útil depois da limpeza do painel.

### 1.3 Causa raiz dos 10 itens quebrados: duas, distintas

**Causa A — marcador de formato ausente.** `parseInfo` decide o ramo por uma frase
exata:

```js
const isPremiumFormat = text.includes("FICHA INFORMATIVA - EDITAL PREMIUM <MARCA>");
```

Os arquivos verificados (`Motorista Especializado (SETEC)/.txt`, os
`Agente de Tributos Estaduais - */.txt`, `Agente de Suporte Técnico (SETEC)/.txt`)
escrevem o marcador incompleto, sem a última palavra. O marcador
falha, o parser cai no ramo legado, e `lines[0]` é a linha de `====`. Daí
`stripDecorativePrefix("====...")` devolve `""` e o item nasce com `titulo: ""`,
`orgao: ""`, `banca` com a sobra da linha de `====` e `descricao` com a linha do
órgão. O arquivo está inteiro e legível; o parser só não entrou no ramo certo.

**Causa B — `.txt` espúrio ganha a escolha (itens TJPI).** As pastas
`Analista de Sistemas - Desenvolvimento (TJPI)`, `Analista Administrativo (TJPI)` e
`Analista Judicial (TJPI)` contêm **dois** arquivos `.txt`: um `.txt` de nome vazio e o
`Ficha Informativa <cargo>.txt` correto. `parseInfo` usa
`files.find((file) => file.name.toLowerCase().endsWith('.txt'))`, que devolve o
primeiro da ordem de `readdir` — não determinístico entre execuções, e no catálogo
atual o espúrio ganhou. O `.txt` espúrio usa o formato antigo
(`🏛️ ÓRGÃO:` / `📋 BANCA EXAMINADORA:` / `🎯 CARGO:`), sem o marcador, e produz o
mesmo item vazio.

Além disso, mesmo entrando no ramo premium, `parseInfo` compara rótulos literais
(`🏢 ÓRGÃO:`, `🪪 CARGO:`, `🧾 BANCA:`) que não são os dos arquivos reais:
`🏛️ ÓRGÃO:`, `🎯 CARGO:`, `📋 BANCA EXAMINADORA:`. Só os `.txt` que já casam por
acidente escapam disso.

**Correção no publicizador, não no app:** casar o marcador por regex tolerante
(`FICHA INFORMATIVA - EDITAL PREMIUM`, com sufixo opcional), casar os campos
por rótulo normalizado (emoji ignorado, `BANCA EXAMINADORA` como `BANCA`, `CARGO`
com sufixo), escolher o `.txt` por nome explícito em vez de ordem de diretório, e
falhar alto quando não achar órgão — em vez de emitir item vazio.

## 2. Limite real: o app só aceita dois hosts

`lib/servicos/catalogo_premium_security.dart:20-25` fixa a allowlist de origem e
`_origemPermitida()` (`:213`) só aceita:

- URL relativa, sem `//` inicial, sem `/` inicial e sem segmento `..`; ou
- URL absoluta `https` no host do painel `cronoseditais.vercel.app`; ou
- URL absoluta `https` no host `raw.githubusercontent.com` com path que começa com
  `/<repositorio-de-terceiro>`.

Qualquer outro host é rejeitado. Consequência: **trocar a distribuição para GitHub Pages
ou Cloudflare Pages exige mudar essa allowlist no app** — e a mudança é de segurança,
não de configuração. Um CDN novo é um third party novo dentro da fronteira de
confiança, e a assinatura Ed25519 sozinha não cobre isso: ela prova integridade do
payload, não a origem.

## 3. Comparação dos ambientes

### GitHub Pages

- URL do catálogo: `https://<terceiro>.github.io/<repositorio>/catalog.json`.
  Hoje esse endereço responde 404; ativar Pages é passo do plano, não estado atual.
- Host diferente dos dois aceitos; a allowlist do app precisa ganhar um terceiro host,
  ou o app passa a aceitar `github.io` e perde o pin de repositório/branch.
- `<terceiro>.github.io` é um domínio de usuário: qualquer repositório daquele
  usuário pode servir conteúdo sob ele. Superfície de origem maior que
  `raw.githubusercontent.com` + prefixo de repositório.
- Deploy via `actions/deploy-pages`, sem vendor novo e sem conta nova.
- Não assina nada. Assinatura continua obrigatória no CI.

### Cloudflare Pages

- URL do catálogo: `https://<projeto>.pages.dev/catalog.json` (ou domínio próprio).
- Host novo, allowlist nova.
- Vantagem real: domínio próprio e `Cache-Control` longo, o que resolve o
  `max-age=300` atual. Desvantagem: conta, projeto e token de deploy viram mais uma
  credencial a proteger, ao lado da chave Ed25519.

### Manter o arranjo atual (recomendado)

O arranjo atual é: app → painel (`cronoseditais.vercel.app`) → `raw.githubusercontent.com`.
O painel já é o single Vercel project do Cronos Edital, já normaliza na exibição, já
aplica CSP e allowlist de extensão, e já é o host que o app fala.

| Critério | arranjo atual (painel → raw) | GitHub Pages | Cloudflare Pages |
| --- | --- | --- | --- |
| Mudança no app | nenhuma | allowlist nova | allowlist nova |
| Superfície de origem | host fixo + repo pinado | domínio de usuário | domínio de usuário ou próprio |
| Credenciais novas | nenhuma | nenhuma | token de deploy |
| CORS | `*` já no painel | precisa config | precisa config |
| Cache | `max-age=300`, sem `ETag` | header padrão | configurável |
| Normalização de exibição | já existe (`catalogoPremiumResumo`) | não | não |
| Assinatura | sempre obrigatória | sempre obrigatória | sempre obrigatória |

O `cache-control: max-age=300` é o defeito real do endpoint atual, e ele é resolvível
sem trocar de host: `If-None-Match` com `ETag` faz o custo cair para um 304. Hoje o
painel **não** emite `ETag`; emitir é uma linha em `_servirCatalogo`
(`tool/licenciadora/bin/ferramenta_gerar_licenca.dart:434`). O `ETag` é opaco e não serve
como prova de integridade — quem prova integridade é a assinatura Ed25519 do envelope
mais `sha256`/`tamanhoBytes` por edital.

**Decisão: o catálogo assinado continua sendo servido pelo painel**, que segue
repassando de `raw.githubusercontent.com`. GitHub Pages serve, se serve, para a
**documentação** do catálogo (página HTML de consulta, índice legível, histórico de
versões) — não para o endpoint que o app consome. Cloudflare Pages fica fora: troca de
host sem ganho proporcional no consumo do app.

Se, futuramente, domínio próprio for exigência comercial, o caminho é o mesmo: o
publicizador passa a assinar, o painel repassa o envelope sem tocar no corpo, e a
allowlist do app ganha o host novo — com `sha256`/`tamanhoBytes` já validados.

## 4. Desenho do catálogo novo

Base: o catálogo atual, com envelope e integridade por edital.

```json
{
  "version": 1,
  "payload": {
    "version": 1,
    "atualizadoEm": "2026-10-03T00:00:00.000Z",
    "editais": [
      {
        "id": "slug-estavel",
        "titulo": "Órgão",
        "orgao": "Órgão",
        "banca": "Cebraspe",
        "cargo": "Cargo",
        "ano": 2026,
        "tags": ["edital pronto", "nivel superior"],
        "descricao": "Descrição real do edital",
        "imagem": " pasta/card.png",
        "arquivo": "pasta/edital.json",
        "arquivoNome": "edital.json",
        "atualizadoEm": "2026-10-03T00:00:00.000Z",
        "sha256": "64 hex",
        "tamanhoBytes": 132492
      }
    ]
  },
  "signature": "Ed25519 em base64url"
}
```

### 4.1 Canonicalização

A assinatura é sobre o JSON canônico de `payload`, conforme
`_canonicalJson()` (`lib/servicos/catalogo_premium_security.dart:230`): chaves de
objeto em ordem lexicográfica, listas na ordem original, sem espaço em branco,
valores em UTF-8.

Payload real medido hoje, com os 113 editais, os 12 campos atuais mais `sha256` e
`tamanhoBytes`, e `atualizadoEm` no payload: **95.126 bytes canônicos**, SHA-256
`ea489f1fca9499c31f610a71b0db11eb93d4e63b7664867b80b64804234cc38c`. O mesmo cálculo
executado com a implementação Dart de `_canonicalJson()` devolve exatamente
`bytes=95126`. Limite do app: 2.097.152 bytes. Margem de 22x — o envelope cabe com
folga, e sobra espaço para metadados novos sem precisar de paginação.

Atenção ao detalhe que quebra silenciosamente: `_canonicalJson` ordena as chaves com
`sort()` sobre `String`, ou seja, comparação UTF-16, **não** ordem de ponto de código.
Node `Array.prototype.sort()` e Python `sorted()` comparam ponto de código. Para ASCII
(as 14 chaves deste payload) é idêntico — e foi verificado byte a byte neste documento.
Para acento em chave, diverge. As chaves do catálogo são fixas e ASCII, mas o
publicizador precisa de um teste de paridade, não de suposição.

### 4.2 Regras de aceitação no publicizador

- `version` do envelope e do payload = `1`.
- Exatamente os 14 campos por edital; `titulo`, `orgao` e `banca` não podem vir vazios
  nem com placeholder `====` nem `A definir`; `cargo` não pode conter o texto da ficha
  informativa.
- `arquivo` e `imagem` permanecem relativos e percent-encoded; o app resolve contra a
  URL do catálogo e a allowlist aceita relativos.
- `sha256` do arquivo e `tamanhoBytes` calculados no CI, sobre os bytes publicados.
- Assinatura gerada no CI com a chave privada em secret; a chave privada nunca entra
  no repositório nem no app.
- Publicação é atômica: um único commit com `catalog.json` assinado. Arquivo já
  publicado com outro conteúdo exige novo hash e nova assinatura — nunca editar no lugar.
- O corpo do catálogo não pode ser reescrito a caminho da assinatura: hoje o painel
  reescreve o JSON ao encaminhar, e essa reescrita quebra o envelope. Ou o painel
  repassa os bytes do envelope intactos, ou a assinatura é feita depois da reescrita.

## 5. Passo a passo de implementação

A Fase C ganhou a defesa de exibição no merge `1e8b96c`; os demais passos abaixo
continuam pendentes. A ordem é deliberada: o publicizador é corrigido e assinado
antes de qualquer mudança de confiança no app, para que o app nunca aponte para um
catálogo que ainda não existe.

### Fase A — Publicizador (repositório `<repositorio-de-terceiro>`)

1. Corrigir `scripts/build-catalog.mjs` no parser: casar o marcador premium por regex
   tolerante (`FICHA INFORMATIVA - EDITAL PREMIUM`, com sufixo opcional);
   casar campos por rótulo normalizado, ignorando emoji e mapeando
   `BANCA EXAMINADORA` para `BANCA` e `CARGO <algo>` para `CARGO`; escolher o `.txt`
   por nome explícito (`Ficha Informativa*.txt`) em vez de ordem de `readdir`; e lançar
   erro quando `titulo`/`orgao`/`banca` não forem encontrados, em vez de emitir item
   vazio.
2. Adicionar ao payload por edital: `sha256` e `tamanhoBytes` dos bytes publicados,
   calculados no mesmo passo do build.
3. Emitir o envelope `{version, payload, signature}` e gravar em `catalog.json`.
   Manter `catalog_legacy.json` no formato atual durante a transição de listagem, para
   que a versão já instalada do app continue able de listar.
4. Teste de paridade de canonicalização no próprio publicizador, com um caso não-ASCII
   de chave, comparando byte a byte com a saída de `_canonicalJson()`.
5. Teste de sanidade do catálogo: nenhum item com `titulo`, `orgao`, `banca` vazio ou
   com placeholder; nenhum `cargo` com texto de ficha; `descricao` sem o texto fixo
   "baixe o arquivo .JSON".
6. `build-catalog.yml`: acrescentar passo de assinatura Ed25519 usando secret, antes
   do commit. Gerar chave fora do repositório e guardar apenas a privada no secret do
   repositório publicador.
7. Se GitHub Pages for escolhido para documentação: `actions/deploy-pages` publicando
   um índice HTML de consulta. Não é endpoint do app.

### Fase B — Painel (`app_concursos`, `tool/licenciadora`)

8. Repassar o envelope publicado sem reescrever o corpo, para que a assinatura
   continue válida depois do encaminhamento.
9. Emitir `ETag` do envelope em `_servirCatalogo`, mantendo
   `cache-control: public, max-age=300` e `access-control-allow-origin: *`.

### Fase C — App (`app_concursos`)

10. Concluído no merge `1e8b96c`: limpar somente os campos de exibição do catálogo
    legado antes da lista, preservando `arquivo`, `sha256` e `tamanhoBytes`.
    `test/catalogo_campos_decorativos_test.dart` cobre o resíduo de `=`, título/
    órgão/cargo perdidos e o ano default incorreto.
11. Trocar a chave pública provisória
    (`sBIHJPgT0mEUgCw-PSzNKexT8Zgq-WaeYVQCPxEq6zs=`) pela oficial em
    `catalogo_premium_security.dart:29-30`, com teste de regressão do pin.
12. Adicionar revalidação condicional com `If-None-Match` em
    `tela_editais_premium.dart:143` para cair em 304, mantendo o parâmetro `t` que já
    existe para evitar cache obsoleto de CDN.
13. Consumir o catálogo assinado pelo mesmo caminho de `validarCatalogo()` já existente
    — sem caminho novo, sem exceção. `validarCatalogoParaListagem()` continua existindo
    apenas para o legado e some quando o legado sair.
14. `flutter test test/catalogo_premium_security_test.dart` e o quality job do CI, com
    formatação pela imagem `henrique/flutter-android-ci:3.44.9-android-sdk`.
15. Só se a decisão de ambiente mudar: ampliar a allowlist em
    `catalogo_premium_security.dart:20-25` e `_origemPermitida()` em `:213`, com teste
    que rejeite origem fora da lista.

## 6. Critérios de aceite

- `catalog.json` publicado com envelope `version`/`payload`/`signature` e assinatura
  válida sob a chave pública de produção, **servido pelo painel sem reescrita**.
- Os 113 editais com `sha256` e `tamanhoBytes` conferidos byte a byte contra os
  arquivos publicados.
- Nenhum item com `titulo`, `orgao` ou `banca` vazio ou placeholder, e nenhum `cargo`
  com texto de ficha informativa.
- Payload canônico abaixo de 2 MiB.
- Paridade da canonicalização entre o publicizador e `_canonicalJson()` coberta por
  teste, com caso não-ASCII.
- Importação de edital real funciona a partir do catálogo assinado; catálogo legado
  não assinado continua bloqueado para importação.
- Nenhuma chave privada em repositório, log ou artefato de CI.
