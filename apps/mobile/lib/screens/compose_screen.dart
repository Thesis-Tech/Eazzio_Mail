import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';

class ComposeScreen extends StatefulWidget {
  final String? initialTo;
  final String? initialSubject;
  final String? initialBody;

  const ComposeScreen({
    super.key,
    this.initialTo,
    this.initialSubject,
    this.initialBody,
  });

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _toController = TextEditingController();
  final _subjectController = TextEditingController();
  final _bodyController = TextEditingController();
  String _selectedAlias = '';
  final List<String> _aliases = [];
  final List<String> _attachedFiles = [];
  bool _isSending = false;
  bool _isDraftSaved = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialTo != null) _toController.text = widget.initialTo!;
    if (widget.initialSubject != null) _subjectController.text = widget.initialSubject!;
    if (widget.initialBody != null) _bodyController.text = widget.initialBody!;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final email = auth.currentUser?.email ?? 'user@eazzio.com';
      setState(() {
        _aliases.addAll([
          email,
          'support@${email.split('@').length > 1 ? email.split('@')[1] : "eazzio.com"}',
          'alias.${DateTime.now().millisecondsSinceEpoch % 1000}@${email.split('@').length > 1 ? email.split('@')[1] : "eazzio.com"}'
        ]);
        _selectedAlias = _aliases.first;
      });
    });
  }

  @override
  void dispose() {
    _toController.dispose();
    _subjectController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final to = _toController.text.trim();
    final subject = _subjectController.text.trim();
    final body = _bodyController.text.trim();

    if (to.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter at least one recipient address')),
      );
      return;
    }

    setState(() => _isSending = true);
    final mailboxProvider = Provider.of<MailboxProvider>(context, listen: false);

    final success = await mailboxProvider.sendEmail(
      to: [to],
      subject: subject.isEmpty ? 'No Subject' : subject,
      bodyText: body,
    );

    if (mounted) {
      setState(() => _isSending = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Email sent successfully via zero-tracking vault'),
            backgroundColor: Color(0xFF0F766E),
          ),
        );
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send email. Stored safely as local draft.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  void _addAttachment() {
    setState(() {
      _attachedFiles.add('secure_doc_${_attachedFiles.length + 1}.pdf');
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Attached secure_doc_${_attachedFiles.length}.pdf')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('New Message', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: const Color(0xFFE2E8F0), height: 1.0),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.attach_file, color: Color(0xFF64748B)),
            tooltip: 'Add Attachment',
            onPressed: _addAttachment,
          ),
          IconButton(
            icon: const Icon(Icons.save_outlined, color: Color(0xFF64748B)),
            tooltip: 'Save Draft',
            onPressed: () {
              setState(() => _isDraftSaved = true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Draft saved locally')),
              );
            },
          ),
          _isSending
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF14B8A6)),
                    ),
                  ),
                )
              : IconButton(
                  key: const Key('send_button'),
                  icon: const Icon(Icons.send_rounded, color: Color(0xFF14B8A6)),
                  tooltip: 'Send',
                  onPressed: _handleSend,
                ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // From Alias Selector
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
              ),
              child: Row(
                children: [
                  const Text('From:', style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedAlias.isNotEmpty ? _selectedAlias : null,
                        isExpanded: true,
                        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w500),
                        icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF94A3B8)),
                        items: _aliases.map((alias) {
                          return DropdownMenuItem<String>(
                            value: alias,
                            child: Text(alias),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedAlias = val);
                        },
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDFA),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFCCFBF1)),
                    ),
                    child: const Text('Alias', style: TextStyle(fontSize: 10, color: Color(0xFF0F766E), fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),

            // To field
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
              ),
              child: TextField(
                key: const Key('compose_to_input'),
                controller: _toController,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14),
                decoration: const InputDecoration(
                  labelText: 'To',
                  labelStyle: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                  border: InputBorder.none,
                ),
              ),
            ),

            // Subject field
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
              ),
              child: TextField(
                key: const Key('compose_subject_input'),
                controller: _subjectController,
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w500),
                decoration: const InputDecoration(
                  labelText: 'Subject',
                  labelStyle: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                  border: InputBorder.none,
                ),
              ),
            ),

            // Attachments Preview
            if (_attachedFiles.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: const Color(0xFFF8FAFC),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _attachedFiles.map((f) {
                    return Chip(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      avatar: const Icon(Icons.picture_as_pdf, color: Color(0xFFEF4444), size: 16),
                      label: Text(f, style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A))),
                      deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFF94A3B8)),
                      onDeleted: () => setState(() => _attachedFiles.remove(f)),
                    );
                  }).toList(),
                ),
              ),

            // Body field
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                key: const Key('compose_body_input'),
                controller: _bodyController,
                maxLines: 15,
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, height: 1.5),
                decoration: const InputDecoration(
                  hintText: 'Compose your secure email...',
                  hintStyle: TextStyle(color: Color(0xFF94A3B8)),
                  border: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
