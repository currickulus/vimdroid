import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../decoder/decoder_lock.dart';
import '../decoder/decoder_trie.dart';
import '../engine/frame_builder.dart';
import '../engine/quit_commands.dart';
import '../engine/vim_engine.dart';
import '../models/editor_frame.dart';
import '../models/vim_mode.dart';
import '../rpc/nvim_client.dart';
import '../rpc/redraw.dart';
import '../runtime/nvim_runtime.dart';
import '../theme/tokyonight.dart';
import '../workspace/workspace.dart';
import 'decoder_ring.dart';
import 'grid_canvas.dart';
import 'insert_ime.dart';
import 'open_pinch.dart';
import 'picker_sheet.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    this.enableRuntime = true,
    this.engine,
    this.onExit,
  });

  final bool enableRuntime;
  final VimEngine? engine;

  /// Called when a quit command succeeds. Tests inject this so the runner stays alive.
  final Future<void> Function()? onExit;

  @override
  State<EditorScreen> createState() => EditorScreenState();
}

class EditorScreenState extends State<EditorScreen> {
  late final VimEngine engine;
  final DecoderTrie trie = DecoderTrie.standard();
  final FocusNode imeFocus = FocusNode(debugLabel: 'insert-ime');
  final FocusNode keyboardFocus = FocusNode(debugLabel: 'editor-keys');
  final NvimClient nvim = NvimClient();
  final NvimGrid nvimGrid = NvimGrid();
  late final RedrawHandler redrawHandler;
  final NvimRuntime runtime = NvimRuntime();

  bool ringOpen = false;
  Offset ringFocal = Offset.zero;
  Size ringViewport = Size.zero;
  bool usingNvim = false;
  String backendLabel = 'local';
  String connectionStatus = 'Local Vim engine';
  UiRequest picker = UiRequest.none;
  StreamSubscription<List<Object?>>? _redrawSub;
  StreamSubscription<void>? _disconnectSub;
  StreamSubscription<String>? _errorSub;
  int _cols = 80;
  int _rows = 24;
  bool _remoteQuitPending = false;
  bool _exiting = false;

  @visibleForTesting
  bool get keyboardVisible => engine.keyboardRequested && !usingNvim
      ? true
      : engine.mode.isInsertLike;

  @override
  void initState() {
    super.initState();
    engine = widget.engine ??
        VimEngine(
          text: SampleWorkspace.welcome.content,
          path: SampleWorkspace.welcome.path,
        );
    if (widget.engine == null) {
      for (final WorkspaceFile file in SampleWorkspace.files.skip(1)) {
        engine.buffers.add(
          BufferState(
            lines: file.content.split('\n'),
            path: file.path,
          ),
        );
      }
    }
    redrawHandler = RedrawHandler(nvimGrid);
    _redrawSub = nvim.redraws.listen((List<Object?> events) {
      redrawHandler.handle(events);
      if (mounted) {
        setState(() {});
      }
    });
    _disconnectSub = nvim.disconnects.listen((_) {
      unawaited(_onRemoteDisconnect());
    });
    _errorSub = nvim.errors.listen((String error) {
      if (!usingNvim || !mounted) {
        return;
      }
      setState(() {
        connectionStatus = error;
      });
    });
    if (widget.enableRuntime) {
      unawaited(_bootstrapRuntime());
    }
  }

  Future<void> _bootstrapRuntime() async {
    try {
      await runtime.extractConfig();
      if (mounted) {
        setState(() {
          connectionStatus = 'Config extracted to app storage';
        });
      }
    } catch (_) {
      // Tests and desktop hosts without path_provider still run the local engine.
    }
  }

  @override
  void dispose() {
    _redrawSub?.cancel();
    _disconnectSub?.cancel();
    _errorSub?.cancel();
    nvim.dispose();
    imeFocus.dispose();
    keyboardFocus.dispose();
    super.dispose();
  }

  EditorFrame get frame {
    if (usingNvim) {
      return nvimGrid.toFrame();
    }
    return FrameBuilder.fromEngine(engine, rows: _rows, cols: _cols);
  }

  Future<void> sendKeys(String keys) async {
    if (usingNvim) {
      if (isQuitCommand(keys)) {
        _remoteQuitPending = true;
      }
      try {
        await nvim.input(_toNvimKeys(keys));
      } catch (_) {
        if (_remoteQuitPending || !nvim.connected) {
          await _onRemoteDisconnect();
        }
      }
      return;
    }
    engine.feed(keys);
    await _afterEngine(openKeyboard: isInsertEntryCommand(keys));
  }

  String _toNvimKeys(String keys) {
    return keys
        .replaceAll('<CR>', '\r')
        .replaceAll('<Esc>', '\u001b')
        .replaceAll('<Space>', ' ')
        .replaceAll('<BS>', '\b');
  }

  Future<void> _afterEngine({bool openKeyboard = false}) async {
    bool saved = true;
    if (engine.saveRequested) {
      engine.saveRequested = false;
      saved = await _saveCurrent();
    }
    if (engine.uiRequest != UiRequest.none) {
      picker = engine.uiRequest;
      engine.uiRequest = UiRequest.none;
    }
    if (engine.quitRequested) {
      engine.quitRequested = false;
      if (!saved) {
        engine.message = 'Save failed; not quitting';
      } else {
        if (mounted) {
          setState(() {});
        }
        await _exitApp();
        return;
      }
    }
    if (mounted) {
      setState(() {});
    }
    if (openKeyboard && engine.mode.isInsertLike) {
      imeFocus.requestFocus();
    } else if (!engine.mode.isInsertLike) {
      imeFocus.unfocus();
      keyboardFocus.requestFocus();
    }
  }

  Future<void> _exitApp() async {
    if (_exiting) {
      return;
    }
    _exiting = true;
    final Future<void> Function() exit = widget.onExit ?? SystemNavigator.pop;
    await exit();
  }

  Future<void> _onRemoteDisconnect() async {
    if (!usingNvim) {
      return;
    }
    if (_remoteQuitPending) {
      _remoteQuitPending = false;
      await _exitApp();
      return;
    }
    usingNvim = false;
    backendLabel = 'local';
    connectionStatus = 'Neovim disconnected';
    engine.message = 'Neovim disconnected';
    if (mounted) {
      setState(() {});
    }
  }

  /// Grid padding around the painted cells. The canvas currently draws from the origin.
  static const double gridPadding = 0;

  Future<void> placeCursorAt(Offset local, double cellWidth, double cellHeight) async {
    if (ringOpen) {
      return;
    }
    final double x = local.dx - gridPadding;
    final double y = local.dy - gridPadding;
    final int row = (y / cellHeight).floor().clamp(0, _rows - 1);
    final int gridCol = (x / cellWidth).floor().clamp(0, _cols - 1);
    if (usingNvim) {
      await nvim.clickGrid(row, gridCol);
      return;
    }
    final int gutter = FrameBuilder.gutterWidth(engine);
    engine.placeCursor(engine.topLine + row, gridCol - gutter);
    if (!engine.mode.isInsertLike) {
      imeFocus.unfocus();
      keyboardFocus.requestFocus();
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<bool> _saveCurrent() async {
    if (!widget.enableRuntime) {
      engine.message = 'saved ${engine.path ?? '[No Name]'}';
      return true;
    }
    try {
      final Directory dir = await getApplicationDocumentsDirectory();
      final String name = (engine.path ?? 'untitled.txt').replaceAll('/', '_');
      final File file = File('${dir.path}/$name');
      await file.writeAsString(engine.text);
      engine.message = 'wrote ${file.path}';
      return true;
    } catch (error) {
      engine.message = 'save failed: $error';
      return false;
    }
  }

  void _openRing(Offset focal, Size viewport) {
    setState(() {
      ringOpen = true;
      ringFocal = focal;
      ringViewport = viewport;
    });
  }

  void _closeRing() {
    setState(() => ringOpen = false);
  }

  Future<void> _executeKeys(String keys) async {
    final String bare = keys.endsWith('\r') ? keys.substring(0, keys.length - 1) : keys;
    if (!usingNvim && bare == ' f') {
      engine.feed(' f');
      engine.confirmLeaderFormat();
      _closeRing();
      await _afterEngine();
      return;
    }
    _closeRing();
    await sendKeys(keys);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      unawaited(sendKeys('<Esc>'));
      return KeyEventResult.handled;
    }
    if (!usingNvim && engine.mode.isInsertLike) {
      return KeyEventResult.ignored;
    }
    final bool ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl) {
      final String letter = event.logicalKey.keyLabel.toLowerCase();
      if (letter == 'h' || letter == 'j' || letter == 'k' || letter == 'l' || letter == 'r') {
        unawaited(sendKeys('<C-$letter>'));
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      unawaited(sendKeys('<CR>'));
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      unawaited(sendKeys('<BS>'));
      return KeyEventResult.handled;
    }
    final String? ch = event.character;
    if (ch != null && ch.isNotEmpty) {
      unawaited(sendKeys(ch == ' ' ? '<Space>' : ch));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _connectRemote(String host, int port) async {
    try {
      await nvim.connect(host, port);
      await nvim.attachUi(_cols, _rows);
      setState(() {
        usingNvim = true;
        backendLabel = 'nvim';
        connectionStatus = 'Connected to $host:$port';
      });
    } catch (error) {
      setState(() {
        connectionStatus = 'Connect failed: $error';
      });
    }
  }

  Future<void> _launchLocalNvim() async {
    final bool ok = await runtime.launchHeadless();
    if (!ok) {
      setState(() {
        connectionStatus = runtime.lastError ?? 'Unable to launch nvim';
      });
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await _connectRemote('127.0.0.1', runtime.listenPort);
  }

  void _openFile(String path) {
    final WorkspaceFile? file = SampleWorkspace.byPath(path);
    if (file == null) {
      return;
    }
    final int existing = engine.buffers.indexWhere((BufferState b) => b.path == path);
    if (existing >= 0) {
      engine.switchBuffer(existing);
    } else {
      engine.addBuffer(file.content, path: file.path);
    }
    picker = UiRequest.none;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: keyboardFocus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: TokyoNight.bg,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              const double cellW = 8.4;
              const double cellH = 18;
              _cols = (constraints.maxWidth / cellW).floor().clamp(20, 240);
              _rows = ((constraints.maxHeight - 96) / cellH).floor().clamp(8, 120);
              final EditorFrame current = frame;
              return Stack(
                children: <Widget>[
                  Column(
                    children: <Widget>[
                      _header(),
                      Expanded(
                        child: OpenPinchDetector(
                          ringOpen: ringOpen,
                          onOpenPinch: (Offset focal) =>
                              _openRing(focal, Size(constraints.maxWidth, constraints.maxHeight)),
                          onClosePinch: _closeRing,
                          child: GestureDetector(
                            key: const Key('editor-grid'),
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (TapUpDetails details) {
                              unawaited(placeCursorAt(details.localPosition, cellW, cellH));
                            },
                            child: GridCanvas(
                              frame: current,
                              cellWidth: cellW,
                              cellHeight: cellH,
                            ),
                          ),
                        ),
                      ),
                      if (!usingNvim && engine.completions.isNotEmpty) _completionBar(),
                      _status(current),
                      _cmdline(current),
                    ],
                  ),
                  InsertIme(
                    focusNode: imeFocus,
                    active: !usingNvim && engine.mode.isInsertLike,
                    onText: (String text) {
                      engine.insertText(text);
                      unawaited(_afterEngine());
                    },
                    onBackspace: () {
                      engine.feedKey('<BS>');
                      unawaited(_afterEngine());
                    },
                    onEnter: () {
                      engine.feedKey('<CR>');
                      unawaited(_afterEngine());
                    },
                  ),
                  if (!usingNvim && engine.mode.isInsertLike)
                    Positioned(
                      right: 12,
                      bottom: 56,
                      child: _escPill(),
                    ),
                  if (ringOpen)
                    DecoderRing(
                      trie: trie,
                      focal: ringFocal,
                      viewport: ringViewport,
                      onExecute: (String keys) => unawaited(_executeKeys(keys)),
                      onDismiss: _closeRing,
                    ),
                  if (picker != UiRequest.none) _pickerOverlay(),
                  if (!usingNvim && engine.hoverText.isNotEmpty && picker == UiRequest.hover)
                    _hoverCard(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      height: 36,
      color: TokyoNight.bgDark,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          Image.asset(
            'assets/images/vimdroid_logo.png',
            width: 24,
            height: 24,
            errorBuilder: (_, _, _) => const SizedBox(width: 24, height: 24),
          ),
          const SizedBox(width: 8),
          const Text(
            'vimdroid',
            style: TextStyle(color: TokyoNight.fg, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              connectionStatus,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: TokyoNight.comment, fontSize: 12),
            ),
          ),
          IconButton(
            key: const Key('connection-button'),
            tooltip: 'Connection',
            onPressed: _showConnectionSheet,
            icon: const Icon(Icons.settings_ethernet, color: TokyoNight.blue, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _status(EditorFrame current) {
    final Color modeColor = switch (current.mode) {
      VimMode.insert => TokyoNight.modeInsert,
      VimMode.visual || VimMode.visualLine => TokyoNight.modeVisual,
      VimMode.replace => TokyoNight.modeReplace,
      VimMode.command || VimMode.search => TokyoNight.modeCommand,
      VimMode.normal => TokyoNight.modeNormal,
    };
    return Container(
      height: 24,
      color: TokyoNight.statusBg,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            color: modeColor,
            child: Text(
              current.mode.label,
              style: const TextStyle(
                color: TokyoNight.bg,
                fontFamily: TokyoNight.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              current.statusLeft,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: TokyoNight.statusFg,
                fontFamily: TokyoNight.fontFamily,
                fontSize: 12,
              ),
            ),
          ),
          if (current.pending.isNotEmpty)
            Text(
              current.pending,
              style: const TextStyle(color: TokyoNight.yellow, fontFamily: TokyoNight.fontFamily),
            ),
          const SizedBox(width: 8),
          Text(
            current.statusRight,
            style: const TextStyle(
              color: TokyoNight.fgDark,
              fontFamily: TokyoNight.fontFamily,
              fontSize: 12,
            ),
          ),
          if (!usingNvim && engine.mode.isInsertLike) ...<Widget>[
            const SizedBox(width: 8),
            GestureDetector(
              key: const Key('status-esc'),
              onTap: () => unawaited(sendKeys('<Esc>')),
              child: const Text('ESC', style: TextStyle(color: TokyoNight.red, fontWeight: FontWeight.bold)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cmdline(EditorFrame current) {
    final String text = current.cmdline.isNotEmpty ? current.cmdline : current.message;
    final bool error = text.startsWith('E') || text.toLowerCase().contains('no write since last change');
    return Container(
      key: const Key('editor-cmdline'),
      height: 36,
      width: double.infinity,
      color: TokyoNight.bg,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: error ? TokyoNight.red : TokyoNight.fg,
          fontFamily: TokyoNight.fontFamily,
          fontSize: 13,
          fontWeight: error ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
  }

  Widget _escPill() {
    return Material(
      color: TokyoNight.bgHighlight,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('esc-pill'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => unawaited(sendKeys('<Esc>')),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text('ESC', style: TextStyle(color: TokyoNight.red, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _completionBar() {
    return Container(
      height: 32,
      color: TokyoNight.bgHighlight,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: engine.completions
            .map(
              (String item) => TextButton(
                onPressed: () {
                  engine.completions = <String>[item];
                  engine.acceptCompletion();
                  unawaited(_afterEngine());
                },
                child: Text(item, style: const TextStyle(color: TokyoNight.fg)),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _pickerOverlay() {
    List<String> items = workspacePaths();
    String title = 'Files';
    if (picker == UiRequest.liveGrep) {
      title = 'Live grep';
    } else if (picker == UiRequest.buffers) {
      title = 'Buffers';
      items = engine.buffers.map((BufferState b) => b.path ?? '[No Name]').toList();
    } else if (picker == UiRequest.help) {
      title = 'Help';
      items = helpLines();
    } else if (picker == UiRequest.diagnostics) {
      title = 'Diagnostics';
      items = engine.diagnostics.map((Diagnostic d) => '${d.line + 1}: ${d.message}').toList();
    } else if (picker == UiRequest.findFiles) {
      title = 'Find files';
    }
    return Positioned.fill(
      child: PickerSheet(
        title: title,
        items: items,
        onSelected: (String item) {
          if (picker == UiRequest.help || picker == UiRequest.diagnostics) {
            setState(() => picker = UiRequest.none);
            return;
          }
          _openFile(item);
        },
        onClose: () => setState(() => picker = UiRequest.none),
      ),
    );
  }

  Widget _hoverCard() {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 64,
      child: Material(
        color: TokyoNight.bgHighlight,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            engine.hoverText,
            style: const TextStyle(color: TokyoNight.fg, fontFamily: TokyoNight.fontFamily),
          ),
        ),
      ),
    );
  }

  Future<void> _showConnectionSheet() async {
    final TextEditingController host = TextEditingController(text: '127.0.0.1');
    final TextEditingController port = TextEditingController(text: '6666');
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: TokyoNight.bgDark,
      builder: (BuildContext context) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Image.asset('assets/images/vimdroid_logo.png', width: 36, height: 36),
                  const SizedBox(width: 8),
                  const Text('vimdroid connection', style: TextStyle(color: TokyoNight.fg, fontSize: 16)),
                ],
              ),
              const SizedBox(height: 8),
              Text(connectionStatus, style: const TextStyle(color: TokyoNight.comment)),
              const SizedBox(height: 12),
              TextField(
                controller: host,
                style: const TextStyle(color: TokyoNight.fg),
                decoration: const InputDecoration(labelText: 'Host'),
              ),
              TextField(
                controller: port,
                style: const TextStyle(color: TokyoNight.fg),
                decoration: const InputDecoration(labelText: 'Port'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      unawaited(_connectRemote(host.text.trim(), int.tryParse(port.text) ?? 6666));
                    },
                    child: const Text('Connect TCP'),
                  ),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      unawaited(_launchLocalNvim());
                    },
                    child: const Text('Launch local nvim'),
                  ),
                  OutlinedButton(
                    key: const Key('use-local-engine'),
                    onPressed: () {
                      usingNvim = false;
                      _remoteQuitPending = false;
                      backendLabel = 'local';
                      connectionStatus = 'Local Vim engine';
                      unawaited(nvim.close());
                      Navigator.pop(context);
                      setState(() {});
                    },
                    child: const Text('Use local engine'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
