import 'dart:ui';

import '../languages/syntax.dart';
import '../models/editor_frame.dart';
import '../models/vim_mode.dart';
import '../theme/tokyonight.dart';
import 'vim_engine.dart';

class FrameBuilder {
  static EditorFrame fromEngine(
    VimEngine engine, {
    required int rows,
    required int cols,
  }) {
    engine.applyScrollOff(rows);
    final int numberWidth = engine.options.number || engine.options.relativenumber
        ? engine.lines.length.toString().length.clamp(2, 6)
        : 0;
    final int signWidth = engine.options.signcolumn == 'yes' ? 2 : 0;
    final int gutter = signWidth + (numberWidth == 0 ? 0 : numberWidth + 1);

    final List<List<GridCell>> cells = <List<GridCell>>[];
    for (int r = 0; r < rows; r++) {
      final int lineIndex = engine.topLine + r;
      final List<GridCell> row = List<GridCell>.generate(
        cols,
        (_) => const GridCell(text: ' ', fg: TokyoNight.fg, bg: TokyoNight.bg),
      );
      if (lineIndex >= engine.lines.length) {
        if (gutter < cols) {
          row[0] = const GridCell(text: '~', fg: TokyoNight.blue, bg: TokyoNight.bg);
        }
        cells.add(row);
        continue;
      }
      final bool cursorLine = engine.options.cursorline && lineIndex == engine.cursor.line;
      final Color baseBg = cursorLine ? TokyoNight.cursorLine : TokyoNight.bg;
      for (int c = 0; c < cols; c++) {
        row[c] = GridCell(text: ' ', fg: TokyoNight.fg, bg: baseBg);
      }
      if (signWidth > 0) {
        final bool hasDiag = engine.diagnostics.any((Diagnostic d) => d.line == lineIndex);
        row[0] = GridCell(
          text: hasDiag ? '●' : ' ',
          fg: hasDiag ? TokyoNight.red : TokyoNight.fgGutter,
          bg: baseBg,
        );
      }
      if (numberWidth > 0) {
        final String label = _lineNumber(engine, lineIndex, numberWidth);
        for (int i = 0; i < label.length && signWidth + i < cols; i++) {
          row[signWidth + i] = GridCell(
            text: label[i],
            fg: lineIndex == engine.cursor.line ? TokyoNight.yellow : TokyoNight.fgGutter,
            bg: baseBg,
          );
        }
      }
      final String text = engine.lines[lineIndex];
      final List<Color> colors = colorsForLine(text, engine.filetype);
      for (int i = 0; i < text.length; i++) {
        final int col = gutter + i;
        if (col >= cols) {
          break;
        }
        final bool selected = engine.isVisualSelected(lineIndex, i);
        row[col] = GridCell(
          text: text[i],
          fg: colors[i],
          bg: selected ? TokyoNight.bgVisual : baseBg,
        );
      }
      cells.add(row);
    }

    final int cursorRow = (engine.cursor.line - engine.topLine).clamp(0, rows - 1);
    final int cursorCol = (gutter + engine.cursor.col).clamp(0, cols - 1);
    final String dirty = engine.modified ? ' [+]' : '';
    final String name = engine.path ?? '[No Name]';
    return EditorFrame(
      rows: rows,
      cols: cols,
      cells: cells,
      cursorRow: cursorRow,
      cursorCol: cursorCol,
      cursorShape: engine.mode.cursorShape,
      mode: engine.mode,
      statusLeft: '${engine.mode.label}  $name$dirty',
      statusRight:
          '${engine.filetype}  ${engine.cursor.line + 1}:${engine.cursor.col + 1}  ${engine.options.colorscheme}',
      cmdline: engine.mode == VimMode.command
          ? ':${engine.commandLine}'
          : engine.mode == VimMode.search
              ? '/${engine.commandLine}'
              : '',
      message: engine.message,
      filename: name,
      filetype: engine.filetype,
      modified: engine.modified,
      pending: engine.pending,
    );
  }

  static String _lineNumber(VimEngine engine, int lineIndex, int width) {
    final int abs = lineIndex + 1;
    if (engine.options.relativenumber && lineIndex != engine.cursor.line) {
      final int rel = (lineIndex - engine.cursor.line).abs();
      if (engine.options.number) {
        return rel.toString().padLeft(width);
      }
      return rel.toString().padLeft(width);
    }
    return abs.toString().padLeft(width);
  }

  static int gutterWidth(VimEngine engine) {
    final int numberWidth = engine.options.number || engine.options.relativenumber
        ? engine.lines.length.toString().length.clamp(2, 6)
        : 0;
    final int signWidth = engine.options.signcolumn == 'yes' ? 2 : 0;
    return signWidth + (numberWidth == 0 ? 0 : numberWidth + 1);
  }
}
