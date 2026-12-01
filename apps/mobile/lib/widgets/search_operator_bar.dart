import 'package:flutter/material.dart';
import '../services/search_query_parser.dart';

class SearchOperatorBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback? onSearchSubmitted;
  final bool showSuggestions;

  const SearchOperatorBar({
    super.key,
    required this.controller,
    required this.onQueryChanged,
    this.onSearchSubmitted,
    this.showSuggestions = true,
  });

  static const List<({String label, String operator, IconData icon})> _chips = [
    (label: 'Has Attachment', operator: 'has:attachment', icon: Icons.attach_file),
    (label: 'Unread', operator: 'is:unread', icon: Icons.mark_email_unread_outlined),
    (label: 'Starred', operator: 'is:starred', icon: Icons.star_outline_rounded),
    (label: 'From...', operator: 'from:', icon: Icons.person_outline),
    (label: 'After...', operator: 'after:', icon: Icons.calendar_today_outlined),
  ];

  bool _isChipActive(String op, String currentQuery) {
    if (op.endsWith(':')) {
      return currentQuery.toLowerCase().contains(op.toLowerCase());
    }
    return currentQuery.toLowerCase().contains(op.toLowerCase());
  }

  void _toggleChip(BuildContext context, String op) {
    final currentText = controller.text;
    final isActive = _isChipActive(op, currentText);

    if (isActive) {
      // Remove the operator from query
      String newText;
      if (op.endsWith(':')) {
        final regex = RegExp('$op(?:\\S+|"[^"]+")', caseSensitive: false);
        newText = currentText.replaceAll(regex, '').replaceAll(RegExp(r'\s+'), ' ').trim();
      } else {
        newText = currentText.replaceAll(RegExp(op, caseSensitive: false), '').replaceAll(RegExp(r'\s+'), ' ').trim();
      }
      controller.text = newText;
      controller.selection = TextSelection.fromPosition(TextPosition(offset: newText.length));
      onQueryChanged(newText);
    } else {
      // Add operator
      if (op == 'after:') {
        final now = DateTime.now();
        final defaultDate = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
        final newText = currentText.isEmpty ? 'after:$defaultDate ' : '$currentText after:$defaultDate ';
        controller.text = newText;
        controller.selection = TextSelection.fromPosition(TextPosition(offset: newText.length));
        onQueryChanged(newText);
      } else {
        final newText = currentText.isEmpty ? '$op ' : '$currentText $op ';
        controller.text = newText;
        final cursorOffset = op.endsWith(':') ? newText.length - 1 : newText.length;
        controller.selection = TextSelection.fromPosition(TextPosition(offset: cursorOffset));
        onQueryChanged(newText);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentQuery = controller.text;
    final suggestions = showSuggestions ? SearchQueryParser.getOperatorSuggestions(currentQuery) : <String>[];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quick Operator Filter Chips
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _chips.map((item) {
                final active = _isChipActive(item.operator, currentQuery);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    avatar: Icon(
                      item.icon,
                      size: 14,
                      color: active ? Colors.white : const Color(0xFF64748B),
                    ),
                    label: Text(item.label),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                      color: active ? Colors.white : const Color(0xFF334155),
                    ),
                    selected: active,
                    selectedColor: const Color(0xFF00BFA5),
                    backgroundColor: const Color(0xFFF1F5F9),
                    checkmarkColor: Colors.white,
                    showCheckmark: active && !item.operator.endsWith(':'),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: active ? const Color(0xFF00BFA5) : const Color(0xFFE2E8F0),
                        width: 1,
                      ),
                    ),
                    onSelected: (_) => _toggleChip(context, item.operator),
                  ),
                );
              }).toList(),
            ),
          ),
        ),

        // Operator Suggestions Dropdown List (if active)
        if (showSuggestions && currentQuery.isNotEmpty && suggestions.isNotEmpty)
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: suggestions.take(4).map((sugg) {
                return ActionChip(
                  avatar: const Icon(Icons.flash_on, size: 13, color: Color(0xFF00BFA5)),
                  label: Text(sugg),
                  labelStyle: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFCBD5E1), width: 0.8),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                  onPressed: () {
                    // Replace active word or append suggestion
                    final parts = currentQuery.split(' ');
                    if (parts.isNotEmpty) {
                      parts.removeLast();
                    }
                    parts.add(sugg.endsWith(':') ? sugg : '$sugg ');
                    final updated = parts.join(' ').trimLeft();
                    controller.text = updated;
                    controller.selection = TextSelection.fromPosition(TextPosition(offset: updated.length));
                    onQueryChanged(updated);
                  },
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}
