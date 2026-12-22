import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/rpc/msgpack.dart';
import 'package:vimdroid/src/rpc/nvim_client.dart';
import 'package:vimdroid/src/rpc/redraw.dart';

void main() {
  const MsgpackCodec codec = MsgpackCodec();

  test('encodes and decodes a Neovim RPC request', () {
    final Uint8List bytes = encodeRpcRequest(1, 'nvim_ui_attach', <Object?>[
      80,
      24,
      <String, Object?>{'ext_linegrid': true, 'rgb': true},
    ]);
    final List<Object?> message = decodeRpcMessage(bytes);
    expect(message[0], 0);
    expect(message[1], 1);
    expect(message[2], 'nvim_ui_attach');
    final List<Object?> params = (message[3]! as List).cast<Object?>();
    expect(params[0], 80);
    expect(params[1], 24);
    final Map<Object?, Object?> opts = params[2]! as Map<Object?, Object?>;
    expect(opts['ext_linegrid'], isTrue);
  });

  test('round-trips strings, arrays, maps, and negative ints', () {
    final Object? value = codec.decode(
      codec.encode(<Object?>[
        'redraw',
        -3,
        <String, Object?>{'ok': true},
      ]),
    );
    expect(value, <Object?>[
      'redraw',
      -3,
      <Object?, Object?>{'ok': true},
    ]);
  });

  test('stream decoder waits for a complete value', () {
    final Uint8List bytes = codec.encode(<Object?>[2, 'redraw', <Object?>[]]);
    final MsgpackStreamDecoder decoder = MsgpackStreamDecoder();
    decoder.add(bytes.sublist(0, 2));
    expect(decoder.takeValues(), isEmpty);
    decoder.add(bytes.sublist(2));
    expect(decoder.takeValues(), hasLength(1));
  });

  test('redraw handler applies grid_line, cursor, and flush', () {
    final NvimGrid grid = NvimGrid(width: 8, height: 3);
    final RedrawHandler handler = RedrawHandler(grid);
    handler.handle(<Object?>[
      <Object?>[
        'grid_resize',
        <Object?>[1, 8, 3],
      ],
      <Object?>[
        'hl_attr_define',
        <Object?>[
          1,
          <String, Object?>{'foreground': 0xc0caf5, 'background': 0x1a1b26},
          <String, Object?>{},
          <Object?>[],
        ],
      ],
      <Object?>[
        'grid_line',
        <Object?>[
          1,
          0,
          0,
          <Object?>[
            <Object?>['h', 1],
            <Object?>['i', 1],
          ],
          false,
        ],
      ],
      <Object?>[
        'grid_cursor_goto',
        <Object?>[1, 0, 1],
      ],
      <Object?>[
        'mode_change',
        <Object?>['insert', 1],
      ],
      <Object?>['flush', <Object?>[]],
    ]);
    expect(grid.lineText(0).startsWith('hi'), isTrue);
    expect(grid.cursorCol, 1);
    expect(grid.modeName, 'insert');
    expect(grid.flushed, isTrue);
    expect(grid.flushCount, 1);
  });

  test('grid_scroll shifts lines up', () {
    final NvimGrid grid = NvimGrid(width: 4, height: 3);
    final RedrawHandler handler = RedrawHandler(grid);
    handler.handle(<Object?>[
      <Object?>[
        'grid_line',
        <Object?>[
          1,
          1,
          0,
          <Object?>[
            <Object?>['a'],
          ],
        ],
      ],
      <Object?>[
        'grid_scroll',
        <Object?>[1, 0, 3, 0, 4, 1, 0],
      ],
    ]);
    expect(grid.lineText(0).startsWith('a'), isTrue);
  });
}
