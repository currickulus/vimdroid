/// True when [keys] is a Vim quit/exit command that can close the editor.
bool isQuitCommand(String keys) {
  String bare = keys.trim();
  if (bare.endsWith('\r') || bare.endsWith('\n')) {
    bare = bare.substring(0, bare.length - 1).trim();
  }
  if (bare.startsWith(':')) {
    bare = bare.substring(1).trim();
  }
  const Set<String> commands = <String>{
    'q',
    'q!',
    'quit',
    'quit!',
    'qa',
    'qa!',
    'qall',
    'qall!',
    'wq',
    'wq!',
    'x',
    'x!',
    'xit',
    'wqa',
    'wqa!',
    'xa',
    'xa!',
    'ZZ',
    'ZQ',
  };
  return commands.contains(bare);
}
