import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../decoder/decoder_trie.dart';
import '../theme/tokyonight.dart';

class DecoderRing extends StatelessWidget {
  const DecoderRing({
    super.key,
    required this.session,
    required this.center,
    required this.radius,
    required this.onChoose,
    required this.onBack,
    required this.onExecute,
    required this.onDismiss,
  });

  final DecoderSession session;
  final Offset center;
  final double radius;
  final ValueChanged<String> onChoose;
  final VoidCallback onBack;
  final VoidCallback onExecute;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final List<DecoderNode> choices = session.choices;
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: const ColoredBox(color: Color(0x66000000)),
          ),
        ),
        Positioned(
          left: center.dx - radius,
          top: center.dy - radius,
          width: radius * 2,
          height: radius * 2,
          child: GestureDetector(
            onTap: () {},
            child: CustomPaint(
              painter: _RingPainter(count: choices.length),
              child: Stack(
                children: <Widget>[
                  for (int i = 0; i < choices.length; i++)
                    _wedge(choices[i], i, choices.length),
                  Center(child: _hub()),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _hub() {
    final String label = session.sequence.isEmpty ? '·' : session.sequence;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (session.canGoBack)
          IconButton(
            key: const Key('decoder-back'),
            visualDensity: VisualDensity.compact,
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, color: TokyoNight.fg, size: 18),
          ),
        Text(
          label,
          key: const Key('decoder-sequence'),
          style: const TextStyle(
            color: TokyoNight.yellow,
            fontFamily: TokyoNight.fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (session.canExecute)
          TextButton(
            key: const Key('decoder-execute'),
            onPressed: onExecute,
            child: const Text('⏎', style: TextStyle(color: TokyoNight.green, fontSize: 18)),
          ),
      ],
    );
  }

  Widget _wedge(DecoderNode node, int index, int count) {
    final double angle = -math.pi / 2 + (2 * math.pi * index / count);
    final double orbit = radius * 0.68;
    final double x = radius + orbit * math.cos(angle) - 22;
    final double y = radius + orbit * math.sin(angle) - 22;
    return Positioned(
      left: x,
      top: y,
      child: Material(
        color: TokyoNight.bgHighlight,
        shape: const CircleBorder(),
        child: InkWell(
          key: Key('decoder-wedge-${node.id == ' ' ? 'leader' : node.id}'),
          customBorder: const CircleBorder(),
          onTap: () => onChoose(node.id),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Text(
                node.label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: TokyoNight.fg,
                  fontFamily: TokyoNight.fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.count});
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2, size.height / 2);
    final Paint ring = Paint()
      ..color = TokyoNight.bgDark
      ..style = PaintingStyle.fill;
    canvas.drawCircle(c, size.width / 2, ring);
    final Paint stroke = Paint()
      ..color = TokyoNight.blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(c, size.width / 2 - 2, stroke);
    canvas.drawCircle(c, size.width * 0.22, stroke);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.count != count;
}
