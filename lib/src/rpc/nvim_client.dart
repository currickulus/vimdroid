import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'msgpack.dart';

class NvimRpcException implements Exception {
  NvimRpcException(this.message);
  final String message;
  @override
  String toString() => 'NvimRpcException: $message';
}

/// Neovim msgpack-RPC client over TCP (`nvim --headless --listen host:port`).
class NvimClient {
  NvimClient();

  static const MsgpackCodec codec = MsgpackCodec();

  Socket? _socket;
  final MsgpackStreamDecoder _decoder = MsgpackStreamDecoder();
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};
  final StreamController<List<Object?>> _redraws =
      StreamController<List<Object?>>.broadcast();
  final StreamController<String> _errors = StreamController<String>.broadcast();
  final StreamController<void> _disconnects = StreamController<void>.broadcast();
  int _nextMsgid = 1;
  bool connected = false;
  bool _localClose = false;

  Stream<List<Object?>> get redraws => _redraws.stream;
  Stream<String> get errors => _errors.stream;
  Stream<void> get disconnects => _disconnects.stream;

  void _markDisconnected() {
    connected = false;
    if (_localClose || _disconnects.isClosed) {
      return;
    }
    _disconnects.add(null);
  }

  Future<void> connect(String host, int port) async {
    await close();
    final Socket socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 5),
    );
    _socket = socket;
    _localClose = false;
    connected = true;
    socket.listen(
      _onData,
      onError: (Object error) {
        _errors.add(error.toString());
        _markDisconnected();
      },
      onDone: () {
        _markDisconnected();
      },
      cancelOnError: true,
    );
  }

  Future<Object?> request(String method, [List<Object?> params = const <Object?>[]]) {
    final Socket? socket = _socket;
    if (socket == null || !connected) {
      return Future<Object?>.error(NvimRpcException('Not connected'));
    }
    final int msgid = _nextMsgid++;
    final Completer<Object?> completer = Completer<Object?>();
    _pending[msgid] = completer;
    final Uint8List payload = codec.encode(<Object?>[0, msgid, method, params]);
    socket.add(payload);
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _pending.remove(msgid);
        throw NvimRpcException('RPC timeout for $method');
      },
    );
  }

  Future<void> attachUi(int width, int height) async {
    await request('nvim_ui_attach', <Object?>[
      width,
      height,
      <String, Object?>{
        'rgb': true,
        'ext_linegrid': true,
        'ext_popupmenu': false,
        'ext_cmdline': false,
      },
    ]);
  }

  Future<void> input(String keys) async {
    await request('nvim_input', <Object?>[keys]);
  }

  Future<void> tryResize(int width, int height) async {
    await request('nvim_ui_try_resize', <Object?>[width, height]);
  }

  /// Move the remote cursor to a UI grid cell.
  Future<void> clickGrid(int row, int col) async {
    await request('nvim_input_mouse', <Object?>[
      'left',
      'press',
      '',
      0,
      row,
      col,
    ]);
    await request('nvim_input_mouse', <Object?>[
      'left',
      'release',
      '',
      0,
      row,
      col,
    ]);
  }

  Future<void> setCursor(int line, int col) async {
    await request('nvim_win_set_cursor', <Object?>[
      0,
      <Object?>[line + 1, col],
    ]);
  }

  Future<void> close() async {
    _localClose = true;
    connected = false;
    for (final Completer<Object?> pending in _pending.values) {
      if (!pending.isCompleted) {
        pending.completeError(NvimRpcException('Connection closed'));
      }
    }
    _pending.clear();
    await _socket?.close();
    _socket = null;
    _localClose = false;
  }

  void dispose() {
    unawaited(close());
    unawaited(_redraws.close());
    unawaited(_errors.close());
    unawaited(_disconnects.close());
  }

  void _onData(Uint8List data) {
    _decoder.add(data);
    for (final Object? value in _decoder.takeValues()) {
      _handleMessage(value);
    }
  }

  void _handleMessage(Object? value) {
    if (value is! List || value.isEmpty) {
      return;
    }
    final int type = value[0] is int ? value[0]! as int : -1;
    if (type == 1 && value.length >= 4) {
      final int msgid = value[1] is int ? value[1]! as int : -1;
      final Completer<Object?>? completer = _pending.remove(msgid);
      if (completer == null || completer.isCompleted) {
        return;
      }
      if (value[2] != null) {
        completer.completeError(NvimRpcException(value[2].toString()));
      } else {
        completer.complete(value[3]);
      }
      return;
    }
    if (type == 2 && value.length >= 3) {
      final String method = value[1].toString();
      final Object? params = value[2];
      if (method == 'redraw' && params is List) {
        _redraws.add(params.cast<Object?>());
      }
    }
  }
}

/// Encode a request the same way the TCP client does. Used by tests.
Uint8List encodeRpcRequest(int msgid, String method, List<Object?> params) {
  return NvimClient.codec.encode(<Object?>[0, msgid, method, params]);
}

List<Object?> decodeRpcMessage(Uint8List bytes) {
  final Object? value = NvimClient.codec.decode(bytes);
  if (value is! List) {
    throw const FormatException('RPC message must be an array');
  }
  return value.cast<Object?>();
}
