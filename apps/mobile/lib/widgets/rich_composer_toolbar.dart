import 'package:flutter/material.dart';

/// Formatting toolbar for ComposeScreen providing Bold, Italic, Link, and Bullet Points.
class RichComposerToolbar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onContentChanged;

  const RichComposerToolbar({
    super.key,
    required this.controller,
    this.onContentChanged,
  });

  void _wrapSelection(String prefix, String suffix, {String defaultPlaceholder = 'text'}) {
    final text = controller.text;
    final selection = controller.selection;

    if (!selection.isValid || selection.isCollapsed) {
      final insertPos = selection.isValid ? selection.baseOffset : text.length;
      final newText = text.replaceRange(insertPos, insertPos, '$prefix$defaultPlaceholder$suffix');
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: insertPos + prefix.length,
          extentOffset: insertPos + prefix.length + defaultPlaceholder.length,
        ),
      );
    } else {
      final selectedText = selection.textInside(text);
      final newText = text.replaceRange(selection.start, selection.end, '$prefix$selectedText$suffix');
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: selection.start,
          extentOffset: selection.start + prefix.length + selectedText.length + suffix.length,
        ),
      );
    }
    onContentChanged?.call();
  }

  void _insertBulletPoint() {
    final text = controller.text;
    final selection = controller.selection;
    final pos = selection.isValid ? selection.baseOffset : text.length;

    // Insert bullet on new line or at current pos
    final prefix = (pos > 0 && !text.substring(0, pos).endsWith('\n')) ? '\n• ' : '• ';
    final newText = text.replaceRange(pos, pos, prefix);
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: pos + prefix.length),
    );
    onContentChanged?.call();
  }

  Future<void> _showLinkDialog(BuildContext context) async {
    final selection = controller.selection;
    final selectedText = selection.isValid && !selection.isCollapsed
        ? selection.textInside(controller.text)
        : '';

    final urlCtrl = TextEditingController();
    final textCtrl = TextEditingController(text: selectedText);

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Insert Link', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: textCtrl,
              decoration: const InputDecoration(
                labelText: 'Link Text',
                hintText: 'e.g. Project Specs',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Web Address (URL)',
                hintText: 'https://example.com',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF14B8A6),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx, {
                'text': textCtrl.text.trim().isEmpty ? urlCtrl.text.trim() : textCtrl.text.trim(),
                'url': urlCtrl.text.trim(),
              });
            },
            child: const Text('Insert'),
          ),
        ],
      ),
    );

    if (result != null && result['url']!.isNotEmpty) {
      final linkText = result['text']!.isNotEmpty ? result['text']! : result['url']!;
      final linkHtml = '<a href="${result['url']}!">$linkText</a>';
      final text = controller.text;

      if (selection.isValid && !selection.isCollapsed) {
        final newText = text.replaceRange(selection.start, selection.end, linkHtml);
        controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: selection.start + linkHtml.length),
        );
      } else {
        final pos = selection.isValid ? selection.baseOffset : text.length;
        final newText = text.replaceRange(pos, pos, linkHtml);
        controller.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: pos + linkHtml.length),
        );
      }
      onContentChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(
          top: BorderSide(color: Color(0xFFE2E8F0)),
          bottom: BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('format_bold_button'),
            icon: const Icon(Icons.format_bold, size: 20, color: Color(0xFF334155)),
            tooltip: 'Bold',
            visualDensity: VisualDensity.compact,
            onPressed: () => _wrapSelection('<b>', '</b>', defaultPlaceholder: 'bold text'),
          ),
          IconButton(
            key: const Key('format_italic_button'),
            icon: const Icon(Icons.format_italic, size: 20, color: Color(0xFF334155)),
            tooltip: 'Italics',
            visualDensity: VisualDensity.compact,
            onPressed: () => _wrapSelection('<i>', '</i>', defaultPlaceholder: 'italic text'),
          ),
          IconButton(
            key: const Key('format_link_button'),
            icon: const Icon(Icons.link, size: 20, color: Color(0xFF334155)),
            tooltip: 'Insert Link',
            visualDensity: VisualDensity.compact,
            onPressed: () => _showLinkDialog(context),
          ),
          IconButton(
            key: const Key('format_bullet_button'),
            icon: const Icon(Icons.format_list_bulleted, size: 20, color: Color(0xFF334155)),
            tooltip: 'Bullet Points',
            visualDensity: VisualDensity.compact,
            onPressed: _insertBulletPoint,
          ),
          IconButton(
            key: const Key('format_quote_button'),
            icon: const Icon(Icons.format_quote, size: 20, color: Color(0xFF334155)),
            tooltip: 'Quote',
            visualDensity: VisualDensity.compact,
            onPressed: () => _wrapSelection('<blockquote>', '</blockquote>', defaultPlaceholder: 'quote'),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'Rich HTML',
              style: TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
