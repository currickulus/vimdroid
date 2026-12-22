import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../decoder/decoder_lock.dart';
import '../decoder/decoder_trie.dart';
import '../theme/tokyonight.dart';

/// Combination-lock decoder: side-by-side vertical drums.
class DecoderRing extends StatefulWidget {
  const DecoderRing({
    super.key,
    required this.trie,
    required this.focal,
    required this.viewport,
    required this.onExecute,
    required this.onDismiss,
  });

  final DecoderTrie trie;
  final Offset focal;
  final Size viewport;
  final ValueChanged<String> onExecute;
  final VoidCallback onDismiss;

  @override
  State<DecoderRing> createState() => DecoderRingState();
}

class DecoderRingState extends State<DecoderRing> {
  static const double wheelWidth = 72;
  static const double itemExtent = 50;
  static const double boxHeight = 328;
  static const Color centerGlyph = Color(0xFFFFFFFF);
  static const Color centerGlyphAlt = Color(0xFF7DCFFF);
  static const Color dimGlyph = Color(0xFF565F89);

  late final DecoderLock lock;
  final List<FixedExtentScrollController> _controllers =
      <FixedExtentScrollController>[];
  bool _syncing = false;
  int _syncGeneration = 0;

  @visibleForTesting
  DecoderLock get decoderLock => lock;

  double get boxWidth {
    final int count = lock.wheels.length.clamp(1, 4);
    return 24 + count * wheelWidth;
  }

  @override
  void initState() {
    super.initState();
    lock = DecoderLock(widget.trie);
    _syncControllers();
  }

  @override
  void dispose() {
    for (final FixedExtentScrollController controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncControllers() {
    _syncing = true;
    final int generation = ++_syncGeneration;
    while (_controllers.length < lock.wheels.length) {
      final int wheel = _controllers.length;
      _controllers.add(FixedExtentScrollController(initialItem: lock.indexOf(wheel)));
    }
    while (_controllers.length > lock.wheels.length) {
      _controllers.removeLast().dispose();
    }
    for (int i = 0; i < lock.wheels.length; i++) {
      final FixedExtentScrollController controller = _controllers[i];
      final int target = lock.indexOf(i);
      if (controller.hasClients && controller.selectedItem != target) {
        controller.jumpToItem(target);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation == _syncGeneration) {
        _syncing = false;
      }
    });
  }

  /// Read the settled center of every drum before acting on it.
  void _captureCenteredItems() {
    final List<int> indices = <int>[];
    for (int i = 0; i < _controllers.length; i++) {
      final FixedExtentScrollController controller = _controllers[i];
      indices.add(controller.hasClients ? controller.selectedItem : lock.indexOf(i));
    }
    if (indices.isNotEmpty) {
      lock.applyIndices(indices);
    }
  }

  /// Slide a drum to [index]. Used by tests and by the wheel itself.
  void slideWheel(int wheel, int index) {
    lock.select(wheel, index);
    setState(_syncControllers);
    HapticFeedback.selectionClick();
  }

  void _onWheelChanged(int wheel, int index) {
    if (_syncing) {
      return;
    }
    final int settled = _controllers[wheel].hasClients
        ? _controllers[wheel].selectedItem
        : index;
    if (lock.indexOf(wheel) == settled) {
      return;
    }
    lock.select(wheel, settled);
    setState(_syncControllers);
    HapticFeedback.selectionClick();
  }

  void _execute() {
    _captureCenteredItems();
    if (!lock.canExecute) {
      setState(() {});
      return;
    }
    widget.onExecute(lock.confirmKeys());
  }

  Color _glyphColor(WheelItem item, bool centered) {
    if (!centered) {
      return dimGlyph;
    }
    final String label = item.label;
    final bool punctuation = label.length == 1 &&
        !RegExp(r'[A-Za-z0-9]').hasMatch(label);
    return punctuation ? centerGlyphAlt : centerGlyph;
  }

  @override
  Widget build(BuildContext context) {
    final OffsetClamp center = clampBoxCenter(
      focalX: widget.focal.dx,
      focalY: widget.focal.dy,
      viewportWidth: widget.viewport.width,
      viewportHeight: widget.viewport.height,
      boxWidth: boxWidth,
      boxHeight: boxHeight,
    );

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onDismiss,
            child: const ColoredBox(color: Color(0x99000000)),
          ),
        ),
        Positioned(
          left: center.dx - boxWidth / 2,
          top: center.dy - boxHeight / 2,
          width: boxWidth,
          height: boxHeight,
          child: GestureDetector(
            onTap: () {},
            child: Material(
              key: const Key('decoder-lock'),
              color: TokyoNight.bgDark,
              elevation: 12,
              borderRadius: BorderRadius.circular(16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: TokyoNight.blue, width: 1.6),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                  child: Column(
                    children: <Widget>[
                      _previewBar(const Key('decoder-sequence')),
                      const SizedBox(height: 6),
                      Expanded(child: _drums()),
                      const SizedBox(height: 6),
                      _previewBar(const Key('decoder-sequence-bottom')),
                      const SizedBox(height: 4),
                      _executeButton(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewBar(Key key) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: TokyoNight.bgHighlight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: centerGlyphAlt, width: 1.2),
      ),
      child: Text(
        lock.preview.isEmpty ? 'Slide a drum' : lock.preview,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: centerGlyph,
          fontFamily: TokyoNight.fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _drums() {
    return Column(
      children: <Widget>[
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              IgnorePointer(
                child: Container(
                  height: itemExtent + 8,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B4261),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: centerGlyphAlt, width: 2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < lock.wheels.length; i++) _wheel(i),
                ],
              ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (int i = 0; i < lock.wheels.length; i++)
              SizedBox(
                width: wheelWidth,
                child: Text(
                  lock.itemAt(i).hint,
                  key: Key('decoder-hint-$i'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: centerGlyphAlt,
                    fontFamily: TokyoNight.fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _wheel(int wheel) {
    final List<WheelItem> items = lock.wheels[wheel];
    return SizedBox(
      width: wheelWidth,
      child: ListWheelScrollView.useDelegate(
        key: Key('decoder-wheel-$wheel'),
        controller: _controllers[wheel],
        itemExtent: itemExtent,
        perspective: 0.001,
        diameterRatio: 8,
        magnification: 1.08,
        useMagnifier: true,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: (int index) => _onWheelChanged(wheel, index),
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: items.length,
          builder: (BuildContext context, int index) {
            final WheelItem item = items[index];
            final bool centered = index == lock.indexOf(wheel);
            return GestureDetector(
              key: Key('decoder-item-$wheel-${item.id == ' ' ? 'leader' : item.id}'),
              onTap: () {
                _captureCenteredItems();
                if (lock.indexOf(wheel) == index && lock.canExecute) {
                  _execute();
                } else {
                  slideWheel(wheel, index);
                  if (_controllers[wheel].hasClients) {
                    _controllers[wheel].animateToItem(
                      index,
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                    );
                  }
                }
              },
              child: Center(
                child: Text(
                  item.label,
                  style: TextStyle(
                    color: _glyphColor(item, centered),
                    fontFamily: TokyoNight.fontFamily,
                    fontSize: centered ? 28 : 22,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _executeButton() {
    return SizedBox(
      height: 34,
      child: TextButton(
        key: const Key('decoder-execute'),
        onPressed: _execute,
        child: Text(
          lock.canExecute ? 'Execute' : 'Slide to a command',
          style: TextStyle(
            color: lock.canExecute ? TokyoNight.green : TokyoNight.comment,
            fontFamily: TokyoNight.fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
