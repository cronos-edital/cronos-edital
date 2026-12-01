import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'catalogo_premium_security.dart';
import 'premium_download.dart';

/// Material de apoio de um edital (#37), já validado no catálogo assinado.
class MaterialPremium {
  const MaterialPremium({
    required this.tipo,
    required this.titulo,
    required this.url,
    required this.sha256,
    required this.tamanhoBytes,
  });

  final String tipo;
  final String titulo;
  final String url;
  final String sha256;
  final int tamanhoBytes;

  bool get audio => tipo == 'audio';

  String get extensao => p.extension(Uri.parse(url).path).toLowerCase();

  /// Lê `materiais` de um item devolvido por
  /// [CatalogoPremiumSecurity.validarItemParaInstalacao].
  static List<MaterialPremium> doItem(
    Map<String, dynamic> item, {
    required String Function(String arquivo) resolverUrl,
  }) {
    final lista = item['materiais'];
    if (lista is! List) return const [];
    return [
      for (final material in lista.cast<Map>())
        MaterialPremium(
          tipo: material['tipo'] as String,
          titulo: (material['titulo'] as String).trim(),
          url: resolverUrl((material['arquivo'] as String).trim()),
          sha256: (material['sha256'] as String).toLowerCase(),
          tamanhoBytes: material['tamanhoBytes'] as int,
        ),
    ];
  }
}

typedef BaixarArquivo = Future<File> Function(MaterialPremium material);

/// Baixa o material uma vez e guarda no armazenamento privado do app. O arquivo
/// só é entregue se o tamanho e o SHA-256 conferirem, inclusive vindo do disco.
class MateriaisPremiumService {
  MateriaisPremiumService({
    Future<Directory> Function()? pasta,
    this.baixar,
  }) : _pasta = pasta ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _pasta;
  /// Substituível em teste; sem ele o download respeita origem e limite.
  final Future<List<int>> Function(Uri uri, int limite)? baixar;

  Future<File> obter(MaterialPremium material) async {
    final destino = Uri.parse(material.url);
    if (!CatalogoPremiumSecurity.destinoDownloadPermitido(destino)) {
      throw const FormatException('Origem do material não permitida.');
    }
    final pasta = Directory(p.join((await _pasta()).path, 'materiais'));
    await pasta.create(recursive: true);
    // O nome vem só do hash e da extensão já validados.
    final arquivo = File(
      p.join(pasta.path, '${material.sha256}${material.extensao}'),
    );
    if (await arquivo.exists()) {
      try {
        await _conferir(material, await arquivo.readAsBytes());
        return arquivo;
      } on FormatException {
        await arquivo.delete();
      }
    }
    final substituto = baixar;
    final bytes = substituto != null
        ? await substituto(destino, material.tamanhoBytes)
        : await baixarPremiumLimitado(
            destino,
            limiteBytes: material.tamanhoBytes,
            timeoutTotal: const Duration(minutes: 10),
            timeoutInatividade: const Duration(seconds: 20),
          );
    final conteudo = Uint8List.fromList(bytes);
    await _conferir(material, conteudo);
    final parcial = File('${arquivo.path}.parcial');
    await parcial.writeAsBytes(conteudo, flush: true);
    return parcial.rename(arquivo.path);
  }

  Future<void> _conferir(MaterialPremium material, Uint8List bytes) =>
      CatalogoPremiumSecurity.validarArquivo(
        bytes,
        sha256Esperado: material.sha256,
        tamanhoEsperado: material.tamanhoBytes,
      );
}
