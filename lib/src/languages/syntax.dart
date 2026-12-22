import 'dart:ui';

import '../theme/tokyonight.dart';
import 'filetype.dart';

enum TokenKind {
  text,
  keyword,
  string,
  comment,
  number,
  typeName,
  functionName,
  operator,
  punctuation,
  preprocessor,
}

class SyntaxToken {
  const SyntaxToken(this.start, this.end, this.kind);
  final int start;
  final int end;
  final TokenKind kind;
}

Color colorForToken(TokenKind kind) {
  switch (kind) {
    case TokenKind.keyword:
      return TokyoNight.purple;
    case TokenKind.string:
      return TokyoNight.green;
    case TokenKind.comment:
      return TokyoNight.comment;
    case TokenKind.number:
      return TokyoNight.orange;
    case TokenKind.typeName:
      return TokyoNight.cyan;
    case TokenKind.functionName:
      return TokyoNight.blue;
    case TokenKind.operator:
      return TokyoNight.cyan;
    case TokenKind.punctuation:
      return TokyoNight.fgDark;
    case TokenKind.preprocessor:
      return TokyoNight.magenta;
    case TokenKind.text:
      return TokyoNight.fg;
  }
}

List<SyntaxToken> highlightLine(
  String line,
  String filetype, {
  bool inBlockComment = false,
}) {
  if (line.isEmpty) {
    return const <SyntaxToken>[];
  }
  if (filetype == 'markdown') {
    return _markdown(line);
  }
  if (filetype == 'json') {
    return _json(line);
  }
  if (filetype == 'html') {
    return _html(line);
  }
  if (filetype == 'latex') {
    return _latex(line);
  }
  return _generic(line, filetype, inBlockComment: inBlockComment);
}

List<Color> colorsForLine(String line, String filetype) {
  final List<Color> colors = List<Color>.filled(line.length, TokyoNight.fg);
  for (final SyntaxToken token in highlightLine(line, filetype)) {
    final Color color = colorForToken(token.kind);
    for (int i = token.start; i < token.end && i < colors.length; i++) {
      colors[i] = color;
    }
  }
  return colors;
}

List<SyntaxToken> _generic(
  String line,
  String filetype, {
  required bool inBlockComment,
}) {
  final List<SyntaxToken> tokens = <SyntaxToken>[];
  final CommentStyle style = commentStyleFor(filetype);
  final Set<String> keywords = keywordsFor(filetype);
  int i = 0;
  if (inBlockComment && style.blockClose != null) {
    final int end = line.indexOf(style.blockClose!);
    if (end < 0) {
      return <SyntaxToken>[SyntaxToken(0, line.length, TokenKind.comment)];
    }
    tokens.add(SyntaxToken(0, end + style.blockClose!.length, TokenKind.comment));
    i = end + style.blockClose!.length;
  }
  if ((filetype == 'c' || filetype == 'cpp') && line.trimLeft().startsWith('#')) {
    final int hash = line.indexOf('#');
    tokens.add(SyntaxToken(hash, line.length, TokenKind.preprocessor));
    return tokens;
  }
  while (i < line.length) {
    if (style.line != null && line.startsWith(style.line!, i)) {
      tokens.add(SyntaxToken(i, line.length, TokenKind.comment));
      break;
    }
    if (style.blockOpen != null && line.startsWith(style.blockOpen!, i)) {
      final int close = style.blockClose == null
          ? -1
          : line.indexOf(style.blockClose!, i + style.blockOpen!.length);
      final int end = close < 0 ? line.length : close + style.blockClose!.length;
      tokens.add(SyntaxToken(i, end, TokenKind.comment));
      i = end;
      continue;
    }
    final String ch = line[i];
    if (ch == '"' || ch == "'" || (ch == '`' && filetype != 'python')) {
      final int end = _scanString(line, i, ch);
      tokens.add(SyntaxToken(i, end, TokenKind.string));
      i = end;
      continue;
    }
    if (_isDigit(ch) || (ch == '.' && i + 1 < line.length && _isDigit(line[i + 1]))) {
      int j = i + 1;
      while (j < line.length && (_isDigit(line[j]) || line[j] == '.' || line[j] == 'x')) {
        j++;
      }
      tokens.add(SyntaxToken(i, j, TokenKind.number));
      i = j;
      continue;
    }
    if (_isIdentStart(ch)) {
      int j = i + 1;
      while (j < line.length && _isIdent(line[j])) {
        j++;
      }
      final String word = line.substring(i, j);
      TokenKind kind = TokenKind.text;
      if (keywords.contains(word)) {
        kind = TokenKind.keyword;
      } else if (j < line.length && line[j] == '(') {
        kind = TokenKind.functionName;
      } else if (word.isNotEmpty && word[0] == word[0].toUpperCase() && _isLetter(word[0])) {
        kind = TokenKind.typeName;
      }
      tokens.add(SyntaxToken(i, j, kind));
      i = j;
      continue;
    }
    if ('=+-*/%<>!&|^~'.contains(ch)) {
      tokens.add(SyntaxToken(i, i + 1, TokenKind.operator));
    } else if ('(){}[];,.:'.contains(ch)) {
      tokens.add(SyntaxToken(i, i + 1, TokenKind.punctuation));
    }
    i++;
  }
  return tokens;
}

List<SyntaxToken> _json(String line) {
  final List<SyntaxToken> tokens = <SyntaxToken>[];
  int i = 0;
  while (i < line.length) {
    final String ch = line[i];
    if (ch == '"') {
      final int end = _scanString(line, i, '"');
      int k = end;
      while (k < line.length && line[k] == ' ') {
        k++;
      }
      final TokenKind kind =
          k < line.length && line[k] == ':' ? TokenKind.keyword : TokenKind.string;
      tokens.add(SyntaxToken(i, end, kind));
      i = end;
      continue;
    }
    if (_isDigit(ch) || ch == '-') {
      int j = i + 1;
      while (j < line.length && (_isDigit(line[j]) || line[j] == '.')) {
        j++;
      }
      tokens.add(SyntaxToken(i, j, TokenKind.number));
      i = j;
      continue;
    }
    if (line.startsWith('true', i) || line.startsWith('null', i)) {
      tokens.add(SyntaxToken(i, i + 4, TokenKind.keyword));
      i += 4;
      continue;
    }
    if (line.startsWith('false', i)) {
      tokens.add(SyntaxToken(i, i + 5, TokenKind.keyword));
      i += 5;
      continue;
    }
    i++;
  }
  return tokens;
}

List<SyntaxToken> _html(String line) {
  final List<SyntaxToken> tokens = <SyntaxToken>[];
  int i = 0;
  while (i < line.length) {
    if (line.startsWith('<!--', i)) {
      final int close = line.indexOf('-->', i + 4);
      final int end = close < 0 ? line.length : close + 3;
      tokens.add(SyntaxToken(i, end, TokenKind.comment));
      i = end;
      continue;
    }
    if (line[i] == '<') {
      final int close = line.indexOf('>', i + 1);
      final int end = close < 0 ? line.length : close + 1;
      tokens.add(SyntaxToken(i, end, TokenKind.keyword));
      i = end;
      continue;
    }
    i++;
  }
  return tokens;
}

List<SyntaxToken> _latex(String line) {
  final List<SyntaxToken> tokens = <SyntaxToken>[];
  final int comment = line.indexOf('%');
  final int limit = comment < 0 ? line.length : comment;
  int i = 0;
  while (i < limit) {
    if (line[i] == '\\') {
      int j = i + 1;
      while (j < limit && _isLetter(line[j])) {
        j++;
      }
      tokens.add(SyntaxToken(i, j == i + 1 ? i + 1 : j, TokenKind.keyword));
      i = j == i + 1 ? i + 1 : j;
      continue;
    }
    i++;
  }
  if (comment >= 0) {
    tokens.add(SyntaxToken(comment, line.length, TokenKind.comment));
  }
  return tokens;
}

List<SyntaxToken> _markdown(String line) {
  if (line.startsWith('#')) {
    return <SyntaxToken>[SyntaxToken(0, line.length, TokenKind.keyword)];
  }
  if (line.trimLeft().startsWith('```')) {
    return <SyntaxToken>[SyntaxToken(0, line.length, TokenKind.comment)];
  }
  if (line.trimLeft().startsWith('- ') || line.trimLeft().startsWith('* ')) {
    return <SyntaxToken>[SyntaxToken(0, line.length, TokenKind.operator)];
  }
  return _generic(line, 'markdown', inBlockComment: false);
}

int _scanString(String line, int start, String quote) {
  int i = start + 1;
  while (i < line.length) {
    if (line[i] == '\\') {
      i += 2;
      continue;
    }
    if (line[i] == quote) {
      return i + 1;
    }
    i++;
  }
  return line.length;
}

bool _isDigit(String ch) => ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
bool _isLetter(String ch) {
  final int c = ch.codeUnitAt(0);
  return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
}

bool _isIdentStart(String ch) => _isLetter(ch) || ch == '_';
bool _isIdent(String ch) => _isIdentStart(ch) || _isDigit(ch);
