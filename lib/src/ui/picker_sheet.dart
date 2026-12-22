import 'package:material_ui/material_ui.dart';

import '../theme/tokyonight.dart';
import '../workspace/workspace.dart';

class PickerSheet extends StatefulWidget {
  const PickerSheet({
    super.key,
    required this.title,
    required this.items,
    required this.onSelected,
    this.onClose,
  });

  final String title;
  final List<String> items;
  final ValueChanged<String> onSelected;
  final VoidCallback? onClose;

  @override
  State<PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<PickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final List<String> filtered = widget.items
        .where((String item) => item.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Material(
      color: TokyoNight.bgDark,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(widget.title, style: const TextStyle(color: TokyoNight.blue, fontSize: 16)),
                  ),
                  if (widget.onClose != null)
                    TextButton(
                      key: const Key('picker-close'),
                      onPressed: widget.onClose,
                      child: const Text('Close', style: TextStyle(color: TokyoNight.fg)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                autofocus: true,
                style: const TextStyle(color: TokyoNight.fg, fontFamily: TokyoNight.fontFamily),
                decoration: const InputDecoration(
                  hintText: 'fuzzy filter',
                  hintStyle: TextStyle(color: TokyoNight.comment),
                ),
                onChanged: (String value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (BuildContext context, int index) {
                  final String item = filtered[index];
                  return ListTile(
                    title: Text(
                      item,
                      style: const TextStyle(
                        color: TokyoNight.fg,
                        fontFamily: TokyoNight.fontFamily,
                      ),
                    ),
                    onTap: () => widget.onSelected(item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

List<String> helpLines() {
  return <String>[
    '<leader>ff  find files',
    '<leader>fg  live grep',
    '<leader>fb  buffers',
    '<leader>fh  help',
    '<leader>y   yank clipboard',
    '<leader>Y   yank line',
    '<leader>p   paste keep register',
    '<leader>rn  rename',
    '<leader>ca  code action',
    '<leader>f   format',
    '<leader>ll  VimTeX compile',
    'gd / gr / K  definition, references, hover',
    'gc / gcc    comment',
    'open pinch  decoder ring',
  ];
}

List<String> workspacePaths() =>
    SampleWorkspace.files.map((WorkspaceFile f) => f.path).toList();
