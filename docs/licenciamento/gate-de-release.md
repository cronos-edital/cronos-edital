# Gate de segurança do release (#45)

O job `release-android` só cria a release depois de, nesta ordem:

1. passar `quality`, `licenciadora-laravel`, builds e revisão de dependências;
2. validar chave de assinatura, manifesto compilado (`allowBackup=false`, não depurável, sem
   tráfego em claro) e procurar segredos no APK e no AAB;
3. publicar o pacote e comparar byte a byte o que foi publicado com o que foi verificado.

`provenance.json` registra commit, pipeline, versão e SHA-256 de cada artefato.

Cobertura automatizada: sessão ausente e expirada, papel insuficiente, licença inválida,
expirada e revogada, erro 500 sem detalhe interno, deeplinks malformados, limites de download e
cache.

Pendente, fora do pipeline: instalar o APK distribuído em um aparelho (#55) e repetir os testes
de backend contra a produção depois da publicação (#46).

## Depois de cada publicação da licenciadora

Em 01/12/2026 o Laravel estava dentro da pasta pública dos dois domínios. Para não repetir:

    tool/licenciadora/deploy/verificar-publicacao.sh \
      https://api.tapiocageek.com.br https://admin.tapiocageek.com.br

A publicação só é considerada concluída com saída `0`. É um passo manual: a CI testa o script
sem rede, mas não o executa contra a produção. Caminhos e códigos de saída estão no
[README do deploy](../../tool/licenciadora/deploy/README.md#verificação-pós-publicação-45).
