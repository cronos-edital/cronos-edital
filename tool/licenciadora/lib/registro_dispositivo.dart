import 'dart:convert';

import 'licenca_generator.dart';

/// Registro de dispositivo no primeiro login do assinante.
///
/// O caso que motiva este módulo: um assinante novo entra no aplicativo, o
/// painel autentica a sessão, mas o aparelho ainda não foi registrado. Sem
/// registro o administrador não tem o que liberar, e o aplicativo só pode
/// mostrar o caminho manual de colar o código no navegador.
///
/// A distinção que importa aqui é de posse, não de conveniência: um código de
/// dispositivo já ligado a outro assinante precisa ser recusado, enquanto o
/// mesmo código ligado ao usuário que está entrando é um registro idempotente.
enum StatusRegistroDispositivo {
  /// Dispositivo novo registrado, aguardando liberação do administrador.
  registrado,

  /// O código já pertence a este mesmo usuário; nada mudou.
  jaRegistrado,

  /// O código está vinculado a outro assinante.
  pertencenteAOutroUsuario,
}

/// Resultado do registro, independente de como ele será serializado.
///
/// O consumidor decide pelo [status]; não há atalho booleano aqui porque
/// "registrado" e "já registrado" exigem ações diferentes na interface.
class ResultadoRegistroDispositivo {
  const ResultadoRegistroDispositivo({required this.status, this.deviceCode});

  /// Registro novo; [codigo] é devolvido para o app exibir na tela de licença.
  const ResultadoRegistroDispositivo.novo(String codigo)
    : this(status: StatusRegistroDispositivo.registrado, deviceCode: codigo);

  /// O mesmo código do próprio usuário; desfecho idempotente.
  const ResultadoRegistroDispositivo.proprio(String codigo)
    : this(status: StatusRegistroDispositivo.jaRegistrado, deviceCode: codigo);

  /// Código ligado a outro assinante. Sem `deviceCode` de propósito.
  const ResultadoRegistroDispositivo.alheio()
    : this(status: StatusRegistroDispositivo.pertencenteAOutroUsuario);

  final StatusRegistroDispositivo status;
  final String? deviceCode;
}

/// Resposta JSON de erro ou sucesso do registro.
class RespostaDeRegistro {
  const RespostaDeRegistro(this.statusCode, this.corpo);

  final int statusCode;
  final String corpo;
}

/// Normaliza e valida o código antes de tocar no banco.
///
/// Rejeitar aqui evita gravar lixo e evita gastar transação com código que o
/// emissor jamais conseguiria assinar.
String validarDeviceCodeParaRegistro(String bruto) {
  final codigo = bruto.trim().toUpperCase();
  if (!kDeviceCodeRegExp.hasMatch(codigo)) {
    throw ArgumentError('Código do dispositivo inválido.');
  }
  return codigo;
}

/// Serializa o resultado no contrato HTTP da rota.
///
/// 201 para registro novo, 200 para idempotente e 409 com
/// `dispositivo_de_outro_usuario` para o vínculo alheio. O caso alheio não
/// devolve o `deviceCode`: confirmar o vínculo já é informação demais.
RespostaDeRegistro respostaDeRegistroDispositivo(
  ResultadoRegistroDispositivo resultado,
) {
  switch (resultado.status) {
    case StatusRegistroDispositivo.registrado:
      return RespostaDeRegistro(
        201,
        jsonEncode(<String, Object?>{
          'deviceCode': resultado.deviceCode,
          'status': 'pendente',
        }),
      );
    case StatusRegistroDispositivo.jaRegistrado:
      return RespostaDeRegistro(
        200,
        jsonEncode(<String, Object?>{
          'deviceCode': resultado.deviceCode,
          'status': 'ja_registrado',
        }),
      );
    case StatusRegistroDispositivo.pertencenteAOutroUsuario:
      return const RespostaDeRegistro(
        409,
        '{"erro":"Este dispositivo já está vinculado a outra conta.",'
        '"codigo":"dispositivo_de_outro_usuario"}',
      );
  }
}
