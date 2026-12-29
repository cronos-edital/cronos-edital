import 'dart:convert';

import '../db/app_storage.dart';
import 'arvore_pastas.dart';

/// Resultado de criar uma pasta: ou `pasta` ou `erro` (texto para o usuário).
class ResultadoPasta {
  const ResultadoPasta.ok(this.pasta) : erro = null;
  const ResultadoPasta.erro(this.erro) : pasta = null;
  final Map<String, dynamic>? pasta;
  final String? erro;
}

/// Pastas e subpastas da Biblioteca (coleção `ct_pastas_biblioteca`).
/// Só organizam os itens: não existem no armazenamento do aparelho.
class PastasBibliotecaService {
  static const colecao = 'ct_pastas_biblioteca';
  static const _recursos = 'ct_recursos';

  static List<Map<String, dynamic>> _ler(AppStorage prefs, String chave) {
    final bruto = prefs.getString(chave);
    if (bruto == null || bruto.isEmpty) return [];
    try {
      final d = jsonDecode(bruto);
      if (d is List) {
        return d
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<List<Map<String, dynamic>>> listar() async =>
      _ler(await AppStorage.getInstance(), colecao);

  static Future<ArvorePastas> arvore() async => ArvorePastas(await listar());

  static Future<ResultadoPasta> criar(String nome, {String? paiId}) async {
    final limpo = nome.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (limpo.isEmpty) return const ResultadoPasta.erro('Digite um nome.');
    final prefs = await AppStorage.getInstance();
    final pastas = _ler(prefs, colecao);
    final arvore = ArvorePastas(pastas);
    if (paiId != null && !arvore.existe(paiId)) {
      return const ResultadoPasta.erro('A pasta de destino não existe mais.');
    }
    if (!arvore.podeCriarEm(paiId)) {
      return const ResultadoPasta.erro(
        'Limite de ${ArvorePastas.profundidadeMaxima} níveis de pastas.',
      );
    }
    if (arvore.nomeEmUso(limpo, paiId)) {
      return const ResultadoPasta.erro(
        'Já existe uma pasta com esse nome aqui.',
      );
    }
    final agora = DateTime.now();
    final pasta = <String, dynamic>{
      'id': 'pasta_${agora.microsecondsSinceEpoch}',
      'nome': limpo,
      'paiId': ?paiId,
      'criado': agora.toIso8601String(),
      'modificado': agora.toIso8601String(),
    };
    pastas.add(pasta);
    await prefs.setString(colecao, jsonEncode(pastas));
    return ResultadoPasta.ok(pasta);
  }

  /// Devolve o texto do erro ou `null` se deu certo.
  static Future<String?> renomear(String id, String nome) async {
    final limpo = nome.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (limpo.isEmpty) return 'Digite um nome.';
    final prefs = await AppStorage.getInstance();
    final pastas = _ler(prefs, colecao);
    final arvore = ArvorePastas(pastas);
    if (!arvore.existe(id)) return 'A pasta não existe mais.';
    if (arvore.nomeEmUso(limpo, arvore.paiEfetivo(id), ignorar: id)) {
      return 'Já existe uma pasta com esse nome aqui.';
    }
    for (final p in pastas) {
      if (p['id'].toString() == id) {
        p['nome'] = limpo;
        p['modificado'] = DateTime.now().toIso8601String();
      }
    }
    await prefs.setString(colecao, jsonEncode(pastas));
    return null;
  }

  /// Move a pasta [id] para dentro de [novoPaiId] (`null` = raiz).
  static Future<String?> mover(String id, String? novoPaiId) async {
    final prefs = await AppStorage.getInstance();
    final pastas = _ler(prefs, colecao);
    final arvore = ArvorePastas(pastas);
    if (!arvore.existe(id)) return 'A pasta não existe mais.';
    if (novoPaiId != null && !arvore.existe(novoPaiId)) {
      return 'A pasta de destino não existe mais.';
    }
    if (!arvore.podeMover(id, novoPaiId)) {
      return 'Não dá para mover para esse destino (dentro dela mesma ou acima de ${ArvorePastas.profundidadeMaxima} níveis).';
    }
    final nome = (arvore.pasta(id)!['nome'] ?? '').toString();
    if (arvore.nomeEmUso(nome, novoPaiId, ignorar: id)) {
      return 'Já existe uma pasta com esse nome no destino.';
    }
    for (final p in pastas) {
      if (p['id'].toString() != id) continue;
      if (novoPaiId == null) {
        p.remove('paiId');
      } else {
        p['paiId'] = novoPaiId;
      }
      p['modificado'] = DateTime.now().toIso8601String();
    }
    await prefs.setString(colecao, jsonEncode(pastas));
    return null;
  }

  /// Exclui só a pasta: subpastas e itens sobem para o pai (ou raiz).
  static Future<void> excluir(String id) async {
    final prefs = await AppStorage.getInstance();
    final pastas = _ler(prefs, colecao);
    final arvore = ArvorePastas(pastas);
    if (!arvore.existe(id)) return;
    final pai = arvore.paiEfetivo(id);
    final agora = DateTime.now().toIso8601String();

    final restantes = <Map<String, dynamic>>[];
    for (final p in pastas) {
      if (p['id'].toString() == id) continue;
      if (p['paiId']?.toString() == id) {
        if (pai == null) {
          p.remove('paiId');
        } else {
          p['paiId'] = pai;
        }
        p['modificado'] = agora;
      }
      restantes.add(p);
    }
    await prefs.setString(colecao, jsonEncode(restantes));

    final recursos = _ler(prefs, _recursos);
    var mudou = false;
    for (final r in recursos) {
      if (r['pastaId']?.toString() != id) continue;
      if (pai == null) {
        r.remove('pastaId');
      } else {
        r['pastaId'] = pai;
      }
      r['modificado'] = agora;
      mudou = true;
    }
    if (mudou) await prefs.setString(_recursos, jsonEncode(recursos));
  }

  /// Itens da pasta e das subpastas dela.
  static Future<int> contarItens(String pastaId) async {
    final prefs = await AppStorage.getInstance();
    final arvore = ArvorePastas(_ler(prefs, colecao));
    return arvore.contarItens(pastaId, _ler(prefs, _recursos));
  }
}
