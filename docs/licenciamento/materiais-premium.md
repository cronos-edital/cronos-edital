# Mapas mentais e áudio no catálogo Premium (#37)

Formato definido pelo agente em 30/11/2026. Campo opcional de um edital `disponivel`:

```json
"materiais": [
  {"tipo": "audio", "titulo": "Resumo de Português", "arquivo": "arquivos/<sha256>.mp3",
   "sha256": "<64 hex>", "tamanhoBytes": 1234}
]
```

`tipo`: `mapa_mental` (`.pdf`, `.png`, `.jpg`, `.jpeg`) ou `audio` (`.mp3`, `.m4a`, `.ogg`). Até 50
por edital, mesma origem e mesmas regras de integridade do arquivo do edital.

## Geração

No arquivo de revisões do `php/bin/build_catalog.php`, o valor de um `id` pode ser o caminho do
JSON do edital ou um objeto com materiais:

```json
{"id-do-edital": {"arquivo": "revisados/edital.json", "materiais": [
  {"tipo": "audio", "titulo": "Resumo de Português", "caminho": "revisados/resumo.mp3"}
]}}
```

O gerador calcula `sha256` e tamanho, copia cada arquivo para o staging com o nome do hash e não
publica o caminho local.

## No app

O botão **Materiais** aparece no edital instalado quando o catálogo assinado traz `materiais`.
Áudio toca no próprio app; imagem abre com zoom; PDF abre no leitor do aparelho. O arquivo é
conferido a cada abertura. Exige Premium. Falta produzir o conteúdo.
