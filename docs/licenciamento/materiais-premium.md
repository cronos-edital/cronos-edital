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

Feito: validação no app. Pendente: preparar os arquivos no gerador, tela de materiais e player de
áudio, quando existir conteúdo. Não publicar `materiais` antes disso.
