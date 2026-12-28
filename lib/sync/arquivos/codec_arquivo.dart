import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Formato dos arquivos da biblioteca na nuvem: 1 byte de cabeçalho + dados.
///
/// - `0x00`: dados originais, sem compressão.
/// - `0x01`: dados comprimidos com gzip (nível 9).
///
/// A compressão só é mantida quando reduz o arquivo em pelo menos
/// [ganhoMinimo]; PDFs com imagens e EPUBs (que já são zip) ficam como estão,
/// para não gastar processamento à toa. Compressão sem perdas: o arquivo
/// restaurado é byte a byte igual ao original (conferido por SHA-256).
class CodecArquivo {
  const CodecArquivo._();

  static const _bruto = 0x00;
  static const _gzip = 0x01;

  /// Fração mínima de redução para valer a pena guardar comprimido.
  static const ganhoMinimo = 0.03;

  static final _reHash = RegExp(r'^[0-9a-f]{64}$');

  static bool hashValido(String h) => _reHash.hasMatch(h);

  static String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  /// SHA-256 de um arquivo, lendo em blocos (não carrega tudo na memória).
  static Future<String> sha256DoArquivo(File f) async =>
      (await sha256.bind(f.openRead()).first).toString();

  /// Comprime (se compensar) e acrescenta o cabeçalho. Roda fora da thread da
  /// interface porque arquivos grandes levam alguns segundos.
  static Future<Uint8List> codificar(Uint8List dados) =>
      compute(_codificar, dados);

  /// Remove o cabeçalho e descomprime.
  static Future<Uint8List> decodificar(Uint8List dados) =>
      compute(_decodificar, dados);

  static Uint8List _codificar(Uint8List dados) {
    final comprimido = Uint8List.fromList(GZipCodec(level: 9).encode(dados));
    final usaGzip = comprimido.length <= dados.length * (1 - ganhoMinimo);
    final corpo = usaGzip ? comprimido : dados;
    final saida = Uint8List(corpo.length + 1);
    saida[0] = usaGzip ? _gzip : _bruto;
    saida.setRange(1, saida.length, corpo);
    return saida;
  }

  static Uint8List _decodificar(Uint8List dados) {
    if (dados.isEmpty) throw const FormatException('arquivo vazio');
    final corpo = Uint8List.sublistView(dados, 1);
    switch (dados[0]) {
      case _bruto:
        return Uint8List.fromList(corpo);
      case _gzip:
        return Uint8List.fromList(GZipCodec().decode(corpo));
      default:
        throw const FormatException('formato de arquivo desconhecido');
    }
  }
}
