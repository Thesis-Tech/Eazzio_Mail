import 'package:flutter/material.dart';

/// Recipient Chip Input with email validation, tokenization on comma/enter,
/// and chip removal.
class RecipientChipInput extends StatefulWidget {
  final String label;
  final List<String> recipients;
  final ValueChanged<List<String>> onChanged;
  final Widget? trailing;
  final String hintText;
  final Key? inputKey;

  const RecipientChipInput({
    super.key,
    required this.label,
    required this.recipients,
    required this.onChanged,
    this.trailing,
    this.hintText = 'Add email...',
    this.inputKey,
  });

  /// Standard email regex validator
  static bool isValidEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return false;
    final regex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return regex.hasMatch(trimmed);
  }

  @override
  State<RecipientChipInput> createState() => RecipientChipInputState();
}

class RecipientChipInputState extends State<RecipientChipInput> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _errorMessage;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Commits any pending typed email text into a recipient chip.
  /// Returns true if empty or valid (and committed), false if invalid.
  bool commitPending() {
    return _addRecipient(_controller.text);
  }

  bool _addRecipient(String rawText) {
    final text = rawText.trim().replaceAll(',', '').replaceAll(';', '');
    if (text.isEmpty) {
      _controller.clear();
      if (_errorMessage != null) {
        setState(() => _errorMessage = null);
      }
      return true;
    }

    if (!RecipientChipInput.isValidEmail(text)) {
      setState(() {
        _errorMessage = 'Invalid email address "$text"';
      });
      return false;
    }

    if (!widget.recipients.contains(text)) {
      final updated = List<String>.from(widget.recipients)..add(text);
      widget.onChanged(updated);
    }

    _controller.clear();
    setState(() {
      _errorMessage = null;
    });
    return true;
  }

  void _removeRecipient(String email) {
    final updated = List<String>.from(widget.recipients)..remove(email);
    widget.onChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ...widget.recipients.map((email) {
                      return Chip(
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        backgroundColor: const Color(0xFFF0FDFA),
                        side: const BorderSide(color: Color(0xFFCCFBF1)),
                        avatar: CircleAvatar(
                          backgroundColor: const Color(0xFF14B8A6),
                          radius: 10,
                          child: Text(
                            email.isNotEmpty ? email[0].toUpperCase() : '?',
                            style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                        label: Text(
                          email,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF0F766E), fontWeight: FontWeight.w500),
                        ),
                        deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFF0F766E)),
                        onDeleted: () => _removeRecipient(email),
                      );
                    }),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 120, maxWidth: 220),
                      child: TextField(
                        key: widget.inputKey,
                        controller: _controller,
                        focusNode: _focusNode,
                        keyboardType: TextInputType.emailAddress,
                        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                        decoration: InputDecoration(
                          hintText: widget.recipients.isEmpty ? widget.hintText : '',
                          hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onChanged: (val) {
                          if (val.contains(',') ||
                              val.contains(';') ||
                              (val.endsWith(' ') && val.trim().contains('@'))) {
                            _addRecipient(val);
                          } else if (_errorMessage != null) {
                            setState(() => _errorMessage = null);
                          }
                        },
                        onSubmitted: (val) => _addRecipient(val),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
        ),
        if (_errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(left: 64, top: 4, bottom: 4),
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
            ),
          ),
      ],
    );
  }
}
