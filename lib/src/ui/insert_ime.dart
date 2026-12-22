import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Hidden editor that owns the Android soft keyboard while Vim is in insert mode.
class InsertIme extends StatefulWidget {
  const InsertIme({
    super.key,
    required this.focusNode,
    required this.active,
    required this.onText,
    required this.onBackspace,
    required this.onEnter,
  });

  final FocusNode focusNode;
  final bool active;
  final ValueChanged<String> onText;
  final VoidCallback onBackspace;
  final VoidCallback onEnter;

  @override
  State<InsertIme> createState() => InsertImeState();
}

class InsertImeState extends State<InsertIme> {
  final TextEditingController _controller = TextEditingController(text: ' ');

  @override
  void didUpdateWidget(covariant InsertIme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.focusNode.requestFocus();
          SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        }
      });
    } else if (!widget.active && oldWidget.active) {
      widget.focusNode.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _reset() {
    _controller.value = const TextEditingValue(
      text: ' ',
      selection: TextSelection.collapsed(offset: 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 1,
      height: 1,
      child: EditableText(
        key: const Key('insert-ime'),
        controller: _controller,
        focusNode: widget.focusNode,
        style: const TextStyle(color: Color(0x00000000), fontSize: 1),
        cursorColor: const Color(0x00000000),
        backgroundCursorColor: const Color(0x00000000),
        keyboardType: TextInputType.multiline,
        maxLines: 1,
        autocorrect: false,
        enableSuggestions: false,
        onChanged: (String value) {
          if (!widget.active) {
            _reset();
            return;
          }
          if (value.isEmpty) {
            widget.onBackspace();
          } else if (value.contains('\n')) {
            widget.onEnter();
            final String extra = value.replaceAll('\n', '').replaceFirst(' ', '');
            if (extra.isNotEmpty) {
              widget.onText(extra);
            }
          } else if (value.length > 1) {
            widget.onText(value.substring(1));
          }
          _reset();
        },
      ),
    );
  }
}
