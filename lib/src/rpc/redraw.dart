import 'dart:ui';

import '../models/editor_frame.dart';
import '../models/vim_mode.dart';
import '../theme/tokyonight.dart';

/// In-memory Neovim grid updated from `redraw` events (`ext_linegrid`).
class NvimGrid {
  NvimGrid({this.width = 80, this.height = 24}) {
    _resize(width, height);
  }

  int width;
  int height;
  int cursorRow = 0;
  int cursorCol = 0;
  VimMode mode = VimMode.normal;
  String modeName = 'normal';
  Color defaultFg = TokyoNight.fg;
  Color defaultBg = TokyoNight.bg;
  Color defaultSp = TokyoNight.red;
  final Map<int, HighlightAttr> highlights = <int, HighlightAttr>{};
  late List<List<GridCell>> cells;
  String cmdline = '';
  String message = '';
  bool flushed = false;
  int flushCount = 0;

  void _resize(int w, int h) {
    width = w;
    height = h;
    cells = List<List<GridCell>>.generate(
      height,
      (_) => List<GridCell>.generate(
        width,
        (_) => GridCell(text: ' ', fg: defaultFg, bg: defaultBg),
      ),
    );
  }

  String lineText(int row) {
    if (row < 0 || row >= cells.length) {
      return '';
    }
    return cells[row].map((GridCell c) => c.text).join();
  }

  EditorFrame toFrame({String filename = 'nvim', String filetype = ''}) {
    return EditorFrame(
      rows: height,
      cols: width,
      cells: cells
          .map((List<GridCell> row) => List<GridCell>.from(row))
          .toList(),
      cursorRow: cursorRow.clamp(0, height - 1),
      cursorCol: cursorCol.clamp(0, width - 1),
      cursorShape: mode.cursorShape,
      mode: mode,
      statusLeft: mode.label,
      statusRight: '$filename  ${cursorRow + 1}:${cursorCol + 1}',
      cmdline: cmdline,
      message: message,
      filename: filename,
      filetype: filetype,
      modified: false,
      pending: '',
    );
  }
}

class RedrawHandler {
  RedrawHandler(this.grid);

  final NvimGrid grid;

  /// Handle a Neovim `redraw` notification parameter list.
  void handle(List<Object?> events) {
    grid.flushed = false;
    for (final Object? raw in events) {
      if (raw is! List || raw.isEmpty) {
        continue;
      }
      final String name = raw.first.toString();
      for (int i = 1; i < raw.length; i++) {
        final Object? args = raw[i];
        if (args is List) {
          _dispatch(name, args);
        }
      }
    }
  }

  void _dispatch(String name, List<Object?> args) {
    switch (name) {
      case 'grid_resize':
        if (args.length >= 3) {
          grid._resize(_asInt(args[1]), _asInt(args[2]));
        }
        break;
      case 'grid_clear':
        grid._resize(grid.width, grid.height);
        break;
      case 'grid_cursor_goto':
        if (args.length >= 3) {
          grid.cursorRow = _asInt(args[1]);
          grid.cursorCol = _asInt(args[2]);
        }
        break;
      case 'grid_line':
        _gridLine(args);
        break;
      case 'grid_scroll':
        _gridScroll(args);
        break;
      case 'hl_attr_define':
        _hlAttrDefine(args);
        break;
      case 'default_colors_set':
        if (args.length >= 2) {
          grid.defaultFg = _rgb(_asInt(args[0]), grid.defaultFg);
          grid.defaultBg = _rgb(_asInt(args[1]), grid.defaultBg);
        }
        break;
      case 'mode_change':
        if (args.isNotEmpty) {
          grid.modeName = args[0].toString();
          grid.mode = _modeFromName(grid.modeName);
        }
        break;
      case 'cmdline_show':
        grid.cmdline = _cmdlineText(args);
        break;
      case 'cmdline_hide':
        grid.cmdline = '';
        break;
      case 'msg_show':
        grid.message = _msgText(args);
        break;
      case 'msg_clear':
        grid.message = '';
        break;
      case 'flush':
        grid.flushed = true;
        grid.flushCount++;
        break;
    }
  }

  void _gridLine(List<Object?> args) {
    if (args.length < 4) {
      return;
    }
    final int row = _asInt(args[1]);
    int col = _asInt(args[2]);
    final Object? cells = args[3];
    if (row < 0 || row >= grid.height || cells is! List) {
      return;
    }
    int hl = 0;
    for (final Object? cell in cells) {
      if (cell is! List || cell.isEmpty) {
        continue;
      }
      final String text = cell[0].toString();
      if (cell.length >= 2 && cell[1] != null) {
        hl = _asInt(cell[1]);
      }
      final int repeat = cell.length >= 3 ? _asInt(cell[2]) : 1;
      final HighlightAttr attr =
          grid.highlights[hl] ?? const HighlightAttr();
      Color fg = attr.foreground ?? grid.defaultFg;
      Color bg = attr.background ?? grid.defaultBg;
      if (attr.reverse) {
        final Color tmp = fg;
        fg = bg;
        bg = tmp;
      }
      for (int r = 0; r < repeat; r++) {
        if (col >= 0 && col < grid.width) {
          grid.cells[row][col] = GridCell(
            text: text.isEmpty ? ' ' : text,
            fg: fg,
            bg: bg,
            bold: attr.bold,
          );
        }
        col++;
      }
    }
  }

  void _gridScroll(List<Object?> args) {
    if (args.length < 7) {
      return;
    }
    final int top = _asInt(args[1]);
    final int bot = _asInt(args[2]);
    final int left = _asInt(args[3]);
    final int right = _asInt(args[4]);
    final int rows = _asInt(args[5]);
    if (rows == 0) {
      return;
    }
    final List<List<GridCell>> copy = grid.cells
        .map((List<GridCell> row) => List<GridCell>.from(row))
        .toList();
    for (int r = top; r < bot; r++) {
      final int src = r + rows;
      for (int c = left; c < right && c < grid.width; c++) {
        if (src >= top && src < bot) {
          grid.cells[r][c] = copy[src][c];
        } else {
          grid.cells[r][c] = GridCell(
            text: ' ',
            fg: grid.defaultFg,
            bg: grid.defaultBg,
          );
        }
      }
    }
  }

  void _hlAttrDefine(List<Object?> args) {
    if (args.length < 2) {
      return;
    }
    final int id = _asInt(args[0]);
    final Object? rgb = args[1];
    Color? fg;
    Color? bg;
    bool bold = false;
    bool italic = false;
    bool underline = false;
    bool reverse = false;
    if (rgb is Map) {
      if (rgb['foreground'] != null) {
        fg = _rgb(_asInt(rgb['foreground']), grid.defaultFg);
      }
      if (rgb['background'] != null) {
        bg = _rgb(_asInt(rgb['background']), grid.defaultBg);
      }
      bold = rgb['bold'] == true;
      italic = rgb['italic'] == true;
      underline = rgb['underline'] == true;
      reverse = rgb['reverse'] == true;
    }
    grid.highlights[id] = HighlightAttr(
      foreground: fg,
      background: bg,
      bold: bold,
      italic: italic,
      underline: underline,
      reverse: reverse,
    );
  }

  String _cmdlineText(List<Object?> args) {
    if (args.isEmpty || args[0] is! List) {
      return args.length > 2 ? args[2].toString() : '';
    }
    final StringBuffer buf = StringBuffer();
    if (args.length > 2) {
      buf.write(args[2]);
    }
    for (final Object? chunk in args[0]! as List) {
      if (chunk is List && chunk.length >= 2) {
        buf.write(chunk[1]);
      }
    }
    return buf.toString();
  }

  String _msgText(List<Object?> args) {
    if (args.length < 2 || args[1] is! List) {
      return '';
    }
    final StringBuffer buf = StringBuffer();
    for (final Object? chunk in args[1]! as List) {
      if (chunk is List && chunk.length >= 2) {
        buf.write(chunk[1]);
      }
    }
    return buf.toString();
  }

  VimMode _modeFromName(String name) {
    if (name.startsWith('insert')) {
      return VimMode.insert;
    }
    if (name.startsWith('replace')) {
      return VimMode.replace;
    }
    if (name.contains('visual') && name.contains('line')) {
      return VimMode.visualLine;
    }
    if (name.contains('visual')) {
      return VimMode.visual;
    }
    if (name.startsWith('cmdline')) {
      return VimMode.command;
    }
    return VimMode.normal;
  }

  int _asInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is double) {
      return value.toInt();
    }
    return int.tryParse(value.toString()) ?? 0;
  }

  Color _rgb(int value, Color fallback) {
    if (value < 0) {
      return fallback;
    }
    return Color(0xFF000000 | value);
  }
}
