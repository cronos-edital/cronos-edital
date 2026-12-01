# Licenciadora Cronos Edital

- `laravel/`: API pública, painel administrativo e emissão de licenças. É o único backend em uso.
- `php/`: gerador e assinatura do catálogo Premium (`php/bin/build_catalog.php`).

## Painel Dart legado

O painel em Dart publicado em `cronoseditais.vercel.app` saiu deste repositório (#51). O último
código está no histórico do Git. O deploy continua no ar até alguém confirmar que nenhum cliente
depende dele, conferir os dados e removê-lo na Vercel.

## Chave de assinatura

A chave privada Ed25519 fica fora do repositório. A pública correspondente está em
`lib/servicos/offline_license.dart` do app (`publicKeyBase64`). Sem correspondência, toda licença
emitida é rejeitada. Para gerar um par novo (só em ambiente novo):

```bash
php -r '$s=random_bytes(32); $k=sodium_crypto_sign_seed_keypair($s);
echo "privada: ", base64_encode($s), "\npublica: ", base64_encode(sodium_crypto_sign_publickey($k)), "\n";'
```

## Testes

```bash
cd laravel && php vendor/bin/phpunit
```
