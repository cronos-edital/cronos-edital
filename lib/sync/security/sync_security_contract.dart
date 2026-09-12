/// Contratos de segurança para a futura sincronização via backend.
///
/// Este arquivo é deliberadamente apenas uma fronteira de integração:
/// não cria chaves, não faz chamadas de rede e não habilita sincronização.
enum PairingStatus { pending, confirmed, expired, revoked }

class PairingChallenge {
  const PairingChallenge({
    required this.challengeId,
    required this.code,
    required this.expiresAt,
  });

  final String challengeId;
  final String code;
  final DateTime expiresAt;
}

class PairedDevice {
  const PairedDevice({
    required this.deviceId,
    required this.keyId,
    required this.status,
  });

  final String deviceId;
  final String keyId;
  final PairingStatus status;
}

class AuthenticatedSyncEnvelope {
  const AuthenticatedSyncEnvelope({
    required this.protocolVersion,
    required this.deviceId,
    required this.keyId,
    required this.requestId,
    required this.nonce,
    required this.issuedAt,
    required this.expiresAt,
    required this.operation,
    required this.payloadHash,
    required this.signature,
  });

  final int protocolVersion;
  final String deviceId;
  final String keyId;
  final String requestId;
  final String nonce;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final String operation;
  final String payloadHash;
  final String signature;
}

/// Interface para a implementação futura do backend seguro.
///
/// A implementação deverá exigir confirmação nos dois dispositivos, rejeitar
/// replay/expiração e nunca expor a chave privada ao transporte ou aos logs.
abstract class SecureSyncBackend {
  Future<PairingChallenge> iniciarPareamento();

  Future<PairedDevice> confirmarPareamento({
    required String challengeId,
    required String confirmationCode,
  });

  Future<List<PairedDevice>> listarDispositivosPareados();

  Future<void> revogarDispositivo({
    required String deviceId,
    required String keyId,
  });

  Future<void> enviarEnvelope(AuthenticatedSyncEnvelope envelope);
}
