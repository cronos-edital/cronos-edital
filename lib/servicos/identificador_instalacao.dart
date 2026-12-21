import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Código aleatório gerado uma vez por instalação do app, sem nenhum
/// vínculo com licença/assinatura -- serve só para identificar de qual
/// aparelho veio um backup, nada mais.
class IdentificadorInstalacao {
  const IdentificadorInstalacao();

  static const _chave = 'identificador_instalacao';
  static const _alfabeto = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  Future<String> codigo() async {
    final prefs = await SharedPreferences.getInstance();
    final existente = prefs.getString(_chave);
    if (existente != null && existente.isNotEmpty) return existente;

    final aleatorio = Random.secure();
    final gerado = String.fromCharCodes(
      Iterable.generate(
        22,
        (_) => _alfabeto.codeUnitAt(aleatorio.nextInt(_alfabeto.length)),
      ),
    );
    await prefs.setString(_chave, gerado);
    return gerado;
  }
}
