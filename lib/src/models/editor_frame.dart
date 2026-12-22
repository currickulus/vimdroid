import 'dart:ui';

import 'vim_mode.dart';

class GridCell {
  const GridCell({
    required this.text,
    required this.fg,
    required this.bg,
    this.bold = false,
  });

  final String text;
  final Color fg;
  final Color bg;
  final bool bold;

  GridCell copyWith({String? text, Color? fg, Color? bg, bool? bold}) {
    return GridCell(
      text: text ?? this.text,
      fg: fg ?? this.fg,
      bg: bg ?? this.bg,
      bold: bold ?? this.bold,
    );
  }
}

class EditorFrame {
  const EditorFrame({
    required this.rows,
    required this.cols,
    required this.cells,
    required this.cursorRow,
    required this.cursorCol,
    required this.cursorShape,
    required this.mode,
    required this.statusLeft,
    required this.statusRight,
    required this.cmdline,
    required this.message,
    required this.filename,
    required this.filetype,
    required this.modified,
    required this.pending,
  });

  final int rows;
  final int cols;
  final List<List<GridCell>> cells;
  final int cursorRow;
  final int cursorCol;
  final CursorShape cursorShape;
  final VimMode mode;
  final String statusLeft;
  final String statusRight;
  final String cmdline;
  final String message;
  final String filename;
  final String filetype;
  final bool modified;
  final String pending;

  String lineText(int row) {
    if (row < 0 || row >= cells.length) {
      return '';
    }
    return cells[row].map((GridCell c) => c.text).join();
  }
}

class HighlightAttr {
  const HighlightAttr({
    this.foreground,
    this.background,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.reverse = false,
  });

  final Color? foreground;
  final Color? background;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool reverse;
}
