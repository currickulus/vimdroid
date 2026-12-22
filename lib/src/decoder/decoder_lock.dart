import 'decoder_trie.dart';

/// Sentinel id for the "execute now" drum position.
const String kExecuteWheelId = '⏎';

/// One face on a decoder drum.
class WheelItem {
  const WheelItem({
    required this.id,
    required this.label,
    required this.hint,
    this.node,
    this.isExecute = false,
  });

  final String id;
  final String label;
  final String hint;
  final DecoderNode? node;
  final bool isExecute;

  factory WheelItem.fromNode(DecoderNode node) {
    return WheelItem(
      id: node.id,
      label: node.id == ' ' ? 'SPC' : node.label,
      hint: node.hint,
      node: node,
    );
  }

  static const WheelItem execute = WheelItem(
    id: kExecuteWheelId,
    label: '⏎',
    hint: 'execute',
    isExecute: true,
  );
}

/// Combination-lock state: each drum selects one item, and later drums
/// cascade from the centered choice on the drum to their left.
class DecoderLock {
  DecoderLock(this.trie) {
    _indices.add(0);
    _sync();
  }

  final DecoderTrie trie;
  final List<int> _indices = <int>[];
  List<List<WheelItem>> _wheels = <List<WheelItem>>[];

  List<List<WheelItem>> get wheels => _wheels;

  int indexOf(int wheel) => _indices[wheel];

  WheelItem itemAt(int wheel) => _wheels[wheel][_indices[wheel]];

  /// Nodes chosen on each drum, stopping at an execute sentinel.
  List<DecoderNode> get chosen {
    final List<DecoderNode> nodes = <DecoderNode>[];
    for (int w = 0; w < _wheels.length; w++) {
      final WheelItem item = itemAt(w);
      if (item.isExecute || item.node == null) {
        break;
      }
      nodes.add(item.node!);
    }
    return nodes;
  }

  String get sequence => chosen
      .map((DecoderNode n) => n.label == '<Space>' ? ' ' : n.label)
      .join();

  String get emittedKeys => chosen.map((DecoderNode n) => n.keys).join();

  DecoderNode? get current => chosen.isEmpty ? null : chosen.last;

  bool get canExecute {
    if (_wheels.isEmpty) {
      return false;
    }
    final WheelItem last = itemAt(_wheels.length - 1);
    if (last.isExecute) {
      return current?.executable ?? false;
    }
    return last.node?.executable ?? false;
  }

  bool get entersInsert {
    if (!canExecute) {
      return false;
    }
    return current?.entersInsert ?? false;
  }

  String get displaySequence {
    if (chosen.isEmpty) {
      return '';
    }
    return chosen
        .map((DecoderNode n) => n.id == ' ' ? '<Space>' : n.label)
        .join();
  }

  String get description => describeCommand(displaySequence, current);

  String get preview {
    if (chosen.isEmpty) {
      return '';
    }
    final String keys = displaySequence;
    final String detail = description;
    if (detail.isEmpty) {
      return keys;
    }
    return '$keys  —  $detail';
  }

  void reset() {
    _indices
      ..clear()
      ..add(0);
    _sync();
  }

  /// Move [wheel] to [index] and rebuild every drum to its right.
  void select(int wheel, int index) {
    if (wheel < 0 || wheel >= _wheels.length) {
      return;
    }
    final int clamped = index.clamp(0, _wheels[wheel].length - 1);
    if (_indices[wheel] == clamped && wheel == _indices.length - 1) {
      return;
    }
    _indices[wheel] = clamped;
    if (_indices.length > wheel + 1) {
      _indices.removeRange(wheel + 1, _indices.length);
    }
    _sync();
  }

  int indexOfId(int wheel, String id) {
    if (wheel < 0 || wheel >= _wheels.length) {
      return -1;
    }
    return _wheels[wheel].indexWhere((WheelItem item) => item.id == id);
  }

  /// Slide [wheel] until [id] is centered. Returns false if that face is absent.
  bool slideTo(int wheel, String id) {
    final int index = indexOfId(wheel, id);
    if (index < 0) {
      return false;
    }
    select(wheel, index);
    return true;
  }

  /// Replace every drum index from the live scroll controllers, left to right,
  /// so execution uses the glyphs that are actually centered.
  void applyIndices(List<int> indices) {
    if (indices.isEmpty) {
      reset();
      return;
    }
    _indices
      ..clear()
      ..add(indices.first);
    _sync();
    for (int wheel = 1; wheel < indices.length && wheel < _wheels.length; wheel++) {
      _indices[wheel] = indices[wheel].clamp(0, _wheels[wheel].length - 1);
      _sync();
    }
  }

  String confirmKeys() {
    if (!canExecute) {
      return emittedKeys;
    }
    final String keys = emittedKeys;
    if (keys.startsWith(':') || keys.startsWith('/')) {
      return '$keys\r';
    }
    return keys;
  }

  void _sync() {
    final List<List<WheelItem>> next = <List<WheelItem>>[];
    List<WheelItem> currentWheel = trie.root.choices.map(WheelItem.fromNode).toList();
    int depth = 0;
    while (currentWheel.isNotEmpty) {
      next.add(currentWheel);
      if (depth >= _indices.length) {
        _indices.add(0);
      }
      final int selected = _indices[depth].clamp(0, currentWheel.length - 1);
      _indices[depth] = selected;
      final WheelItem item = currentWheel[selected];
      if (item.isExecute || item.node == null) {
        break;
      }
      final DecoderNode node = item.node!;
      if (node.children.isEmpty) {
        break;
      }
      final List<WheelItem> following = <WheelItem>[
        if (node.executable) WheelItem.execute,
        ...node.children.values.map(WheelItem.fromNode),
      ];
      currentWheel = following;
      depth++;
    }
    if (_indices.length > next.length) {
      _indices.removeRange(next.length, _indices.length);
    }
    _wheels = next;
  }
}

/// Plain-English description shown in the decoder preview bar.
String describeCommand(String sequence, DecoderNode? node) {
  const Map<String, String> known = <String, String>{
    ':w': 'Write file',
    ':wq': 'Write and quit',
    ':wq!': 'Write & force quit',
    ':q': 'Quit',
    ':q!': 'Force quit',
    ':x': 'Save and quit',
    ':x!': 'Save & force quit',
    ':qa': 'Quit all',
    ':qa!': 'Force quit all',
    'ZZ': 'Write and quit',
    'ZQ': 'Force quit',
    'i': 'Insert before cursor',
    'a': 'Append after cursor',
    'I': 'Insert at line start',
    'A': 'Append at line end',
    'o': 'Open line below',
    'O': 'Open line above',
    'cw': 'Change word',
    'ciw': 'Change inner word',
    'cc': 'Change line',
    'dd': 'Delete line',
    'dw': 'Delete word',
    'diw': 'Delete inner word',
    'yy': 'Yank line',
    '<Space>ff': 'Find files',
    '<Space>fg': 'Live grep',
    '<Space>fb': 'Buffers',
    '<Space>fh': 'Help',
    '<Space>f': 'Format buffer',
  };
  if (known.containsKey(sequence)) {
    return known[sequence]!;
  }
  if (node == null || node.hint.isEmpty) {
    return '';
  }
  return node.hint;
}

/// True only for commands that should open the Android soft keyboard.
bool isInsertEntryCommand(String keys) {
  final String bare = keys.endsWith('\r') ? keys.substring(0, keys.length - 1) : keys;
  const Set<String> entries = <String>{
    'i',
    'a',
    'I',
    'A',
    'o',
    'O',
    's',
    'S',
    'C',
    'R',
  };
  if (entries.contains(bare)) {
    return true;
  }
  return bare.startsWith('c') && bare.length > 1;
}

/// Keep a decoder box fully inside [viewport].
OffsetClamp clampBoxCenter({
  required double focalX,
  required double focalY,
  required double viewportWidth,
  required double viewportHeight,
  required double boxWidth,
  required double boxHeight,
}) {
  double clampAxis(double value, double extent, double half) {
    if (extent <= half * 2) {
      return extent / 2;
    }
    if (value < half) {
      return half;
    }
    if (value > extent - half) {
      return extent - half;
    }
    return value;
  }

  return OffsetClamp(
    clampAxis(focalX, viewportWidth, boxWidth / 2),
    clampAxis(focalY, viewportHeight, boxHeight / 2),
  );
}
