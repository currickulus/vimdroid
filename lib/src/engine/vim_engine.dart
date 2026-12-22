import '../config/editor_options.dart';
import '../languages/filetype.dart';
import '../models/vim_mode.dart';

class Pos {
  const Pos(this.line, this.col);
  final int line;
  final int col;

  Pos copy({int? line, int? col}) => Pos(line ?? this.line, col ?? this.col);

  @override
  bool operator ==(Object other) =>
      other is Pos && other.line == line && other.col == col;

  @override
  int get hashCode => Object.hash(line, col);
}

class TextRange {
  const TextRange(this.start, this.end, {this.linewise = false});
  final Pos start;
  final Pos end;
  final bool linewise;
}

class Register {
  Register({this.text = '', this.linewise = false});
  String text;
  bool linewise;
}

class UndoFrame {
  UndoFrame({
    required this.lines,
    required this.cursor,
    required this.modified,
  });
  final List<String> lines;
  final Pos cursor;
  final bool modified;
}

class Diagnostic {
  const Diagnostic(this.line, this.message, {this.severity = 'error'});
  final int line;
  final String message;
  final String severity;
}

enum UiRequest {
  none,
  findFiles,
  liveGrep,
  buffers,
  help,
  diagnostics,
  hover,
  rename,
  codeAction,
  format,
  vimtexCompile,
  vimtexView,
  vimtexClean,
  vimtexErrors,
  vimtexToc,
}

class BufferState {
  BufferState({
    required this.lines,
    this.path,
    this.modified = false,
  }) : filetype = detectFiletype(path);

  List<String> lines;
  String? path;
  bool modified;
  String filetype;
  Pos cursor = const Pos(0, 0);
  int topLine = 0;
}

/// Built-in Vim engine used when no remote/embedded Neovim is connected.
class VimEngine {
  VimEngine({
    EditorOptions? options,
    String text = '',
    String? path,
  }) : options = options ?? EditorOptions.defaults {
    loadText(text, path: path);
  }

  final EditorOptions options;
  final List<BufferState> buffers = <BufferState>[];
  int bufferIndex = 0;
  VimMode mode = VimMode.normal;
  Pos visualAnchor = const Pos(0, 0);
  String pending = '';
  String commandLine = '';
  String message = '';
  String lastSearch = '';
  bool searchForward = true;
  bool keyboardRequested = false;
  bool saveRequested = false;
  bool quitRequested = false;
  bool forceQuit = false;

  /// Vim's standard warning when `:q` / `:qa` is refused on a dirty buffer.
  static const String e37 = 'E37: No write since last change (add ! to override)';
  UiRequest uiRequest = UiRequest.none;
  String hoverText = '';
  final Register unnamed = Register();
  final Register clipboard = Register();
  final List<UndoFrame> _undo = <UndoFrame>[];
  final List<UndoFrame> _redo = <UndoFrame>[];
  final List<Diagnostic> diagnostics = <Diagnostic>[];
  List<String> completions = <String>[];
  int completionIndex = 0;

  int? _count;
  String? _operator;
  String? _prefix;
  String? _textObject;
  String? _leader;
  String? _awaitChar; // fFtTr
  String _findChar = '';
  String _findKind = '';
  bool _insertUndoOpen = false;
  String? _pendingG;
  int windowCount = 1;
  int activeWindow = 0;

  BufferState get buffer => buffers[bufferIndex];
  List<String> get lines => buffer.lines;
  Pos get cursor => buffer.cursor;
  set cursor(Pos value) => buffer.cursor = value;
  String? get path => buffer.path;
  String get filetype => buffer.filetype;
  bool get modified => buffer.modified;
  int get topLine => buffer.topLine;
  set topLine(int value) => buffer.topLine = value;

  String get text => lines.join('\n');

  void loadText(String text, {String? path}) {
    final List<String> split = text.isEmpty ? <String>[''] : text.split('\n');
    if (buffers.isEmpty) {
      buffers.add(BufferState(lines: split, path: path));
    } else {
      buffers[bufferIndex] = BufferState(lines: split, path: path);
    }
    mode = VimMode.normal;
    keyboardRequested = false;
    _resetPending();
    _refreshDiagnostics();
  }

  void addBuffer(String text, {String? path}) {
    final List<String> split = text.isEmpty ? <String>[''] : text.split('\n');
    buffers.add(BufferState(lines: split, path: path));
    bufferIndex = buffers.length - 1;
    mode = VimMode.normal;
    _refreshDiagnostics();
  }

  void switchBuffer(int index) {
    if (index < 0 || index >= buffers.length) {
      return;
    }
    bufferIndex = index;
    _clampCursor();
    _refreshDiagnostics();
  }

  void feed(String keys) {
    for (final String key in tokenize(keys)) {
      feedKey(key);
    }
  }

  static List<String> tokenize(String keys) {
    final List<String> out = <String>[];
    int i = 0;
    while (i < keys.length) {
      if (keys[i] == '<') {
        final int end = keys.indexOf('>', i + 1);
        if (end > i) {
          out.add(keys.substring(i, end + 1));
          i = end + 1;
          continue;
        }
      }
      if (keys[i] == '\r' || keys[i] == '\n') {
        out.add('<CR>');
        i++;
        continue;
      }
      if (keys[i] == '\u001b') {
        out.add('<Esc>');
        i++;
        continue;
      }
      out.add(keys[i]);
      i++;
    }
    return out;
  }

  void feedKey(String key) {
    if (key == '<Esc>' || key == '<C-[>') {
      _escape();
      return;
    }
    switch (mode) {
      case VimMode.insert:
      case VimMode.replace:
        _insertKey(key);
        break;
      case VimMode.command:
        _commandKey(key);
        break;
      case VimMode.search:
        _searchKey(key);
        break;
      case VimMode.normal:
      case VimMode.visual:
      case VimMode.visualLine:
        _normalKey(key);
        break;
    }
    _clampCursor();
    _applyScrollOff(24);
  }

  void escape() => feedKey('<Esc>');

  /// Move the cursor to [line], [col] without changing mode.
  void placeCursor(int line, int col) {
    if (lines.isEmpty) {
      lines.add('');
    }
    final int clampedLine = line.clamp(0, lines.length - 1);
    final int len = lines[clampedLine].length;
    final int maxCol = mode.isInsertLike ? len : (len == 0 ? 0 : len - 1);
    cursor = Pos(clampedLine, col.clamp(0, maxCol < 0 ? 0 : maxCol));
    _applyScrollOff(24);
  }

  void insertText(String text) {
    if (!mode.isInsertLike) {
      return;
    }
    for (int i = 0; i < text.length; i++) {
      final String ch = text[i];
      if (ch == '\n') {
        feedKey('<CR>');
      } else if (ch == '\b') {
        feedKey('<BS>');
      } else {
        feedKey(ch);
      }
    }
  }

  void _escape() {
    if (mode.isInsertLike) {
      if (cursor.col > 0) {
        cursor = cursor.copy(col: cursor.col - 1);
      }
      _commitInsertUndo();
    }
    mode = VimMode.normal;
    keyboardRequested = false;
    commandLine = '';
    completions = <String>[];
    _resetPending();
    _clampCursor();
  }

  void _resetPending() {
    pending = '';
    _count = null;
    _operator = null;
    _prefix = null;
    _textObject = null;
    _leader = null;
    _awaitChar = null;
    _pendingG = null;
  }

  void _normalKey(String key) {
    if (_awaitChar != null) {
      _finishAwaitChar(key);
      return;
    }
    if (_leader != null) {
      _leaderKey(key);
      return;
    }
    if (_prefix != null) {
      _prefixKey(key);
      return;
    }
    if (_textObject != null) {
      _applyTextObject(key);
      return;
    }

    if (key.length == 1 && _isDigit(key) && (key != '0' || _count != null)) {
      _count = (_count ?? 0) * 10 + int.parse(key);
      pending = '${_count ?? ''}';
      return;
    }

    if (key == options.mapleader || key == '<Space>') {
      _leader = '';
      pending = '<leader>';
      return;
    }

    if (key == '<C-h>' || key == '<C-j>' || key == '<C-k>' || key == '<C-l>') {
      _windowNav(key);
      return;
    }
    if (key == '<C-r>') {
      _redoOnce();
      return;
    }

    if (mode.isVisual) {
      if (key == 'J' || key == 'K') {
        _moveVisualLines(key == 'J' ? 1 : -1);
        return;
      }
      if (key == 'd' || key == 'y' || key == 'c') {
        final TextRange range = _visualRange();
        _applyRange(key, range);
        if (key != 'c') {
          mode = VimMode.normal;
        }
        _count = null;
        pending = '';
        return;
      }
    }

    if (_operator != null) {
      _operatorKey(key);
      return;
    }

    switch (key) {
      case 'h':
      case '<Left>':
      case '<BS>':
        _moveBy(_repeat, (Pos p) => p.copy(col: p.col - 1));
        break;
      case 'l':
      case '<Right>':
      case ' ':
        _moveBy(_repeat, (Pos p) => p.copy(col: p.col + 1));
        break;
      case 'j':
      case '<Down>':
        _moveBy(_repeat, (Pos p) => p.copy(line: p.line + 1));
        break;
      case 'k':
      case '<Up>':
        _moveBy(_repeat, (Pos p) => p.copy(line: p.line - 1));
        break;
      case 'w':
        _repeatMotion(_motionWordForward);
        break;
      case 'b':
        _repeatMotion(_motionWordBack);
        break;
      case 'e':
        _repeatMotion(_motionWordEnd);
        break;
      case '0':
        cursor = cursor.copy(col: 0);
        break;
      case '^':
        cursor = cursor.copy(col: _firstNonBlank(cursor.line));
        break;
      case '\$':
        cursor = cursor.copy(col: _lineEndCol(cursor.line, insert: false));
        break;
      case 'G':
        cursor = Pos(_count == null ? lines.length - 1 : (_count! - 1).clamp(0, lines.length - 1), 0);
        break;
      case 'g':
        _prefix = 'g';
        pending = 'g';
        return;
      case 'z':
        _prefix = 'z';
        pending = 'z';
        return;
      case 'Z':
        _prefix = 'Z';
        pending = 'Z';
        return;
      case 'd':
      case 'y':
      case 'c':
        _operator = key;
        pending = key;
        return;
      case 'f':
      case 'F':
      case 't':
      case 'T':
        _awaitChar = key;
        pending = key;
        return;
      case ';':
        _repeatFind(false);
        break;
      case ',':
        _repeatFind(true);
        break;
      case 'i':
        _enterInsert(cursor);
        break;
      case 'a':
        _enterInsert(cursor.copy(col: cursor.col + (lines[cursor.line].isEmpty ? 0 : 1)));
        break;
      case 'I':
        _enterInsert(Pos(cursor.line, _firstNonBlank(cursor.line)));
        break;
      case 'A':
        _enterInsert(Pos(cursor.line, lines[cursor.line].length));
        break;
      case 'o':
        _openLine(below: true);
        break;
      case 'O':
        _openLine(below: false);
        break;
      case 's':
        _pushUndo();
        _deleteChars(1);
        _enterInsert(cursor, recordUndo: false);
        break;
      case 'S':
        _pushUndo();
        lines[cursor.line] = '';
        cursor = cursor.copy(col: 0);
        _enterInsert(cursor, recordUndo: false);
        break;
      case 'C':
        _pushUndo();
        _deleteToEnd();
        _enterInsert(cursor, recordUndo: false);
        break;
      case 'R':
        _enterInsert(cursor, replace: true);
        break;
      case 'x':
        _pushUndo();
        _deleteChars(_repeat);
        break;
      case 'r':
        _awaitChar = 'r';
        pending = 'r';
        return;
      case 'p':
        _paste(after: true);
        break;
      case 'P':
        _paste(after: false);
        break;
      case 'u':
        _undoOnce();
        break;
      case 'v':
        mode = VimMode.visual;
        visualAnchor = cursor;
        break;
      case 'V':
        mode = VimMode.visualLine;
        visualAnchor = cursor;
        break;
      case ':':
        mode = VimMode.command;
        commandLine = '';
        break;
      case '/':
        mode = VimMode.search;
        commandLine = '';
        searchForward = true;
        break;
      case '?':
        mode = VimMode.search;
        commandLine = '';
        searchForward = false;
        break;
      case 'n':
        _searchNext(forward: searchForward);
        _centerCursor();
        break;
      case 'N':
        _searchNext(forward: !searchForward);
        _centerCursor();
        break;
      case 'J':
        _joinLines();
        break;
      case 'K':
        _hover();
        break;
      case '[':
        _prefix = '[';
        pending = '[';
        return;
      case ']':
        _prefix = ']';
        pending = ']';
        return;
      case 'D':
        _operator = 'd';
        _applyMotionTo(Pos(cursor.line, lines[cursor.line].length), linewise: false, inclusive: true);
        break;
      case 'Y':
        _yankRange(TextRange(Pos(cursor.line, 0), Pos(cursor.line, lines[cursor.line].length), linewise: true));
        break;
      default:
        message = '';
        break;
    }
    _count = null;
    pending = '';
  }

  int get _repeat => _count ?? 1;

  void _operatorKey(String key) {
    final String op = _operator!;
    if (key == op) {
      final int count = _repeat;
      final int last = (cursor.line + count - 1).clamp(0, lines.length - 1);
      _applyRange(
        op,
        TextRange(Pos(cursor.line, 0), Pos(last, lines[last].length), linewise: true),
      );
      _operator = null;
      _count = null;
      pending = '';
      return;
    }
    if (key == 'i' || key == 'a') {
      _textObject = key;
      pending = '$op$key';
      return;
    }
    if (key == 'g') {
      _pendingG = op;
      pending = '${op}g';
      return;
    }
    final Pos? dest = _motionFromKey(key);
    if (dest == null) {
      if (key == 'f' || key == 'F' || key == 't' || key == 'T') {
        _awaitChar = key;
        pending = '$op$key';
        return;
      }
      _operator = null;
      pending = '';
      return;
    }
    final bool linewise = key == 'j' || key == 'k' || key == 'G';
    final bool inclusive = key == 'e' || key == '\$' || key == 'f' || key == 't';
    _applyMotionTo(dest, linewise: linewise, inclusive: inclusive);
  }

  Pos? _motionFromKey(String key) {
    switch (key) {
      case 'h':
        return cursor.copy(col: cursor.col - _repeat);
      case 'l':
        return cursor.copy(col: cursor.col + _repeat);
      case 'j':
        return cursor.copy(line: cursor.line + _repeat);
      case 'k':
        return cursor.copy(line: cursor.line - _repeat);
      case 'w':
        Pos p = cursor;
        for (int i = 0; i < _repeat; i++) {
          p = _motionWordForward(p);
        }
        return p;
      case 'b':
        Pos p = cursor;
        for (int i = 0; i < _repeat; i++) {
          p = _motionWordBack(p);
        }
        return p;
      case 'e':
        Pos p = cursor;
        for (int i = 0; i < _repeat; i++) {
          p = _motionWordEnd(p);
        }
        return p;
      case '0':
        return cursor.copy(col: 0);
      case '\$':
        return cursor.copy(col: lines[cursor.line].length);
      case 'G':
        return Pos(lines.length - 1, 0);
      default:
        return null;
    }
  }

  void _applyMotionTo(Pos dest, {required bool linewise, required bool inclusive}) {
    final String op = _operator ?? 'd';
    Pos start = cursor;
    Pos end = dest;
    if (_compare(end, start) < 0) {
      final Pos tmp = start;
      start = end;
      end = tmp;
    }
    if (inclusive && !linewise) {
      end = end.copy(col: end.col + 1);
    }
    _applyRange(op, TextRange(start, end, linewise: linewise));
    _operator = null;
    _count = null;
    pending = '';
  }

  void _applyTextObject(String key) {
    final String kind = _textObject!;
    final String op = _operator ?? 'd';
    final TextRange? range = textObject(kind, key);
    _textObject = null;
    _operator = null;
    pending = '';
    if (range == null) {
      return;
    }
    _applyRange(op, range);
  }

  TextRange? textObject(String kind, String object) {
    final bool inner = kind == 'i';
    final String line = lines[cursor.line];
    if (object == 'w') {
      int start = cursor.col;
      int end = cursor.col;
      while (start > 0 && _isWord(line[start - 1])) {
        start--;
      }
      while (end < line.length && _isWord(line[end])) {
        end++;
      }
      if (!inner) {
        while (end < line.length && line[end] == ' ') {
          end++;
        }
      }
      return TextRange(Pos(cursor.line, start), Pos(cursor.line, end));
    }
    if (object == 'p') {
      int start = cursor.line;
      int end = cursor.line;
      while (start > 0 && lines[start - 1].trim().isNotEmpty) {
        start--;
      }
      while (end + 1 < lines.length && lines[end + 1].trim().isNotEmpty) {
        end++;
      }
      if (!inner) {
        while (end + 1 < lines.length && lines[end + 1].trim().isEmpty) {
          end++;
        }
      }
      return TextRange(Pos(start, 0), Pos(end, lines[end].length), linewise: true);
    }
    final Map<String, String> pairs = <String, String>{
      '"': '"',
      "'": "'",
      '(': ')',
      ')': ')',
      '{': '}',
      '}': '}',
      '[': ']',
      ']': ']',
    };
    if (!pairs.containsKey(object)) {
      return null;
    }
    final String open = object == ')' || object == '}' || object == ']'
        ? <String, String>{')': '(', '}': '{', ']': '['}[object]!
        : object;
    final String close = pairs[object]!;
    if (open == '"' || open == "'") {
      final int left = line.lastIndexOf(open, cursor.col);
      final int right = line.indexOf(close, cursor.col);
      if (left < 0 || right < 0 || right <= left) {
        return null;
      }
      if (inner) {
        return TextRange(Pos(cursor.line, left + 1), Pos(cursor.line, right));
      }
      return TextRange(Pos(cursor.line, left), Pos(cursor.line, right + 1));
    }
    final Pos? left = _findPairBack(open, close);
    final Pos? right = _findPairForward(open, close);
    if (left == null || right == null) {
      return null;
    }
    if (inner) {
      return TextRange(left.copy(col: left.col + 1), right);
    }
    return TextRange(left, right.copy(col: right.col + 1));
  }

  Pos? _findPairBack(String open, String close) {
    int depth = 0;
    for (int line = cursor.line; line >= 0; line--) {
      final String text = lines[line];
      final int start = line == cursor.line ? cursor.col : text.length - 1;
      for (int col = start; col >= 0; col--) {
        if (col >= text.length) {
          continue;
        }
        if (text[col] == close) {
          depth++;
        } else if (text[col] == open) {
          if (depth == 0) {
            return Pos(line, col);
          }
          depth--;
        }
      }
    }
    return null;
  }

  Pos? _findPairForward(String open, String close) {
    int depth = 0;
    for (int line = cursor.line; line < lines.length; line++) {
      final String text = lines[line];
      final int start = line == cursor.line ? cursor.col : 0;
      for (int col = start; col < text.length; col++) {
        if (text[col] == open && !(line == cursor.line && col == cursor.col && text[col] == open)) {
          depth++;
        } else if (text[col] == close) {
          if (depth == 0) {
            return Pos(line, col);
          }
          depth--;
        } else if (text[col] == open) {
          depth++;
        }
      }
    }
    return null;
  }

  void _applyRange(String op, TextRange range) {
    if (op == 'y') {
      _yankRange(range);
      cursor = range.start;
      return;
    }
    _pushUndo();
    final String deleted = _extract(range);
    unnamed
      ..text = deleted
      ..linewise = range.linewise;
    if (options.clipboard.contains('unnamed')) {
      clipboard
        ..text = deleted
        ..linewise = range.linewise;
    }
    _deleteRange(range);
    if (op == 'c') {
      _enterInsert(cursor, recordUndo: false);
    }
  }

  void _yankRange(TextRange range) {
    final String text = _extract(range);
    unnamed
      ..text = text
      ..linewise = range.linewise;
    if (options.clipboard.contains('unnamed')) {
      clipboard
        ..text = text
        ..linewise = range.linewise;
    }
    message = 'yanked';
  }

  String _extract(TextRange range) {
    if (range.linewise) {
      return lines.sublist(range.start.line, range.end.line + 1).join('\n');
    }
    if (range.start.line == range.end.line) {
      final String line = lines[range.start.line];
      final int a = range.start.col.clamp(0, line.length);
      final int b = range.end.col.clamp(0, line.length);
      return line.substring(a, b);
    }
    final StringBuffer buf = StringBuffer();
    buf.writeln(lines[range.start.line].substring(range.start.col.clamp(0, lines[range.start.line].length)));
    for (int i = range.start.line + 1; i < range.end.line; i++) {
      buf.writeln(lines[i]);
    }
    buf.write(lines[range.end.line].substring(0, range.end.col.clamp(0, lines[range.end.line].length)));
    return buf.toString();
  }

  void _deleteRange(TextRange range) {
    buffer.modified = true;
    if (range.linewise) {
      lines.removeRange(range.start.line, range.end.line + 1);
      if (lines.isEmpty) {
        lines.add('');
      }
      cursor = Pos(range.start.line.clamp(0, lines.length - 1), 0);
      return;
    }
    if (range.start.line == range.end.line) {
      final String line = lines[range.start.line];
      final int a = range.start.col.clamp(0, line.length);
      final int b = range.end.col.clamp(0, line.length);
      lines[range.start.line] = line.replaceRange(a, b, '');
      cursor = Pos(range.start.line, a);
      return;
    }
    final String head = lines[range.start.line].substring(0, range.start.col.clamp(0, lines[range.start.line].length));
    final String tail = lines[range.end.line].substring(range.end.col.clamp(0, lines[range.end.line].length));
    lines[range.start.line] = head + tail;
    lines.removeRange(range.start.line + 1, range.end.line + 1);
    cursor = Pos(range.start.line, head.length);
  }

  void _prefixKey(String key) {
    final String prefix = _prefix!;
    _prefix = null;
    pending = '';
    if (prefix == 'g') {
      if (_pendingG != null || _operator != null) {
        // handled below
      }
      switch (key) {
        case 'g':
          final int line = _count == null ? 0 : (_count! - 1).clamp(0, lines.length - 1);
          if (_operator != null) {
            _applyMotionTo(Pos(line, 0), linewise: true, inclusive: false);
          } else {
            cursor = Pos(line, 0);
          }
          break;
        case 'e':
          cursor = _motionWordBack(cursor);
          break;
        case 't':
        case 'T':
          message = key == 't' ? 'next tab' : 'prev tab';
          break;
        case 'd':
          _gotoDefinition();
          break;
        case 'D':
          _gotoDefinition();
          break;
        case 'i':
          _gotoDefinition();
          break;
        case 'r':
          _gotoReferences();
          break;
        case 'c':
          _prefix = 'gc';
          pending = 'gc';
          _count = null;
          return;
        default:
          break;
      }
      _count = null;
      return;
    }
    if (prefix == 'gc') {
      if (key == 'c') {
        toggleCommentLines(cursor.line, cursor.line);
      } else {
        final Pos? dest = _motionFromKey(key);
        if (dest != null) {
          final int a = cursor.line < dest.line ? cursor.line : dest.line;
          final int b = cursor.line < dest.line ? dest.line : cursor.line;
          toggleCommentLines(a, b);
        }
      }
      _count = null;
      return;
    }
    if (prefix == 'z') {
      switch (key) {
        case 'z':
          _centerCursor();
          break;
        case 't':
          topLine = cursor.line;
          break;
        case 'b':
          topLine = (cursor.line - 20).clamp(0, lines.length - 1);
          break;
        default:
          message = 'fold $key';
          break;
      }
      return;
    }
    if (prefix == 'Z') {
      if (key == 'Z') {
        if (modified) {
          saveRequested = true;
          buffer.modified = false;
          message = 'written';
        }
        quitRequested = true;
      } else if (key == 'Q') {
        quitRequested = true;
        forceQuit = true;
      }
      _count = null;
      return;
    }
    if (prefix == '[' && key == 'd') {
      _gotoDiagnostic(-1);
      return;
    }
    if (prefix == ']' && key == 'd') {
      _gotoDiagnostic(1);
    }
  }

  void _leaderKey(String key) {
    final String sofar = '${_leader ?? ''}$key';
    _leader = sofar;
    pending = '<leader>$sofar';
    const Map<String, String> complete = <String, String>{
      'ff': 'findFiles',
      'fg': 'liveGrep',
      'fb': 'buffers',
      'fh': 'help',
      'y': 'yank',
      'Y': 'yankLine',
      'p': 'pasteKeep',
      'q': 'diagList',
      'd': 'diagFloat',
      'rn': 'rename',
      'ca': 'codeAction',
      'f': 'format',
      'll': 'texCompile',
      'lv': 'texView',
      'lc': 'texClean',
      'le': 'texErrors',
      'lt': 'texToc',
    };
    // `<leader>f` is a prefix of telescope maps; wait unless the next key arrives.
    if (sofar == 'f' || sofar == 'r' || sofar == 'c' || sofar == 'l') {
      return;
    }
    final String? action = complete[sofar];
    _leader = null;
    pending = '';
    if (action == null) {
      message = 'Unknown mapping <leader>$sofar';
      return;
    }
    _runLeader(action);
  }

  void confirmLeaderFormat() {
    if (_leader == 'f') {
      _leader = null;
      pending = '';
      _runLeader('format');
    }
  }

  void _runLeader(String action) {
    switch (action) {
      case 'findFiles':
        uiRequest = UiRequest.findFiles;
        break;
      case 'liveGrep':
        uiRequest = UiRequest.liveGrep;
        break;
      case 'buffers':
        uiRequest = UiRequest.buffers;
        break;
      case 'help':
        uiRequest = UiRequest.help;
        break;
      case 'yank':
        if (mode.isVisual) {
          _yankVisual();
        } else {
          _yankRange(TextRange(cursor, cursor.copy(col: cursor.col + 1)));
        }
        clipboard.text = unnamed.text;
        message = 'yanked to clipboard';
        if (mode.isVisual) {
          mode = VimMode.normal;
        }
        break;
      case 'yankLine':
        _yankRange(TextRange(Pos(cursor.line, 0), Pos(cursor.line, lines[cursor.line].length), linewise: true));
        clipboard
          ..text = unnamed.text
          ..linewise = true;
        message = 'yanked line to clipboard';
        break;
      case 'pasteKeep':
        if (mode.isVisual) {
          final Register saved = Register(text: unnamed.text, linewise: unnamed.linewise);
          _deleteVisual();
          unnamed
            ..text = saved.text
            ..linewise = saved.linewise;
          _paste(after: false);
        }
        break;
      case 'diagList':
        uiRequest = UiRequest.diagnostics;
        break;
      case 'diagFloat':
        uiRequest = UiRequest.hover;
        hoverText = _diagnosticAtCursor() ?? 'No diagnostic';
        break;
      case 'rename':
        uiRequest = UiRequest.rename;
        break;
      case 'codeAction':
        uiRequest = UiRequest.codeAction;
        break;
      case 'format':
        formatBuffer();
        break;
      case 'texCompile':
        uiRequest = UiRequest.vimtexCompile;
        message = filetype == 'latex' ? 'VimTeX compile' : 'VimTeX: not a TeX buffer';
        break;
      case 'texView':
        uiRequest = UiRequest.vimtexView;
        message = 'VimTeX view';
        break;
      case 'texClean':
        uiRequest = UiRequest.vimtexClean;
        message = 'VimTeX clean';
        break;
      case 'texErrors':
        uiRequest = UiRequest.vimtexErrors;
        message = diagnostics.isEmpty ? 'VimTeX: no errors' : diagnostics.first.message;
        break;
      case 'texToc':
        uiRequest = UiRequest.vimtexToc;
        hoverText = latexToc().join('\n');
        break;
    }
  }

  void _finishAwaitChar(String key) {
    final String kind = _awaitChar!;
    _awaitChar = null;
    if (key.length != 1) {
      _operator = null;
      pending = '';
      return;
    }
    if (kind == 'r') {
      _pushUndo();
      final String line = lines[cursor.line];
      if (cursor.col < line.length) {
        lines[cursor.line] = line.replaceRange(cursor.col, cursor.col + 1, key);
        buffer.modified = true;
      }
      pending = '';
      return;
    }
    _findKind = kind;
    _findChar = key;
    final Pos? dest = _findInLine(kind, key);
    if (dest == null) {
      _operator = null;
      pending = '';
      return;
    }
    if (_operator != null) {
      final bool inclusive = kind == 'f' || kind == 't';
      _applyMotionTo(dest, linewise: false, inclusive: inclusive);
    } else {
      cursor = dest;
      pending = '';
    }
  }

  void _repeatFind(bool reverse) {
    if (_findChar.isEmpty) {
      return;
    }
    String kind = _findKind;
    if (reverse) {
      kind = <String, String>{'f': 'F', 'F': 'f', 't': 'T', 'T': 't'}[kind] ?? kind;
    }
    final Pos? dest = _findInLine(kind, _findChar);
    if (dest != null) {
      cursor = dest;
    }
  }

  Pos? _findInLine(String kind, String ch) {
    final String line = lines[cursor.line];
    if (kind == 'f' || kind == 't') {
      final int idx = line.indexOf(ch, cursor.col + 1);
      if (idx < 0) {
        return null;
      }
      return Pos(cursor.line, kind == 't' ? idx - 1 : idx);
    }
    final int idx = line.lastIndexOf(ch, cursor.col - 1);
    if (idx < 0) {
      return null;
    }
    return Pos(cursor.line, kind == 'T' ? idx + 1 : idx);
  }

  void _enterInsert(Pos at, {bool replace = false, bool recordUndo = true}) {
    if (recordUndo) {
      _pushUndo();
      _insertUndoOpen = true;
    } else {
      _insertUndoOpen = true;
    }
    cursor = at;
    mode = replace ? VimMode.replace : VimMode.insert;
    keyboardRequested = true;
    _clampCursor(insert: true);
  }

  void _openLine({required bool below}) {
    _pushUndo();
    _insertUndoOpen = true;
    final String indent = options.smartindent ? _indentOf(cursor.line) : '';
    final int at = below ? cursor.line + 1 : cursor.line;
    lines.insert(at, indent);
    cursor = Pos(at, indent.length);
    buffer.modified = true;
    mode = VimMode.insert;
    keyboardRequested = true;
  }

  void _insertKey(String key) {
    if (key == '<C-Space>') {
      _refreshCompletions();
      return;
    }
    if (key == '<Tab>') {
      if (completions.isNotEmpty) {
        acceptCompletion();
        return;
      }
      _insertRaw(options.indentUnit);
      return;
    }
    if (key == '<CR>') {
      _insertNewline();
      return;
    }
    if (key == '<BS>' || key == '<C-h>') {
      _insertBackspace();
      return;
    }
    if (key.length != 1) {
      return;
    }
    if (mode == VimMode.replace) {
      _pushUndoIfNeeded();
      final String line = lines[cursor.line];
      if (cursor.col < line.length) {
        lines[cursor.line] = line.replaceRange(cursor.col, cursor.col + 1, key);
      } else {
        lines[cursor.line] = line + key;
      }
      cursor = cursor.copy(col: cursor.col + 1);
      buffer.modified = true;
      return;
    }
    _insertChar(key);
  }

  void _insertChar(String ch) {
    _pushUndoIfNeeded();
    final String line = lines[cursor.line];
    const Map<String, String> pairs = <String, String>{
      '(': ')',
      '[': ']',
      '{': '}',
      '"': '"',
      "'": "'",
      '`': '`',
    };
    if (pairs.containsKey(ch)) {
      final String close = pairs[ch]!;
      lines[cursor.line] = line.replaceRange(cursor.col, cursor.col, '$ch$close');
      cursor = cursor.copy(col: cursor.col + 1);
      buffer.modified = true;
      _refreshCompletions();
      return;
    }
    if (pairs.containsValue(ch) && cursor.col < line.length && line[cursor.col] == ch) {
      cursor = cursor.copy(col: cursor.col + 1);
      return;
    }
    lines[cursor.line] = line.replaceRange(cursor.col, cursor.col, ch);
    cursor = cursor.copy(col: cursor.col + 1);
    buffer.modified = true;
    _refreshCompletions();
  }

  void _insertRaw(String text) {
    _pushUndoIfNeeded();
    final String line = lines[cursor.line];
    lines[cursor.line] = line.replaceRange(cursor.col, cursor.col, text);
    cursor = cursor.copy(col: cursor.col + text.length);
    buffer.modified = true;
  }

  void _insertNewline() {
    _pushUndoIfNeeded();
    final String line = lines[cursor.line];
    final String left = line.substring(0, cursor.col);
    final String right = line.substring(cursor.col);
    String indent = options.smartindent ? _leadingWs(left) : '';
    if (options.smartindent && left.trimRight().endsWith('{') ||
        left.trimRight().endsWith(':') ||
        left.trimRight().endsWith('(')) {
      indent += options.indentUnit;
    }
    lines[cursor.line] = left;
    lines.insert(cursor.line + 1, '$indent$right');
    cursor = Pos(cursor.line + 1, indent.length);
    buffer.modified = true;
  }

  void _insertBackspace() {
    _pushUndoIfNeeded();
    if (cursor.col > 0) {
      final String line = lines[cursor.line];
      final String prev = line[cursor.col - 1];
      final String? next = cursor.col < line.length ? line[cursor.col] : null;
      const Map<String, String> pairs = <String, String>{
        '(': ')',
        '[': ']',
        '{': '}',
        '"': '"',
        "'": "'",
      };
      int end = cursor.col;
      if (next != null && pairs[prev] == next) {
        end = cursor.col + 1;
      }
      lines[cursor.line] = line.replaceRange(cursor.col - 1, end, '');
      cursor = cursor.copy(col: cursor.col - 1);
      buffer.modified = true;
      return;
    }
    if (cursor.line > 0) {
      final String current = lines.removeAt(cursor.line);
      final int col = lines[cursor.line - 1].length;
      lines[cursor.line - 1] = lines[cursor.line - 1] + current;
      cursor = Pos(cursor.line - 1, col);
      buffer.modified = true;
    }
  }

  void acceptCompletion() {
    if (completions.isEmpty) {
      return;
    }
    final String choice = completions[completionIndex.clamp(0, completions.length - 1)];
    final String prefix = _currentPrefix();
    for (int i = 0; i < prefix.length; i++) {
      _insertBackspace();
    }
    final String snippet = snippetsFor(filetype)[choice] ?? choice;
    for (int i = 0; i < snippet.length; i++) {
      if (snippet[i] == '\n') {
        _insertNewline();
      } else {
        _insertRaw(snippet[i]);
      }
    }
    completions = <String>[];
  }

  void _refreshCompletions() {
    final String prefix = _currentPrefix();
    if (prefix.isEmpty) {
      completions = <String>[];
      return;
    }
    final Set<String> found = <String>{};
    for (final String word in keywordsFor(filetype)) {
      if (word.startsWith(prefix)) {
        found.add(word);
      }
    }
    for (final String snip in snippetsFor(filetype).keys) {
      if (snip.startsWith(prefix)) {
        found.add(snip);
      }
    }
    final RegExp ident = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
    for (final String line in lines) {
      for (final Match match in ident.allMatches(line)) {
        final String word = match.group(0)!;
        if (word.startsWith(prefix) && word != prefix) {
          found.add(word);
        }
      }
    }
    completions = found.take(12).toList();
    completionIndex = 0;
  }

  String _currentPrefix() {
    final String line = lines[cursor.line];
    int i = cursor.col;
    while (i > 0 && _isIdent(line[i - 1])) {
      i--;
    }
    return line.substring(i, cursor.col);
  }

  void _commandKey(String key) {
    if (key == '<CR>') {
      final String cmd = commandLine;
      commandLine = '';
      mode = VimMode.normal;
      executeCommand(cmd);
      return;
    }
    if (key == '<BS>') {
      if (commandLine.isEmpty) {
        mode = VimMode.normal;
      } else {
        commandLine = commandLine.substring(0, commandLine.length - 1);
      }
      return;
    }
    if (key.length == 1) {
      commandLine += key;
    }
  }

  void executeCommand(String raw) {
    final String cmd = raw.trim();
    if (cmd.isEmpty) {
      return;
    }
    if (cmd == 'w' || cmd.startsWith('w ')) {
      saveRequested = true;
      if (cmd.startsWith('w ')) {
        buffer.path = cmd.substring(2).trim();
        buffer.filetype = detectFiletype(buffer.path);
      }
      buffer.modified = false;
      message = '"${buffer.path ?? '[No Name]'}" written';
      return;
    }
    if (cmd == 'q' || cmd == 'quit') {
      if (modified) {
        message = e37;
        return;
      }
      quitRequested = true;
      return;
    }
    if (cmd == 'q!' || cmd == 'quit!') {
      quitRequested = true;
      forceQuit = true;
      return;
    }
    if (cmd == 'wq' || cmd == 'x' || cmd == 'xit' || cmd == 'wq!' || cmd == 'x!') {
      saveRequested = true;
      buffer.modified = false;
      quitRequested = true;
      forceQuit = cmd.endsWith('!');
      message = 'written';
      return;
    }
    if (cmd == 'qa' || cmd == 'qall' || cmd == 'qa!' || cmd == 'qall!') {
      if (!cmd.endsWith('!') && buffers.any((BufferState b) => b.modified)) {
        message = e37;
        return;
      }
      quitRequested = true;
      forceQuit = cmd.endsWith('!');
      return;
    }
    if (cmd == 'wqa' || cmd == 'xa' || cmd == 'wqa!' || cmd == 'xa!') {
      saveRequested = true;
      for (final BufferState item in buffers) {
        item.modified = false;
      }
      quitRequested = true;
      forceQuit = cmd.endsWith('!');
      message = 'written';
      return;
    }
    if (cmd.startsWith('e ')) {
      uiRequest = UiRequest.findFiles;
      message = 'edit ${cmd.substring(2)}';
      buffer.path = cmd.substring(2).trim();
      return;
    }
    if (cmd == 'sp' || cmd == 'vsp') {
      windowCount = 2;
      message = cmd == 'sp' ? 'horizontal split' : 'vertical split';
      return;
    }
    message = 'Not an editor command: $cmd';
  }

  void _searchKey(String key) {
    if (key == '<CR>') {
      lastSearch = commandLine;
      commandLine = '';
      mode = VimMode.normal;
      _searchNext(forward: searchForward);
      _centerCursor();
      return;
    }
    if (key == '<BS>') {
      if (commandLine.isEmpty) {
        mode = VimMode.normal;
      } else {
        commandLine = commandLine.substring(0, commandLine.length - 1);
      }
      return;
    }
    if (key.length == 1) {
      commandLine += key;
      if (options.incsearch) {
        lastSearch = commandLine;
      }
    }
  }

  void _searchNext({required bool forward}) {
    if (lastSearch.isEmpty) {
      return;
    }
    final bool sensitive = options.caseSensitiveFor(lastSearch);
    final String needle = sensitive ? lastSearch : lastSearch.toLowerCase();
    final int total = lines.length;
    for (int step = 1; step <= total; step++) {
      final int lineIndex = forward
          ? (cursor.line + step) % total
          : (cursor.line - step) % total;
      final int line = lineIndex < 0 ? lineIndex + total : lineIndex;
      final String hay = sensitive ? lines[line] : lines[line].toLowerCase();
      final int idx = forward ? hay.indexOf(needle) : hay.lastIndexOf(needle);
      if (idx >= 0 && (step > 0 || idx != cursor.col)) {
        if (line == cursor.line) {
          final int from = forward ? cursor.col + 1 : cursor.col - 1;
          final int hit = forward ? hay.indexOf(needle, from) : hay.lastIndexOf(needle, from < 0 ? 0 : from);
          if (hit >= 0) {
            cursor = Pos(line, hit);
            return;
          }
          continue;
        }
        cursor = Pos(line, idx);
        return;
      }
    }
    message = 'Pattern not found: $lastSearch';
  }

  void toggleCommentLines(int start, int end) {
    final CommentStyle style = commentStyleFor(filetype);
    if (style.line == null && style.blockOpen == null) {
      message = 'No comment style for $filetype';
      return;
    }
    _pushUndo();
    final String token = style.line ?? style.blockOpen!;
    bool allCommented = true;
    for (int i = start; i <= end; i++) {
      if (lines[i].trim().isEmpty) {
        continue;
      }
      if (!lines[i].trimLeft().startsWith(token)) {
        allCommented = false;
        break;
      }
    }
    for (int i = start; i <= end; i++) {
      if (lines[i].trim().isEmpty) {
        continue;
      }
      if (style.line != null) {
        if (allCommented) {
          final int idx = lines[i].indexOf(style.line!);
          String next = lines[i].replaceFirst(style.line!, '');
          if (idx >= 0 && next.length > idx && next[idx] == ' ') {
            next = next.replaceRange(idx, idx + 1, '');
          }
          lines[i] = next;
        } else {
          final int indent = _firstNonBlank(i);
          lines[i] = '${lines[i].substring(0, indent)}${style.line!} ${lines[i].substring(indent)}';
        }
      } else {
        if (allCommented) {
          lines[i] = lines[i]
              .replaceFirst(style.blockOpen!, '')
              .replaceFirst(style.blockClose!, '')
              .trimRight();
        } else {
          lines[i] = '${style.blockOpen} ${lines[i]} ${style.blockClose}';
        }
      }
    }
    buffer.modified = true;
  }

  void formatBuffer() {
    _pushUndo();
    int indent = 0;
    for (int i = 0; i < lines.length; i++) {
      final String trimmed = lines[i].trim();
      if (trimmed.startsWith('}') || trimmed.startsWith(']') || trimmed.startsWith(')')) {
        indent = (indent - 1).clamp(0, 64);
      }
      lines[i] = trimmed.isEmpty ? '' : '${options.indentUnit * indent}$trimmed';
      if (trimmed.endsWith('{') || trimmed.endsWith('(') || trimmed.endsWith(':')) {
        indent++;
      }
    }
    buffer.modified = true;
    message = 'formatted';
  }

  void renameIdentifier(String newName) {
    final String? old = identifierAtCursor();
    if (old == null || newName.isEmpty) {
      return;
    }
    _pushUndo();
    final RegExp re = RegExp('\\b${RegExp.escape(old)}\\b');
    for (int i = 0; i < lines.length; i++) {
      lines[i] = lines[i].replaceAll(re, newName);
    }
    buffer.modified = true;
    message = 'renamed $old → $newName';
  }

  String? identifierAtCursor() {
    final String line = lines[cursor.line];
    if (line.isEmpty) {
      return null;
    }
    int start = cursor.col.clamp(0, line.length - 1);
    int end = start;
    if (!_isIdent(line[start]) && start > 0) {
      start--;
      end = start;
    }
    if (!_isIdent(line[start])) {
      return null;
    }
    while (start > 0 && _isIdent(line[start - 1])) {
      start--;
    }
    while (end + 1 < line.length && _isIdent(line[end + 1])) {
      end++;
    }
    return line.substring(start, end + 1);
  }

  void _gotoDefinition() {
    final String? id = identifierAtCursor();
    if (id == null) {
      return;
    }
    final RegExp def = RegExp(
      '(class|def|function|fun|void|int|final|var|let|const|struct)\\s+$id\\b|\\b$id\\s*\\(',
    );
    for (int i = 0; i < lines.length; i++) {
      if (def.hasMatch(lines[i]) || lines[i].contains('$id(') && i != cursor.line) {
        cursor = Pos(i, lines[i].indexOf(id).clamp(0, lines[i].length));
        message = 'definition of $id';
        return;
      }
    }
    message = 'No definition for $id';
  }

  void _gotoReferences() {
    final String? id = identifierAtCursor();
    if (id == null) {
      return;
    }
    hoverText = referencesOf(id).join('\n');
    uiRequest = UiRequest.hover;
    message = '${referencesOf(id).length} references';
  }

  List<String> referencesOf(String id) {
    final List<String> hits = <String>[];
    final RegExp re = RegExp('\\b${RegExp.escape(id)}\\b');
    for (int i = 0; i < lines.length; i++) {
      if (re.hasMatch(lines[i])) {
        hits.add('${i + 1}: ${lines[i].trim()}');
      }
    }
    return hits;
  }

  void _hover() {
    final String? id = identifierAtCursor();
    hoverText = id == null ? 'No identifier' : '$id  ($filetype)';
    uiRequest = UiRequest.hover;
  }

  List<String> latexToc() {
    final List<String> toc = <String>[];
    final RegExp re = RegExp(r'\\(section|subsection|chapter)\{([^}]*)\}');
    for (int i = 0; i < lines.length; i++) {
      final Match? m = re.firstMatch(lines[i]);
      if (m != null) {
        toc.add('${i + 1}: ${m.group(1)} ${m.group(2)}');
      }
    }
    return toc;
  }

  void _refreshDiagnostics() {
    diagnostics.clear();
    int balance = 0;
    for (int i = 0; i < lines.length; i++) {
      for (int c = 0; c < lines[i].length; c++) {
        if (lines[i][c] == '{') {
          balance++;
        } else if (lines[i][c] == '}') {
          balance--;
          if (balance < 0) {
            diagnostics.add(Diagnostic(i, 'Unmatched }'));
            balance = 0;
          }
        }
      }
    }
    if (balance > 0) {
      diagnostics.add(Diagnostic(lines.length - 1, 'Unclosed {'));
    }
  }

  String? _diagnosticAtCursor() {
    for (final Diagnostic d in diagnostics) {
      if (d.line == cursor.line) {
        return d.message;
      }
    }
    return diagnostics.isEmpty ? null : diagnostics.first.message;
  }

  void _gotoDiagnostic(int dir) {
    _refreshDiagnostics();
    if (diagnostics.isEmpty) {
      message = 'No diagnostics';
      return;
    }
    if (dir > 0) {
      final Diagnostic next = diagnostics.firstWhere(
        (Diagnostic d) => d.line > cursor.line,
        orElse: () => diagnostics.first,
      );
      cursor = Pos(next.line, 0);
      message = next.message;
    } else {
      final Diagnostic prev = diagnostics.lastWhere(
        (Diagnostic d) => d.line < cursor.line,
        orElse: () => diagnostics.last,
      );
      cursor = Pos(prev.line, 0);
      message = prev.message;
    }
  }

  void _paste({required bool after}) {
    final Register reg = unnamed.text.isNotEmpty ? unnamed : clipboard;
    if (reg.text.isEmpty) {
      return;
    }
    _pushUndo();
    if (reg.linewise) {
      final int at = after ? cursor.line + 1 : cursor.line;
      lines.insertAll(at, reg.text.split('\n'));
      cursor = Pos(at, 0);
    } else {
      final String line = lines[cursor.line];
      final int col = after
          ? (cursor.col + (line.isEmpty ? 0 : 1)).clamp(0, line.length)
          : cursor.col;
      if (reg.text.contains('\n')) {
        final List<String> parts = reg.text.split('\n');
        final String head = line.substring(0, col);
        final String tail = line.substring(col);
        lines[cursor.line] = head + parts.first;
        lines.insertAll(cursor.line + 1, parts.sublist(1));
        lines[cursor.line + parts.length - 1] += tail;
      } else {
        lines[cursor.line] = line.replaceRange(col, col, reg.text);
        cursor = cursor.copy(col: col + reg.text.length - 1);
      }
    }
    buffer.modified = true;
  }

  void _yankVisual() {
    final TextRange range = _visualRange();
    _yankRange(range);
  }

  void _deleteVisual() {
    _pushUndo();
    _deleteRange(_visualRange());
    mode = VimMode.normal;
  }

  TextRange _visualRange() {
    Pos a = visualAnchor;
    Pos b = cursor;
    if (_compare(b, a) < 0) {
      final Pos tmp = a;
      a = b;
      b = tmp;
    }
    if (mode == VimMode.visualLine) {
      return TextRange(Pos(a.line, 0), Pos(b.line, lines[b.line].length), linewise: true);
    }
    return TextRange(a, b.copy(col: b.col + 1));
  }

  void _moveVisualLines(int dir) {
    _pushUndo();
    Pos a = visualAnchor;
    Pos b = cursor;
    int start = a.line < b.line ? a.line : b.line;
    int end = a.line < b.line ? b.line : a.line;
    if (dir > 0 && end + 1 < lines.length) {
      final String moved = lines.removeAt(end + 1);
      lines.insert(start, moved);
      start++;
      end++;
    } else if (dir < 0 && start > 0) {
      final String moved = lines.removeAt(start - 1);
      lines.insert(end, moved);
      start--;
      end--;
    }
    visualAnchor = Pos(start, 0);
    cursor = Pos(end, 0);
    mode = VimMode.visualLine;
    buffer.modified = true;
  }

  void _joinLines() {
    if (cursor.line + 1 >= lines.length) {
      return;
    }
    _pushUndo();
    final String next = lines.removeAt(cursor.line + 1).trimLeft();
    final String cur = lines[cursor.line];
    final int col = cur.length;
    lines[cursor.line] = cur.endsWith(' ') || next.isEmpty ? '$cur$next' : '$cur $next';
    cursor = cursor.copy(col: col);
    buffer.modified = true;
  }

  void _deleteChars(int count) {
    final String line = lines[cursor.line];
    if (line.isEmpty) {
      return;
    }
    final int end = (cursor.col + count).clamp(0, line.length);
    unnamed.text = line.substring(cursor.col, end);
    lines[cursor.line] = line.replaceRange(cursor.col, end, '');
    buffer.modified = true;
    _clampCursor();
  }

  void _deleteToEnd() {
    final String line = lines[cursor.line];
    unnamed.text = line.substring(cursor.col);
    lines[cursor.line] = line.substring(0, cursor.col);
    buffer.modified = true;
  }

  void _windowNav(String key) {
    if (windowCount < 2) {
      windowCount = 2;
    }
    if (key == '<C-h>' || key == '<C-k>') {
      activeWindow = 0;
    } else {
      activeWindow = 1;
    }
    if (buffers.length > 1) {
      if (key == '<C-l>' || key == '<C-j>') {
        switchBuffer((bufferIndex + 1) % buffers.length);
      } else {
        switchBuffer((bufferIndex - 1 + buffers.length) % buffers.length);
      }
    }
    message = 'window ${activeWindow + 1}';
  }

  void _moveBy(int count, Pos Function(Pos) step) {
    Pos p = cursor;
    for (int i = 0; i < count; i++) {
      p = step(p);
    }
    cursor = p;
    _clampCursor();
  }

  void _repeatMotion(Pos Function(Pos) motion) {
    Pos p = cursor;
    for (int i = 0; i < _repeat; i++) {
      p = motion(p);
    }
    cursor = p;
  }

  Pos _motionWordForward(Pos p) {
    int line = p.line;
    int col = p.col;
    String text = lines[line];
    if (col < text.length && _isWord(text[col])) {
      while (col < text.length && _isWord(text[col])) {
        col++;
      }
    } else if (col < text.length && !_isSpace(text[col])) {
      while (col < text.length && !_isWord(text[col]) && !_isSpace(text[col])) {
        col++;
      }
    }
    while (true) {
      text = lines[line];
      while (col < text.length && _isSpace(text[col])) {
        col++;
      }
      if (col < text.length) {
        return Pos(line, col);
      }
      if (line + 1 >= lines.length) {
        return Pos(line, _lineEndCol(line, insert: false));
      }
      line++;
      col = 0;
    }
  }

  Pos _motionWordBack(Pos p) {
    int line = p.line;
    int col = p.col;
    if (col == 0) {
      if (line == 0) {
        return const Pos(0, 0);
      }
      line--;
      col = lines[line].length;
    } else {
      col--;
    }
    while (true) {
      final String text = lines[line];
      while (col > 0 && (col >= text.length || _isSpace(text[col]))) {
        col--;
      }
      if (text.isEmpty) {
        if (line == 0) {
          return const Pos(0, 0);
        }
        line--;
        col = lines[line].length;
        continue;
      }
      final bool word = _isWord(text[col.clamp(0, text.length - 1)]);
      while (col > 0 && _isWord(text[col - 1]) == word && !_isSpace(text[col - 1])) {
        col--;
      }
      return Pos(line, col);
    }
  }

  Pos _motionWordEnd(Pos p) {
    int line = p.line;
    int col = p.col + 1;
    while (line < lines.length) {
      final String text = lines[line];
      while (col < text.length && _isSpace(text[col])) {
        col++;
      }
      if (col < text.length) {
        final bool word = _isWord(text[col]);
        while (col + 1 < text.length && _isWord(text[col + 1]) == word && !_isSpace(text[col + 1])) {
          col++;
        }
        return Pos(line, col);
      }
      line++;
      col = 0;
    }
    return Pos(lines.length - 1, _lineEndCol(lines.length - 1, insert: false));
  }

  void _pushUndo() {
    _undo.add(
      UndoFrame(
        lines: List<String>.from(lines),
        cursor: cursor,
        modified: buffer.modified,
      ),
    );
    _redo.clear();
    _insertUndoOpen = false;
  }

  void _pushUndoIfNeeded() {
    if (!_insertUndoOpen) {
      _pushUndo();
      _insertUndoOpen = true;
    }
  }

  void _commitInsertUndo() {
    _insertUndoOpen = false;
    _refreshDiagnostics();
  }

  void _undoOnce() {
    if (_undo.isEmpty) {
      message = 'Already at oldest change';
      return;
    }
    _redo.add(UndoFrame(lines: List<String>.from(lines), cursor: cursor, modified: buffer.modified));
    final UndoFrame frame = _undo.removeLast();
    buffer.lines = List<String>.from(frame.lines);
    cursor = frame.cursor;
    buffer.modified = frame.modified;
  }

  void _redoOnce() {
    if (_redo.isEmpty) {
      message = 'Already at newest change';
      return;
    }
    _undo.add(UndoFrame(lines: List<String>.from(lines), cursor: cursor, modified: buffer.modified));
    final UndoFrame frame = _redo.removeLast();
    buffer.lines = List<String>.from(frame.lines);
    cursor = frame.cursor;
    buffer.modified = frame.modified;
  }

  void _clampCursor({bool insert = false}) {
    if (lines.isEmpty) {
      lines.add('');
    }
    final int line = cursor.line.clamp(0, lines.length - 1);
    final bool insertLike = insert || mode.isInsertLike;
    final int maxCol = insertLike
        ? lines[line].length
        : (lines[line].isEmpty ? 0 : lines[line].length - 1);
    final int col = cursor.col.clamp(0, maxCol < 0 ? 0 : maxCol);
    cursor = Pos(line, col);
  }

  void applyScrollOff(int visibleRows) => _applyScrollOff(visibleRows);

  void _applyScrollOff(int visibleRows) {
    final int off = options.scrolloff.clamp(0, (visibleRows / 2).floor());
    if (cursor.line < topLine + off) {
      topLine = (cursor.line - off).clamp(0, lines.length - 1);
    }
    if (cursor.line > topLine + visibleRows - 1 - off) {
      topLine = (cursor.line - visibleRows + 1 + off).clamp(0, lines.length - 1);
    }
  }

  void _centerCursor() {
    topLine = (cursor.line - 8).clamp(0, lines.length - 1);
  }

  int _firstNonBlank(int line) {
    final String text = lines[line];
    int i = 0;
    while (i < text.length && (text[i] == ' ' || text[i] == '\t')) {
      i++;
    }
    return i;
  }

  int _lineEndCol(int line, {required bool insert}) {
    final int len = lines[line].length;
    if (insert) {
      return len;
    }
    return len == 0 ? 0 : len - 1;
  }

  String _indentOf(int line) => _leadingWs(lines[line]);

  String _leadingWs(String text) {
    int i = 0;
    while (i < text.length && (text[i] == ' ' || text[i] == '\t')) {
      i++;
    }
    return text.substring(0, i);
  }

  int _compare(Pos a, Pos b) {
    if (a.line != b.line) {
      return a.line - b.line;
    }
    return a.col - b.col;
  }

  bool _isDigit(String ch) => ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
  bool _isSpace(String ch) => ch == ' ' || ch == '\t';
  bool _isWord(String ch) {
    final int c = ch.codeUnitAt(0);
    return (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        ch == '_';
  }

  bool _isIdent(String ch) => _isWord(ch);

  bool isVisualSelected(int line, int col) {
    if (!mode.isVisual) {
      return false;
    }
    final TextRange range = _visualRange();
    if (range.linewise) {
      return line >= range.start.line && line <= range.end.line;
    }
    final Pos p = Pos(line, col);
    return _compare(p, range.start) >= 0 && _compare(p, range.end) < 0;
  }
}
