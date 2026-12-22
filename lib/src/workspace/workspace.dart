class WorkspaceFile {
  const WorkspaceFile(this.path, this.content);
  final String path;
  final String content;
}

/// Sample project so the local engine can open, grep, and highlight every
/// language from the user's treesitter config before any files are imported.
class SampleWorkspace {
  static const List<WorkspaceFile> files = <WorkspaceFile>[
    WorkspaceFile('README.md', '''
# vimdroid

Neovide-inspired Neovim frontend for Android.

Open-pinch anywhere to raise the decoder ring.
'''),
    WorkspaceFile('src/main.c', '''
#include <stdio.h>

int main(void) {
    printf("hello from vimdroid\\n");
    return 0;
}
'''),
    WorkspaceFile('src/math.cpp', '''
#include <vector>

int sum(const std::vector<int>& values) {
    int total = 0;
    for (int value : values) {
        total += value;
    }
    return total;
}
'''),
    WorkspaceFile('lib/main.dart', '''
void main() {
  const String name = 'vimdroid';
  print('hello \$name');
}
'''),
    WorkspaceFile('src/App.java', '''
public class App {
    public static void main(String[] args) {
        System.out.println("vimdroid");
    }
}
'''),
    WorkspaceFile('scripts/hello.py', '''
def greet(name):
    # sample python buffer
    print(f"hello {name}")

if __name__ == "__main__":
    greet("vimdroid")
'''),
    WorkspaceFile('web/app.js', '''
export function greet(name) {
  console.log("hello " + name);
}
'''),
    WorkspaceFile('web/app.ts', '''
export function greet(name: string): void {
  console.log("hello " + name);
}
'''),
    WorkspaceFile('web/index.html', '''
<!DOCTYPE html>
<html>
  <body>
    <h1>vimdroid</h1>
  </body>
</html>
'''),
    WorkspaceFile('web/style.css', '''
body {
  background: #1a1b26;
  color: #c0caf5;
}
'''),
    WorkspaceFile('nvim/plugin.lua', '''
local M = {}

function M.setup()
  vim.g.mapleader = " "
end

return M
'''),
    WorkspaceFile('scripts/build.sh', '''
#!/usr/bin/env bash
set -euo pipefail
echo "building vimdroid"
'''),
    WorkspaceFile('paper/notes.tex', '''
\\documentclass{article}
\\begin{document}
\\section{Vimdroid}
Notes for the Android frontend.
\\end{document}
'''),
    WorkspaceFile('data/config.json', '''
{
  "name": "vimdroid",
  "theme": "tokyonight"
}
'''),
  ];

  static WorkspaceFile get welcome => files.first;

  static WorkspaceFile? byPath(String path) {
    for (final WorkspaceFile file in files) {
      if (file.path == path) {
        return file;
      }
    }
    return null;
  }

  static List<WorkspaceFile> grep(String query) {
    if (query.isEmpty) {
      return files;
    }
    final String needle = query.toLowerCase();
    return files
        .where(
          (WorkspaceFile f) =>
              f.path.toLowerCase().contains(needle) ||
              f.content.toLowerCase().contains(needle),
        )
        .toList();
  }

  static List<WorkspaceFile> find(String query) {
    if (query.isEmpty) {
      return files;
    }
    final String needle = query.toLowerCase();
    return files
        .where((WorkspaceFile f) => f.path.toLowerCase().contains(needle))
        .toList();
  }
}
