// Script OFFLINE — rode na sua máquina, FORA do projeto do app.
//
// Gera um par de chaves Ed25519. Rode isso UMA ÚNICA VEZ (por app/produto).
// - A CHAVE PRIVADA impressa deve ser guardada em local seguro (gerenciador
//   de senhas, cofre, etc). NUNCA cole ela no código do app, NUNCA a
//   compartilhe. É ela que permite gerar licenças válidas.
// - A CHAVE PÚBLICA impressa deve ser cadastrada no aplicativo com um keyId.
//   Essa é segura para distribuir dentro do app — só serve para VERIFICAR
//   assinaturas, não para criar novas.
//
// Como rodar (numa pasta separada, com o pacote `cryptography` instalado):
//   dart pub add cryptography
//   dart run gerar_chaves.dart

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

Future<void> main() async {
  final algoritmo = Ed25519();
  final parDeChaves = await algoritmo.newKeyPair();

  final chavePrivada = await parDeChaves.extractPrivateKeyBytes();
  final chavePublica = await parDeChaves.extractPublicKey();

  final chavePrivadaBase64 = base64Url.encode(chavePrivada);
  final chavePublicaBase64 = base64Url.encode(chavePublica.bytes);

  print('═══════════════════════════════════════════════════════════');
  print('CHAVE PRIVADA (guarde em local seguro — NUNCA compartilhe):');
  print(chavePrivadaBase64);
  print('');
  print('CHAVE PÚBLICA (cole em licenca_service.dart, _chavePublicaBase64):');
  print(chavePublicaBase64);
  print('═══════════════════════════════════════════════════════════');
}
