/// Progressive decoder-ring trie for Vim command combinations.
class DecoderNode {
  DecoderNode({
    required this.id,
    required this.label,
    this.hint = '',
    this.executable = false,
    this.entersInsert = false,
    this.emit,
    Map<String, DecoderNode>? children,
  }) : children = children ?? <String, DecoderNode>{};

  final String id;
  final String label;
  final String hint;
  final bool executable;
  final bool entersInsert;

  /// Keys emitted when this node is chosen. Defaults to [id].
  final String? emit;
  final Map<String, DecoderNode> children;

  String get keys => emit ?? id;

  DecoderNode? child(String key) => children[key];

  List<DecoderNode> get choices => children.values.toList(growable: false);
}

class DecoderSession {
  DecoderSession(this.trie) : current = trie.root;

  final DecoderTrie trie;
  DecoderNode current;
  final List<DecoderNode> parents = <DecoderNode>[];
  final List<DecoderNode> chosen = <DecoderNode>[];

  String get sequence =>
      chosen.map((DecoderNode n) => n.label == '<Space>' ? ' ' : n.label).join();
  String get emittedKeys => chosen.map((DecoderNode n) => n.keys).join();
  bool get isRoot => chosen.isEmpty;
  bool get canGoBack => chosen.isNotEmpty;
  bool get canExecute => current.executable;
  bool get entersInsert => current.entersInsert;
  List<DecoderNode> get choices => current.choices;

  void reset() {
    current = trie.root;
    parents.clear();
    chosen.clear();
  }

  bool choose(String id) {
    final DecoderNode? next = current.child(id);
    if (next == null) {
      return false;
    }
    parents.add(current);
    chosen.add(next);
    current = next;
    return true;
  }

  bool back() {
    if (parents.isEmpty) {
      return false;
    }
    current = parents.removeLast();
    chosen.removeLast();
    return true;
  }

  /// Keys to send when confirming the current sequence.
  String confirmKeys() {
    final String keys = emittedKeys;
    if (current.executable && (keys.startsWith(':') || keys.startsWith('/'))) {
      return '$keys\r';
    }
    return keys;
  }
}

class DecoderTrie {
  DecoderTrie(this.root);

  final DecoderNode root;

  factory DecoderTrie.standard() {
    final DecoderNode root = DecoderNode(id: '', label: '', hint: 'Vim');

    DecoderNode leaf(
      String id,
      String label, {
      String hint = '',
      bool executable = true,
      bool entersInsert = false,
      String? emit,
    }) {
      return DecoderNode(
        id: id,
        label: label,
        hint: hint,
        executable: executable,
        entersInsert: entersInsert,
        emit: emit,
      );
    }

    DecoderNode branch(
      String id,
      String label, {
      String hint = '',
      bool executable = false,
      bool entersInsert = false,
      String? emit,
      required List<DecoderNode> children,
    }) {
      final DecoderNode node = DecoderNode(
        id: id,
        label: label,
        hint: hint,
        executable: executable,
        entersInsert: entersInsert,
        emit: emit,
      );
      for (final DecoderNode child in children) {
        node.children[child.id] = child;
      }
      return node;
    }

    List<DecoderNode> motions({bool executable = true}) {
      return <DecoderNode>[
        leaf('w', 'w', hint: 'word', executable: executable),
        leaf('b', 'b', hint: 'back', executable: executable),
        leaf('e', 'e', hint: 'end', executable: executable),
        leaf('\$', '\$', hint: 'eol', executable: executable),
        leaf('0', '0', hint: 'bol', executable: executable),
        leaf('G', 'G', hint: 'eof', executable: executable),
        leaf('h', 'h', hint: 'left', executable: executable),
        leaf('j', 'j', hint: 'down', executable: executable),
        leaf('k', 'k', hint: 'up', executable: executable),
        leaf('l', 'l', hint: 'right', executable: executable),
      ];
    }

    List<DecoderNode> textObjects() {
      const List<String> objects = <String>[
        'w',
        '"',
        "'",
        '(',
        ')',
        '{',
        '}',
        '[',
        ']',
        'p',
      ];
      return objects
          .map((String o) => leaf(o, o, hint: 'object', executable: true))
          .toList();
    }

    DecoderNode operatorNode(String op, String hint) {
      return branch(
        op,
        op,
        hint: hint,
        children: <DecoderNode>[
          leaf(op, op, hint: 'line', executable: true),
          ...motions(),
          branch('i', 'i', hint: 'inner', children: textObjects()),
          branch('a', 'a', hint: 'around', children: textObjects()),
        ],
      );
    }

    // Command-line tree.
    final DecoderNode bang = leaf('!', '!', hint: 'force');
    final DecoderNode all = leaf('a', 'a', hint: 'all');
    final DecoderNode wqBang = leaf('!', '!', hint: 'force');
    final DecoderNode wq = branch(
      'q',
      'q',
      hint: 'write+quit',
      executable: true,
      children: <DecoderNode>[wqBang],
    );
    final DecoderNode write = branch(
      'w',
      'w',
      hint: 'write',
      executable: true,
      children: <DecoderNode>[
        wq,
        leaf('!', '!', hint: 'force'),
        leaf('a', 'a', hint: 'all'),
      ],
    );
    final DecoderNode quit = branch(
      'q',
      'q',
      hint: 'quit',
      executable: true,
      children: <DecoderNode>[bang, all, leaf('a!', 'a!', hint: 'qa!', emit: 'a!')],
    );
    // After :q, `a` should lead to `!` for :qa!
    quit.children['a'] = branch(
      'a',
      'a',
      hint: 'all',
      executable: true,
      children: <DecoderNode>[leaf('!', '!', hint: 'force')],
    );

    root.children[':'] = branch(
      ':',
      ':',
      hint: 'command',
      children: <DecoderNode>[
        write,
        quit,
        branch(
          'x',
          'x',
          hint: 'save+quit',
          executable: true,
          children: <DecoderNode>[leaf('!', '!', hint: 'force')],
        ),
        leaf('e', 'e', hint: 'edit'),
        leaf('b', 'b', hint: 'buffer'),
        leaf('s', 's', hint: 'substitute'),
        leaf('%', '%', hint: 'file'),
        leaf('wqa', 'wqa', hint: 'write quit all', emit: 'wqa'),
      ],
    );

    root.children['d'] = operatorNode('d', 'delete');
    root.children['y'] = operatorNode('y', 'yank');
    root.children['c'] = operatorNode('c', 'change');
    // Change operator completions enter insert.
    void markInsert(DecoderNode node) {
      for (final DecoderNode child in node.children.values) {
        if (child.executable && child.children.isEmpty) {
          node.children[child.id] = DecoderNode(
            id: child.id,
            label: child.label,
            hint: child.hint,
            executable: true,
            entersInsert: true,
            emit: child.emit,
          );
        } else {
          markInsert(child);
        }
      }
    }

    markInsert(root.children['c']!);

    root.children['g'] = branch(
      'g',
      'g',
      hint: 'prefix',
      children: <DecoderNode>[
        leaf('g', 'g', hint: 'top'),
        leaf('t', 't', hint: 'next tab'),
        leaf('T', 'T', hint: 'prev tab'),
        leaf('d', 'd', hint: 'definition'),
        leaf('e', 'e', hint: 'end prev'),
        branch(
          'c',
          'c',
          hint: 'comment',
          children: <DecoderNode>[
            leaf('c', 'c', hint: 'toggle line'),
            ...motions(),
          ],
        ),
      ],
    );

    root.children['z'] = branch(
      'z',
      'z',
      hint: 'scroll',
      children: <DecoderNode>[
        leaf('z', 'z', hint: 'center'),
        leaf('t', 't', hint: 'top'),
        leaf('b', 'b', hint: 'bottom'),
        leaf('a', 'a', hint: 'toggle fold'),
        leaf('c', 'c', hint: 'close fold'),
        leaf('o', 'o', hint: 'open fold'),
      ],
    );

    root.children['v'] = leaf('v', 'v', hint: 'visual');
    root.children['V'] = leaf('V', 'V', hint: 'visual line');
    root.children['/'] = leaf('/', '/', hint: 'search', executable: false);
    root.children['u'] = leaf('u', 'u', hint: 'undo');
    root.children['p'] = leaf('p', 'p', hint: 'paste');
    root.children['P'] = leaf('P', 'P', hint: 'paste before');
    root.children['x'] = leaf('x', 'x', hint: 'delete char');
    root.children['r'] = branch(
      'r',
      'r',
      hint: 'replace',
      children: 'abcdefghijklmnopqrstuvwxyz'
          .split('')
          .map((String c) => leaf(c, c, hint: 'char'))
          .toList(),
    );

    for (final String insert in <String>[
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
    ]) {
      root.children[insert] = leaf(
        insert,
        insert,
        hint: insert == 'R' ? 'replace mode' : 'insert',
        entersInsert: true,
      );
    }

    root.children['ZZ'] = leaf('ZZ', 'ZZ', hint: 'write+quit');
    root.children['ZQ'] = leaf('ZQ', 'ZQ', hint: 'force quit');

    root.children['n'] = leaf('n', 'n', hint: 'next match');
    root.children['N'] = leaf('N', 'N', hint: 'prev match');
    root.children['J'] = leaf('J', 'J', hint: 'join');
    root.children['K'] = leaf('K', 'K', hint: 'hover');
    root.children['['] = branch(
      '[',
      '[',
      hint: 'prev',
      children: <DecoderNode>[leaf('d', 'd', hint: 'diagnostic')],
    );
    root.children[']'] = branch(
      ']',
      ']',
      hint: 'next',
      children: <DecoderNode>[leaf('d', 'd', hint: 'diagnostic')],
    );

    // Leader (<Space>) branches from the user's init.lua.
    root.children[' '] = branch(
      ' ',
      '<Space>',
      hint: 'leader',
      emit: ' ',
      children: <DecoderNode>[
        branch(
          'f',
          'f',
          hint: 'format / find',
          executable: true,
          children: <DecoderNode>[
            leaf('f', 'f', hint: 'find files'),
            leaf('g', 'g', hint: 'live grep'),
            leaf('b', 'b', hint: 'buffers'),
            leaf('h', 'h', hint: 'help'),
          ],
        ),
        leaf('y', 'y', hint: 'yank clipboard'),
        leaf('Y', 'Y', hint: 'yank line'),
        leaf('p', 'p', hint: 'paste keep reg'),
        leaf('q', 'q', hint: 'diagnostic list'),
        leaf('d', 'd', hint: 'diagnostic float'),
        branch(
          'r',
          'r',
          hint: 'rename',
          children: <DecoderNode>[leaf('n', 'n', hint: 'rename')],
        ),
        branch(
          'c',
          'c',
          hint: 'code action',
          children: <DecoderNode>[leaf('a', 'a', hint: 'code action')],
        ),
        branch(
          'l',
          'l',
          hint: 'VimTeX',
          children: <DecoderNode>[
            leaf('l', 'l', hint: 'compile'),
            leaf('v', 'v', hint: 'view'),
            leaf('c', 'c', hint: 'clean'),
            leaf('e', 'e', hint: 'errors'),
            leaf('t', 't', hint: 'toc'),
          ],
        ),
      ],
    );

    final DecoderTrie trie = DecoderTrie(root);
    _reorderRoot(trie);
    return trie;
  }
}

/// Preferred root-drum order for the scroll-wheel decoder.
const List<String> kRootWheelOrder = <String>[
  ':',
  'ZZ',
  'ZQ',
  'i',
  'a',
  'I',
  'A',
  'o',
  'O',
  'd',
  'y',
  'c',
  'g',
  'z',
  ' ',
  'v',
  'V',
  '/',
  'u',
  'p',
  'P',
  'x',
  'r',
  's',
  'S',
  'C',
  'R',
  'n',
  'N',
  'J',
  'K',
  '[',
  ']',
];

void _reorderRoot(DecoderTrie trie) {
  final Map<String, DecoderNode> original = Map<String, DecoderNode>.from(
    trie.root.children,
  );
  trie.root.children.clear();
  for (final String id in kRootWheelOrder) {
    final DecoderNode? node = original.remove(id);
    if (node != null) {
      trie.root.children[id] = node;
    }
  }
  trie.root.children.addAll(original);
}

/// Places a decoder ring so it stays fully inside [viewport].
OffsetClamp clampRingCenter({
  required double focalX,
  required double focalY,
  required double viewportWidth,
  required double viewportHeight,
  required double radius,
}) {
  double clampAxis(double value, double extent) {
    if (extent <= radius * 2) {
      return extent / 2;
    }
    if (value < radius) {
      return radius;
    }
    if (value > extent - radius) {
      return extent - radius;
    }
    return value;
  }

  return OffsetClamp(
    clampAxis(focalX, viewportWidth),
    clampAxis(focalY, viewportHeight),
  );
}

class OffsetClamp {
  const OffsetClamp(this.dx, this.dy);
  final double dx;
  final double dy;
}
