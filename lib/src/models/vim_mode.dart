enum VimMode {
  normal,
  insert,
  replace,
  visual,
  visualLine,
  command,
  search,
}

enum CursorShape { block, bar, underline }

extension VimModeX on VimMode {
  String get label {
    switch (this) {
      case VimMode.normal:
        return 'NORMAL';
      case VimMode.insert:
        return 'INSERT';
      case VimMode.replace:
        return 'REPLACE';
      case VimMode.visual:
        return 'VISUAL';
      case VimMode.visualLine:
        return 'V-LINE';
      case VimMode.command:
        return 'COMMAND';
      case VimMode.search:
        return 'SEARCH';
    }
  }

  CursorShape get cursorShape {
    switch (this) {
      case VimMode.insert:
        return CursorShape.bar;
      case VimMode.replace:
        return CursorShape.underline;
      case VimMode.normal:
      case VimMode.visual:
      case VimMode.visualLine:
      case VimMode.command:
      case VimMode.search:
        return CursorShape.block;
    }
  }

  bool get isInsertLike => this == VimMode.insert || this == VimMode.replace;

  bool get isVisual => this == VimMode.visual || this == VimMode.visualLine;
}
