import 'package:material_ui/material_ui.dart';

import '../models/editor_frame.dart';
import '../models/vim_mode.dart';
import '../theme/tokyonight.dart';

class GridCanvas extends StatefulWidget {
  const GridCanvas({
    super.key,
    required this.frame,
    required this.cellWidth,
    required this.cellHeight,
  });

  final EditorFrame frame;
  final double cellWidth;
  final double cellHeight;

  @override
  State<GridCanvas> createState() => _GridCanvasState();
}

class _GridCanvasState extends State<GridCanvas> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
    );
    _to = _cursorOffset(widget.frame);
    _from = _to;
  }

  @override
  void didUpdateWidget(covariant GridCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final Offset next = _cursorOffset(widget.frame);
    if (next != _to) {
      _from = Offset.lerp(_from, _to, _controller.value) ?? _to;
      _to = next;
      _controller.forward(from: 0);
    }
  }

  Offset _cursorOffset(EditorFrame frame) {
    return Offset(frame.cursorCol * widget.cellWidth, frame.cursorRow * widget.cellHeight);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final Offset cursor = Offset.lerp(_from, _to, Curves.easeOut.transform(_controller.value)) ?? _to;
        return CustomPaint(
          painter: _GridPainter(
            frame: widget.frame,
            cellWidth: widget.cellWidth,
            cellHeight: widget.cellHeight,
            cursor: cursor,
            trail: _from,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.frame,
    required this.cellWidth,
    required this.cellHeight,
    required this.cursor,
    required this.trail,
  });

  final EditorFrame frame;
  final double cellWidth;
  final double cellHeight;
  final Offset cursor;
  final Offset trail;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = TokyoNight.bg);
    final TextPainter painter = TextPainter(textDirection: TextDirection.ltr);
    for (int r = 0; r < frame.rows && r < frame.cells.length; r++) {
      for (int c = 0; c < frame.cols && c < frame.cells[r].length; c++) {
        final GridCell cell = frame.cells[r][c];
        final Rect rect = Rect.fromLTWH(c * cellWidth, r * cellHeight, cellWidth, cellHeight);
        if (cell.bg != TokyoNight.bg) {
          canvas.drawRect(rect, Paint()..color = cell.bg);
        }
        if (cell.text != ' ') {
          painter.text = TextSpan(
            text: cell.text,
            style: TextStyle(
              color: cell.fg,
              fontFamily: TokyoNight.fontFamily,
              fontSize: cellHeight * 0.72,
              fontWeight: cell.bold ? FontWeight.bold : FontWeight.normal,
              height: 1,
            ),
          );
          painter.layout();
          painter.paint(canvas, Offset(rect.left, rect.top + 1));
        }
      }
    }

    final Paint trailPaint = Paint()..color = TokyoNight.blue.withValues(alpha: 0.18);
    canvas.drawRect(
      Rect.fromLTWH(trail.dx, trail.dy, cellWidth, cellHeight),
      trailPaint,
    );

    final Paint cursorPaint = Paint()..color = TokyoNight.cursor.withValues(alpha: 0.85);
    switch (frame.cursorShape) {
      case CursorShape.block:
        canvas.drawRect(Rect.fromLTWH(cursor.dx, cursor.dy, cellWidth, cellHeight), cursorPaint);
        break;
      case CursorShape.bar:
        canvas.drawRect(Rect.fromLTWH(cursor.dx, cursor.dy, 2, cellHeight), cursorPaint);
        break;
      case CursorShape.underline:
        canvas.drawRect(
          Rect.fromLTWH(cursor.dx, cursor.dy + cellHeight - 2, cellWidth, 2),
          cursorPaint,
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => true;
}
