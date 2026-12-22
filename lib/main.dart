import 'package:material_ui/material_ui.dart';

import 'src/theme/tokyonight.dart';
import 'src/ui/editor_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VimdroidApp());
}

class VimdroidApp extends StatelessWidget {
  const VimdroidApp({
    super.key,
    this.enableRuntime = true,
    this.onExit,
  });

  final bool enableRuntime;
  final Future<void> Function()? onExit;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'vimdroid',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: TokyoNight.bg,
        colorScheme: const ColorScheme.dark(
          primary: TokyoNight.blue,
          secondary: TokyoNight.purple,
          surface: TokyoNight.bgDark,
        ),
        fontFamily: TokyoNight.fontFamily,
      ),
      home: EditorScreen(enableRuntime: enableRuntime, onExit: onExit),
    );
  }
}
