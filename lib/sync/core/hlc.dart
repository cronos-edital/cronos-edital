/// Relógio lógico híbrido (HLC) para ordenar alterações entre aparelhos.
///
/// Formato textual `<ms 15 dígitos>-<contador 5 dígitos>-<aparelho>`, comparável
/// como texto. Um relógio de aparelho muito adiantado não vence sempre: o tempo
/// físico só avança o HLC local quando o remoto não passa de [toleranciaFuturo].
class Hlc implements Comparable<Hlc> {
  const Hlc(this.ms, this.contador, this.no);

  final int ms;
  final int contador;
  final String no;

  static const zero = Hlc(0, 0, '');

  static Hlc? tentarLer(String? texto) {
    if (texto == null) return null;
    final partes = texto.split('-');
    if (partes.length < 3) return null;
    final ms = int.tryParse(partes[0]);
    final contador = int.tryParse(partes[1]);
    final no = partes.sublist(2).join('-');
    if (ms == null || contador == null || ms < 0 || contador < 0) return null;
    if (no.isEmpty || no.length > 64) return null;
    return Hlc(ms, contador, no);
  }

  @override
  int compareTo(Hlc outro) => toString().compareTo(outro.toString());

  bool operator >(Hlc o) => compareTo(o) > 0;

  @override
  String toString() =>
      '${ms.toString().padLeft(15, '0')}-${contador.toString().padLeft(5, '0')}-$no';
}

/// Estado do relógio de um aparelho. A persistência fica a cargo de quem usa
/// (ver `SyncStore`), via [ultimo].
class HlcClock {
  HlcClock({
    required this.no,
    Hlc? ultimo,
    int Function()? agoraMs,
    this.toleranciaFuturo = const Duration(hours: 24),
  }) : ultimo = ultimo ?? Hlc.zero,
       _agoraMs = agoraMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final String no;
  final Duration toleranciaFuturo;
  final int Function() _agoraMs;
  Hlc ultimo;

  /// Carimba uma alteração feita no instante [instanteMs] (ms desde a época).
  Hlc carimbar(int instanteMs) {
    final ms = instanteMs > ultimo.ms ? instanteMs : ultimo.ms;
    final contador = ms == ultimo.ms ? ultimo.contador + 1 : 0;
    return ultimo = Hlc(ms, contador, no);
  }

  /// Incorpora um HLC remoto. Valores mais de [toleranciaFuturo] à frente do
  /// relógio local são ignorados para não contaminar o relógio.
  void receber(Hlc remoto) {
    if (remoto.ms > _agoraMs() + toleranciaFuturo.inMilliseconds) return;
    if (remoto > ultimo) ultimo = Hlc(remoto.ms, remoto.contador, no);
  }
}
