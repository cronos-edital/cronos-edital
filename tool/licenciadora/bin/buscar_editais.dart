// Buscador leve de editais recem-lancados.
//
// Varre fontes publicas (PCI Concursos, Folha Dirigida, Gran Cursos e o
// Diario Oficial da Uniao) via HTTP simples + parse de HTML -- sem
// navegador headless, sem JavaScript, baixo consumo de CPU/memoria e
// execucao rapida. Candidatos novos caem na fila de revisao
// (`editais_candidatos`, status `pendente`); um admin aprova ou rejeita
// pelo painel antes de qualquer coisa entrar no catalogo Premium.
//
// Uso: dart run bin/buscar_editais.dart
// Variaveis de ambiente: DATABASE_URL (Postgres/Neon, obrigatoria).
//
// Pensado para rodar via cron a cada poucas horas (ex.: 8h, 12h, 16h,
// 20h). Cada execucao e independente e idempotente: duplicatas pelo mesmo
// link sao ignoradas no banco (`ON CONFLICT (link_fonte) DO NOTHING`).
library;

import 'dart:io';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/buscador_editais.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  final databaseUrl = Platform.environment['DATABASE_URL'] ?? '';
  if (databaseUrl.trim().isEmpty) {
    stderr.writeln('ERRO: variável DATABASE_URL não configurada.');
    exitCode = 1;
    return;
  }

  final banco = await BancoLicencas.conectar(databaseUrl: databaseUrl);
  final client = http.Client();
  var totalEncontrados = 0;
  var totalNovos = 0;

  try {
    final buscadores = <String, Future<List<CandidatoEdital>> Function()>{
      'pci_concursos': () async {
        const base = 'https://www.pciconcursos.com.br/concursos/';
        final doc = await buscarHtml(client, base);
        return extrairPciConcursos(doc, base: base);
      },
      'folha_dirigida': () async {
        const base = 'https://folha.qconcursos.com/e/concursos-abertos';
        final doc = await buscarHtml(client, base);
        return extrairFolhaDirigida(doc);
      },
      'gran_cursos': () async {
        const base = 'https://blog.grancursosonline.com.br/';
        final doc = await buscarHtml(client, base);
        return extrairGranCursos(doc);
      },
      'diario_oficial': () async {
        final termo =
            termosDiarioOficial[DateTime.now().hour %
                termosDiarioOficial.length];
        final doc = await buscarHtml(client, urlBuscaDiarioOficial(termo));
        return extrairDiarioOficial(doc);
      },
    };

    for (final entry in buscadores.entries) {
      final fonte = entry.key;
      try {
        final candidatos = await entry.value();
        totalEncontrados += candidatos.length;
        var novosDaFonte = 0;
        for (final candidato in candidatos) {
          final inserido = await banco.registrarCandidatoEdital(
            titulo: candidato.titulo,
            resumo: candidato.resumo,
            linkFonte: candidato.link,
            fonte: fonte,
            publicadoEm: candidato.publicadoEm,
          );
          if (inserido) novosDaFonte++;
        }
        totalNovos += novosDaFonte;
        stdout.writeln(
          '$fonte: ${candidatos.length} achados, $novosDaFonte novos',
        );
      } on Object catch (error) {
        // Uma fonte fora do ar ou com HTML mudado não deve derrubar as
        // outras -- cada fonte é tentada de forma isolada.
        stderr.writeln('$fonte: falhou ($error)');
      }
    }
  } finally {
    client.close();
    await banco.close();
  }

  stdout.writeln(
    'Total: $totalEncontrados candidatos vistos, $totalNovos novos na fila.',
  );
}
