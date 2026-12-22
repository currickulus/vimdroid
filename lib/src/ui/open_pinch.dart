import 'package:material_ui/material_ui.dart';

import '../decoder/decoder_trie.dart';

/// Detects an open-pinch (two-finger spread) and a closing pinch.
class OpenPinchDetector extends StatefulWidget {
  const OpenPinchDetector({
    super.key,
    required this.child,
    required this.onOpenPinch,
    this.onClosePinch,
    this.ringOpen = false,
    this.openScale = 1.18,
    this.closeScale = 0.86,
  });

  final Widget child;
  final void Function(Offset focalPoint) onOpenPinch;
  final VoidCallback? onClosePinch;
  final bool ringOpen;
  final double openScale;
  final double closeScale;

  @override
  State<OpenPinchDetector> createState() => OpenPinchDetectorState();
}

class OpenPinchDetectorState extends State<OpenPinchDetector> {
  final Map<int, Offset> _pointers = <int, Offset>{};
  double? _startDistance;
  bool _openedThisGesture = false;
  bool _closedThisGesture = false;

  @visibleForTesting
  double? get startDistance => _startDistance;

  void _updatePointers() {
    if (_pointers.length < 2) {
      _startDistance = null;
      _openedThisGesture = false;
      _closedThisGesture = false;
      return;
    }
    final List<Offset> points = _pointers.values.take(2).toList();
    final double distance = (points[0] - points[1]).distance;
    final Offset focal = Offset(
      (points[0].dx + points[1].dx) / 2,
      (points[0].dy + points[1].dy) / 2,
    );
    _startDistance ??= distance;
    if (_startDistance == null || _startDistance == 0) {
      return;
    }
    final double scale = distance / _startDistance!;
    if (!widget.ringOpen && !_openedThisGesture && scale >= widget.openScale) {
      _openedThisGesture = true;
      widget.onOpenPinch(focal);
    } else if (widget.ringOpen &&
        !_closedThisGesture &&
        scale <= widget.closeScale) {
      _closedThisGesture = true;
      widget.onClosePinch?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent event) {
        _pointers[event.pointer] = event.localPosition;
        _updatePointers();
      },
      onPointerMove: (PointerMoveEvent event) {
        if (_pointers.containsKey(event.pointer)) {
          _pointers[event.pointer] = event.localPosition;
          _updatePointers();
        }
      },
      onPointerUp: (PointerUpEvent event) {
        _pointers.remove(event.pointer);
        _updatePointers();
      },
      onPointerCancel: (PointerCancelEvent event) {
        _pointers.remove(event.pointer);
        _updatePointers();
      },
      child: widget.child,
    );
  }
}

Offset clampFocalToViewport(Offset focal, Size viewport, double radius) {
  final OffsetClamp clamped = clampRingCenter(
    focalX: focal.dx,
    focalY: focal.dy,
    viewportWidth: viewport.width,
    viewportHeight: viewport.height,
    radius: radius,
  );
  return Offset(clamped.dx, clamped.dy);
}
