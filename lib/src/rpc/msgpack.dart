import 'dart:convert';
import 'dart:typed_data';

/// Minimal MessagePack codec covering Neovim msgpack-RPC values.
class MsgpackCodec {
  const MsgpackCodec();

  Uint8List encode(Object? value) {
    final BytesBuilder out = BytesBuilder(copy: false);
    _encode(out, value);
    return out.takeBytes();
  }

  Object? decode(Uint8List bytes) {
    final MsgpackReader reader = MsgpackReader(bytes);
    final Object? value = reader.read();
    if (!reader.isDone) {
      throw const FormatException('Trailing bytes after MessagePack value');
    }
    return value;
  }

  void _encode(BytesBuilder out, Object? value) {
    if (value == null) {
      out.addByte(0xc0);
      return;
    }
    if (value is bool) {
      out.addByte(value ? 0xc3 : 0xc2);
      return;
    }
    if (value is int) {
      _encodeInt(out, value);
      return;
    }
    if (value is double) {
      out.addByte(0xcb);
      final ByteData data = ByteData(8)..setFloat64(0, value);
      out.add(data.buffer.asUint8List());
      return;
    }
    if (value is String) {
      final List<int> bytes = utf8.encode(value);
      if (bytes.length < 32) {
        out.addByte(0xa0 | bytes.length);
      } else if (bytes.length <= 0xff) {
        out.addByte(0xd9);
        out.addByte(bytes.length);
      } else if (bytes.length <= 0xffff) {
        out.addByte(0xda);
        out.add(_u16(bytes.length));
      } else {
        out.addByte(0xdb);
        out.add(_u32(bytes.length));
      }
      out.add(bytes);
      return;
    }
    if (value is Uint8List) {
      if (value.length <= 0xff) {
        out.addByte(0xc4);
        out.addByte(value.length);
      } else if (value.length <= 0xffff) {
        out.addByte(0xc5);
        out.add(_u16(value.length));
      } else {
        out.addByte(0xc6);
        out.add(_u32(value.length));
      }
      out.add(value);
      return;
    }
    if (value is List) {
      if (value.length < 16) {
        out.addByte(0x90 | value.length);
      } else if (value.length <= 0xffff) {
        out.addByte(0xdc);
        out.add(_u16(value.length));
      } else {
        out.addByte(0xdd);
        out.add(_u32(value.length));
      }
      for (final Object? item in value) {
        _encode(out, item);
      }
      return;
    }
    if (value is Map) {
      if (value.length < 16) {
        out.addByte(0x80 | value.length);
      } else if (value.length <= 0xffff) {
        out.addByte(0xde);
        out.add(_u16(value.length));
      } else {
        out.addByte(0xdf);
        out.add(_u32(value.length));
      }
      value.forEach((Object? key, Object? item) {
        _encode(out, key);
        _encode(out, item);
      });
      return;
    }
    throw ArgumentError('Unsupported MessagePack value: ${value.runtimeType}');
  }

  void _encodeInt(BytesBuilder out, int value) {
    if (value >= 0 && value < 128) {
      out.addByte(value);
      return;
    }
    if (value < 0 && value >= -32) {
      out.addByte(value & 0xff);
      return;
    }
    if (value >= 0 && value <= 0xff) {
      out.addByte(0xcc);
      out.addByte(value);
      return;
    }
    if (value >= 0 && value <= 0xffff) {
      out.addByte(0xcd);
      out.add(_u16(value));
      return;
    }
    if (value >= 0 && value <= 0xffffffff) {
      out.addByte(0xce);
      out.add(_u32(value));
      return;
    }
    if (value >= -128 && value < 0) {
      out.addByte(0xd0);
      out.addByte(value & 0xff);
      return;
    }
    if (value >= -32768 && value < 0) {
      out.addByte(0xd1);
      out.add(_u16(value & 0xffff));
      return;
    }
    if (value >= -2147483648 && value < 0) {
      out.addByte(0xd2);
      out.add(_u32(value & 0xffffffff));
      return;
    }
    out.addByte(0xd3);
    final ByteData data = ByteData(8)..setInt64(0, value);
    out.add(data.buffer.asUint8List());
  }

  List<int> _u16(int value) => <int>[(value >> 8) & 0xff, value & 0xff];

  List<int> _u32(int value) => <int>[
        (value >> 24) & 0xff,
        (value >> 16) & 0xff,
        (value >> 8) & 0xff,
        value & 0xff,
      ];
}

class MsgpackExt {
  const MsgpackExt(this.type, this.data);
  final int type;
  final Uint8List data;
}

/// Incremental reader that can stop when a TCP chunk is incomplete.
class MsgpackReader {
  MsgpackReader(this.bytes, [this.offset = 0]);

  final Uint8List bytes;
  int offset;

  bool get isDone => offset >= bytes.length;

  /// Returns null when more bytes are required.
  Object? tryRead() {
    final int start = offset;
    try {
      return read();
    } on FormatException {
      offset = start;
      return _Incomplete.marker;
    } on RangeError {
      offset = start;
      return _Incomplete.marker;
    }
  }

  Object? read() {
    final int b = _byte();
    if (b <= 0x7f) {
      return b;
    }
    if (b >= 0xe0) {
      return b - 0x100;
    }
    if (b >= 0xa0 && b <= 0xbf) {
      return _str(b & 0x1f);
    }
    if (b >= 0x90 && b <= 0x9f) {
      return _array(b & 0x0f);
    }
    if (b >= 0x80 && b <= 0x8f) {
      return _map(b & 0x0f);
    }
    switch (b) {
      case 0xc0:
        return null;
      case 0xc2:
        return false;
      case 0xc3:
        return true;
      case 0xc4:
        return _bin(_byte());
      case 0xc5:
        return _bin(_u16());
      case 0xc6:
        return _bin(_u32());
      case 0xc7:
        return _ext(_byte());
      case 0xc8:
        return _ext(_u16());
      case 0xc9:
        return _ext(_u32());
      case 0xca:
        return _f32();
      case 0xcb:
        return _f64();
      case 0xcc:
        return _byte();
      case 0xcd:
        return _u16();
      case 0xce:
        return _u32();
      case 0xcf:
        return _u64();
      case 0xd0:
        return _i8();
      case 0xd1:
        return _i16();
      case 0xd2:
        return _i32();
      case 0xd3:
        return _i64();
      case 0xd4:
        return _extFixed(1);
      case 0xd5:
        return _extFixed(2);
      case 0xd6:
        return _extFixed(4);
      case 0xd7:
        return _extFixed(8);
      case 0xd8:
        return _extFixed(16);
      case 0xd9:
        return _str(_byte());
      case 0xda:
        return _str(_u16());
      case 0xdb:
        return _str(_u32());
      case 0xdc:
        return _array(_u16());
      case 0xdd:
        return _array(_u32());
      case 0xde:
        return _map(_u16());
      case 0xdf:
        return _map(_u32());
      default:
        throw FormatException('Unknown MessagePack tag 0x${b.toRadixString(16)}');
    }
  }

  int _byte() {
    if (offset >= bytes.length) {
      throw const FormatException('Unexpected end of MessagePack data');
    }
    return bytes[offset++];
  }

  int _u16() => (_byte() << 8) | _byte();
  int _u32() => (_byte() << 24) | (_byte() << 16) | (_byte() << 8) | _byte();
  int _u64() {
    final int hi = _u32();
    final int lo = _u32();
    return (hi << 32) | lo;
  }

  int _i8() {
    final int v = _byte();
    return v >= 0x80 ? v - 0x100 : v;
  }

  int _i16() {
    final int v = _u16();
    return v >= 0x8000 ? v - 0x10000 : v;
  }

  int _i32() {
    final int v = _u32();
    return v >= 0x80000000 ? v - 0x100000000 : v;
  }

  int _i64() {
    final ByteData data = ByteData.sublistView(bytes, offset, offset + 8);
    offset += 8;
    return data.getInt64(0);
  }

  double _f32() {
    final ByteData data = ByteData.sublistView(bytes, offset, offset + 4);
    offset += 4;
    return data.getFloat32(0);
  }

  double _f64() {
    final ByteData data = ByteData.sublistView(bytes, offset, offset + 8);
    offset += 8;
    return data.getFloat64(0);
  }

  String _str(int length) {
    final Uint8List slice = _take(length);
    return utf8.decode(slice);
  }

  Uint8List _bin(int length) => _take(length);

  MsgpackExt _ext(int length) {
    final int type = _i8();
    return MsgpackExt(type, _take(length));
  }

  MsgpackExt _extFixed(int length) {
    final int type = _i8();
    return MsgpackExt(type, _take(length));
  }

  List<Object?> _array(int length) {
    return List<Object?>.generate(length, (_) => read());
  }

  Map<Object?, Object?> _map(int length) {
    final Map<Object?, Object?> map = <Object?, Object?>{};
    for (int i = 0; i < length; i++) {
      map[read()] = read();
    }
    return map;
  }

  Uint8List _take(int length) {
    if (offset + length > bytes.length) {
      throw const FormatException('Unexpected end of MessagePack data');
    }
    final Uint8List slice = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;
    return slice;
  }
}

class _Incomplete {
  static const Object marker = Object();
  static bool isMarker(Object? value) => identical(value, marker);
}

bool isIncompleteMsgpack(Object? value) => _Incomplete.isMarker(value);

/// Pull complete MessagePack values out of a growing TCP buffer.
class MsgpackStreamDecoder {
  final List<int> _buffer = <int>[];

  void add(List<int> chunk) => _buffer.addAll(chunk);

  List<Object?> takeValues() {
    final List<Object?> values = <Object?>[];
    while (_buffer.isNotEmpty) {
      final Uint8List bytes = Uint8List.fromList(_buffer);
      final MsgpackReader reader = MsgpackReader(bytes);
      final Object? value = reader.tryRead();
      if (isIncompleteMsgpack(value)) {
        break;
      }
      values.add(value);
      _buffer.removeRange(0, reader.offset);
    }
    return values;
  }
}
