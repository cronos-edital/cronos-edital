import 'dart:convert';
import 'dart:typed_data';

/// Leitor mínimo de Protocol Buffers (wire format) para os poucos campos do
/// Anki que o app usa (config de tipo de nota, template e lista de mídia).
/// Campos desconhecidos são pulados.
class ProtoLeitor {
  ProtoLeitor(this._b);
  final Uint8List _b;
  int _p = 0;

  bool get fim => _p >= _b.length;

  int _varint() {
    var r = 0;
    var shift = 0;
    while (true) {
      if (_p >= _b.length) throw const FormatException('protobuf truncado');
      final byte = _b[_p++];
      r |= (byte & 0x7f) << shift;
      if (byte & 0x80 == 0) return r;
      shift += 7;
      if (shift > 63) throw const FormatException('varint inválido');
    }
  }

  /// Próximo campo: (número, tipo) — tipo 0 varint, 1 64-bit, 2 bytes, 5 32-bit.
  (int, int) proximo() {
    final k = _varint();
    return (k >> 3, k & 7);
  }

  int varint() => _varint();

  Uint8List bytes() {
    final n = _varint();
    if (n < 0 || _p + n > _b.length) {
      throw const FormatException('protobuf truncado');
    }
    final r = Uint8List.sublistView(_b, _p, _p + n);
    _p += n;
    return r;
  }

  String texto() => utf8.decode(bytes(), allowMalformed: true);

  void pular(int tipo) {
    switch (tipo) {
      case 0:
        _varint();
      case 1:
        _p += 8;
      case 2:
        final n = _varint();
        _p += n;
      case 5:
        _p += 4;
      default:
        throw FormatException('tipo protobuf $tipo não suportado');
    }
    if (_p > _b.length) throw const FormatException('protobuf truncado');
  }

  /// Lê todos os campos de nível superior: número → lista de valores
  /// (int para varint, Uint8List para bytes).
  static Map<int, List<Object>> campos(Uint8List b) {
    final r = ProtoLeitor(b);
    final out = <int, List<Object>>{};
    while (!r.fim) {
      final (n, t) = r.proximo();
      switch (t) {
        case 0:
          out.putIfAbsent(n, () => []).add(r.varint());
        case 2:
          out.putIfAbsent(n, () => []).add(r.bytes());
        default:
          r.pular(t);
      }
    }
    return out;
  }
}

/// Escritor mínimo (usado na exportação para o campo `meta`).
class ProtoEscritor {
  final _out = BytesBuilder();

  void _varint(int v) {
    var x = v;
    while (x >= 0x80) {
      _out.addByte((x & 0x7f) | 0x80);
      x >>= 7;
    }
    _out.addByte(x);
  }

  void varint(int campo, int v) {
    _varint(campo << 3);
    _varint(v);
  }

  void bytes(int campo, List<int> v) {
    _varint((campo << 3) | 2);
    _varint(v.length);
    _out.add(v);
  }

  void texto(int campo, String v) => bytes(campo, utf8.encode(v));

  Uint8List paraBytes() => _out.toBytes();
}
