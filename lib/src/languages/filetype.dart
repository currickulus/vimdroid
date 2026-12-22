String detectFiletype(String? path, {String fallback = 'text'}) {
  if (path == null || path.isEmpty) {
    return fallback;
  }
  final String name = path.split('/').last.toLowerCase();
  if (name == 'makefile' || name == 'gnumakefile') {
    return 'make';
  }
  final int dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) {
    if (name == 'bash' || name == 'bashrc' || name == 'zshrc') {
      return 'bash';
    }
    return fallback;
  }
  switch (name.substring(dot + 1)) {
    case 'c':
    case 'h':
      return 'c';
    case 'cc':
    case 'cpp':
    case 'cxx':
    case 'hpp':
    case 'hh':
    case 'hxx':
      return 'cpp';
    case 'dart':
      return 'dart';
    case 'java':
      return 'java';
    case 'py':
    case 'pyw':
      return 'python';
    case 'js':
    case 'mjs':
    case 'cjs':
    case 'jsx':
      return 'javascript';
    case 'ts':
    case 'tsx':
      return 'typescript';
    case 'html':
    case 'htm':
      return 'html';
    case 'css':
    case 'scss':
      return 'css';
    case 'lua':
      return 'lua';
    case 'sh':
    case 'bash':
    case 'zsh':
      return 'bash';
    case 'tex':
    case 'latex':
    case 'sty':
    case 'cls':
      return 'latex';
    case 'json':
      return 'json';
    case 'md':
    case 'markdown':
      return 'markdown';
    default:
      return fallback;
  }
}

class CommentStyle {
  const CommentStyle({this.line, this.blockOpen, this.blockClose});

  final String? line;
  final String? blockOpen;
  final String? blockClose;
}

CommentStyle commentStyleFor(String filetype) {
  switch (filetype) {
    case 'python':
    case 'bash':
      return const CommentStyle(line: '#');
    case 'lua':
    case 'latex':
      return CommentStyle(
        line: filetype == 'lua' ? '--' : '%',
        blockOpen: filetype == 'lua' ? '--[[' : null,
        blockClose: filetype == 'lua' ? ']]' : null,
      );
    case 'html':
      return const CommentStyle(blockOpen: '<!--', blockClose: '-->');
    case 'css':
      return const CommentStyle(blockOpen: '/*', blockClose: '*/');
    case 'json':
      return const CommentStyle();
    case 'vim':
      return const CommentStyle(line: '"');
    default:
      return const CommentStyle(
        line: '//',
        blockOpen: '/*',
        blockClose: '*/',
      );
  }
}

Set<String> keywordsFor(String filetype) {
  switch (filetype) {
    case 'c':
      return <String>{
        'auto', 'break', 'case', 'char', 'const', 'continue', 'default', 'do',
        'double', 'else', 'enum', 'extern', 'float', 'for', 'goto', 'if',
        'inline', 'int', 'long', 'register', 'return', 'short', 'signed',
        'sizeof', 'static', 'struct', 'switch', 'typedef', 'union', 'unsigned',
        'void', 'volatile', 'while', 'include', 'define', 'ifdef', 'ifndef',
        'endif', 'pragma',
      };
    case 'cpp':
      return <String>{
        ...keywordsFor('c'),
        'class', 'namespace', 'template', 'typename', 'public', 'private',
        'protected', 'virtual', 'override', 'new', 'delete', 'this', 'using',
        'try', 'catch', 'throw', 'nullptr', 'bool', 'true', 'false', 'constexpr',
      };
    case 'dart':
      return <String>{
        'abstract', 'as', 'assert', 'async', 'await', 'break', 'case', 'catch',
        'class', 'const', 'continue', 'default', 'do', 'else', 'enum', 'export',
        'extends', 'extension', 'external', 'factory', 'false', 'final',
        'finally', 'for', 'if', 'implements', 'import', 'in', 'is', 'late',
        'library', 'mixin', 'new', 'null', 'on', 'operator', 'part', 'required',
        'rethrow', 'return', 'static', 'super', 'switch', 'this', 'throw',
        'true', 'try', 'typedef', 'var', 'void', 'while', 'with', 'yield',
      };
    case 'java':
      return <String>{
        'abstract', 'assert', 'boolean', 'break', 'byte', 'case', 'catch',
        'char', 'class', 'const', 'continue', 'default', 'do', 'double', 'else',
        'enum', 'extends', 'final', 'finally', 'float', 'for', 'if', 'implements',
        'import', 'instanceof', 'int', 'interface', 'long', 'native', 'new',
        'package', 'private', 'protected', 'public', 'return', 'short', 'static',
        'strictfp', 'super', 'switch', 'synchronized', 'this', 'throw', 'throws',
        'transient', 'try', 'void', 'volatile', 'while', 'true', 'false', 'null',
      };
    case 'python':
      return <String>{
        'and', 'as', 'assert', 'async', 'await', 'break', 'class', 'continue',
        'def', 'del', 'elif', 'else', 'except', 'False', 'finally', 'for',
        'from', 'global', 'if', 'import', 'in', 'is', 'lambda', 'None',
        'nonlocal', 'not', 'or', 'pass', 'raise', 'return', 'True', 'try',
        'while', 'with', 'yield',
      };
    case 'javascript':
    case 'typescript':
      return <String>{
        'async', 'await', 'break', 'case', 'catch', 'class', 'const', 'continue',
        'debugger', 'default', 'delete', 'do', 'else', 'export', 'extends',
        'false', 'finally', 'for', 'function', 'if', 'import', 'in', 'instanceof',
        'let', 'new', 'null', 'return', 'static', 'super', 'switch', 'this',
        'throw', 'true', 'try', 'typeof', 'var', 'void', 'while', 'with', 'yield',
        'interface', 'type', 'implements', 'enum', 'public', 'private',
        'protected', 'readonly', 'from', 'of',
      };
    case 'lua':
      return <String>{
        'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for',
        'function', 'goto', 'if', 'in', 'local', 'nil', 'not', 'or', 'repeat',
        'return', 'then', 'true', 'until', 'while',
      };
    case 'bash':
      return <String>{
        'if', 'then', 'else', 'elif', 'fi', 'for', 'while', 'do', 'done', 'case',
        'esac', 'function', 'in', 'select', 'until', 'time', 'coproc',
      };
    case 'latex':
      return <String>{
        'documentclass', 'usepackage', 'begin', 'end', 'section', 'subsection',
        'chapter', 'textbf', 'textit', 'emph', 'item', 'label', 'ref', 'cite',
        'includegraphics', 'title', 'author', 'maketitle',
      };
    case 'css':
      return <String>{
        'important', 'media', 'import', 'keyframes', 'from', 'to',
      };
    default:
      return <String>{};
  }
}

Map<String, String> snippetsFor(String filetype) {
  switch (filetype) {
    case 'python':
      return <String, String>{
        'def': 'def name():\n    ',
        'class': 'class Name:\n    ',
        'main': 'if __name__ == "__main__":\n    ',
      };
    case 'dart':
      return <String, String>{
        'main': 'void main() {\n    \n}',
        'stless': 'class Name extends StatelessWidget {\n    \n}',
      };
    case 'c':
    case 'cpp':
      return <String, String>{
        'main': 'int main(void) {\n    return 0;\n}',
        'for': 'for (int i = 0; i < n; i++) {\n    \n}',
      };
    case 'java':
      return <String, String>{
        'main': 'public static void main(String[] args) {\n    \n}',
        'class': 'public class Name {\n    \n}',
      };
    case 'javascript':
    case 'typescript':
      return <String, String>{
        'fn': 'function name() {\n    \n}',
        'log': 'console.log();',
      };
    case 'latex':
      return <String, String>{
        'beg': '\\begin{}\n    \n\\end{}',
        'sec': '\\section{}',
      };
    case 'lua':
      return <String, String>{
        'fn': 'function name()\n    \nend',
        'for': 'for i = 1, n do\n    \nend',
      };
    default:
      return <String, String>{};
  }
}
