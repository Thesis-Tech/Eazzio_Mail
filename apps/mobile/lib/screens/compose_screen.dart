import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/attachment_item.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import '../services/attachment_service.dart';
import '../widgets/recipient_chip_input.dart';
import '../widgets/rich_composer_toolbar.dart';

class ComposeScreen extends StatefulWidget {
  final String? initialDraftId;
  final String? initialTo;
  final List<String>? initialToList;
  final List<String>? initialCc;
  final List<String>? initialBcc;
  final String? initialSubject;
  final String? initialBody;
  final List<AttachmentItem>? initialAttachments;
  final AttachmentService? attachmentService;

  const ComposeScreen({
    super.key,
    this.initialDraftId,
    this.initialTo,
    this.initialToList,
    this.initialCc,
    this.initialBcc,
    this.initialSubject,
    this.initialBody,
    this.initialAttachments,
    this.attachmentService,
  });

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  late final AttachmentService _attachmentService;
  late final String _draftId;

  final GlobalKey<RecipientChipInputState> _toKey = GlobalKey<RecipientChipInputState>();
  final GlobalKey<RecipientChipInputState> _ccKey = GlobalKey<RecipientChipInputState>();
  final GlobalKey<RecipientChipInputState> _bccKey = GlobalKey<RecipientChipInputState>();

  List<String> _toRecipients = [];
  List<String> _ccRecipients = [];
  List<String> _bccRecipients = [];
  bool _isCcBccExpanded = false;

  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();

  String _selectedAlias = '';
  final List<String> _aliases = [];
  final List<AttachmentItem> _attachments = [];

  bool _isSending = false;
  bool _isEmailSent = false;
  Timer? _autosaveTimer;
  String _draftStatus = '';

  @override
  void initState() {
    super.initState();
    _attachmentService = widget.attachmentService ?? AttachmentService();
    _draftId = widget.initialDraftId ?? 'draft_${DateTime.now().millisecondsSinceEpoch}';

    if (widget.initialToList != null && widget.initialToList!.isNotEmpty) {
      _toRecipients = List<String>.from(widget.initialToList!);
    } else if (widget.initialTo != null && widget.initialTo!.trim().isNotEmpty) {
      _toRecipients = [widget.initialTo!.trim()];
    }
    if (widget.initialCc != null && widget.initialCc!.isNotEmpty) {
      _ccRecipients = List<String>.from(widget.initialCc!);
      _isCcBccExpanded = true;
    }
    if (widget.initialBcc != null && widget.initialBcc!.isNotEmpty) {
      _bccRecipients = List<String>.from(widget.initialBcc!);
      _isCcBccExpanded = true;
    }
    if (widget.initialSubject != null) _subjectController.text = widget.initialSubject!;
    if (widget.initialBody != null) _bodyController.text = widget.initialBody!;
    if (widget.initialAttachments != null && widget.initialAttachments!.isNotEmpty) {
      _attachments.addAll(widget.initialAttachments!);
    }

    _subjectController.addListener(_onFieldChanged);
    _bodyController.addListener(_onFieldChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final mailbox = Provider.of<MailboxProvider>(context, listen: false);
      final email = auth.currentUser?.email ?? 'user@eazzio.com';
      final domain = email.split('@').length > 1 ? email.split('@')[1] : 'eazzio.com';

      setState(() {
        _aliases.addAll([
          email,
          'support@$domain',
          'alias.${DateTime.now().millisecondsSinceEpoch % 1000}@$domain',
        ]);
        _selectedAlias = _aliases.first;
      });

      if (widget.initialDraftId != null) {
        final meta = await mailbox.getDraftMetadata(widget.initialDraftId!);
        if (!mounted || meta == null) return;

        final restoredTo = (meta['to'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
        final restoredCc = (meta['cc'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
        final restoredBcc = (meta['bcc'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
        final restoredBody = meta['bodyText']?.toString();
        final restoredSubject = meta['subject']?.toString();
        final rawAttItems = meta['attachmentItems'] as List<dynamic>?;
        final rawAttNames = meta['attachments'] as List<dynamic>?;

        setState(() {
          if (_toRecipients.isEmpty && restoredTo.isNotEmpty) {
            _toRecipients = restoredTo;
          }
          if (_ccRecipients.isEmpty && restoredCc.isNotEmpty) {
            _ccRecipients = restoredCc;
            _isCcBccExpanded = true;
          }
          if (_bccRecipients.isEmpty && restoredBcc.isNotEmpty) {
            _bccRecipients = restoredBcc;
            _isCcBccExpanded = true;
          }
          if (_subjectController.text.isEmpty && restoredSubject != null && restoredSubject.isNotEmpty) {
            _subjectController.text = restoredSubject;
          }
          if (_bodyController.text.isEmpty && restoredBody != null && restoredBody.isNotEmpty) {
            _bodyController.text = restoredBody;
          }
          if (_attachments.isEmpty) {
            if (rawAttItems != null && rawAttItems.isNotEmpty) {
              _attachments.addAll(
                rawAttItems
                    .whereType<Map<String, dynamic>>()
                    .map(AttachmentItem.fromJson),
              );
            } else if (rawAttNames != null && rawAttNames.isNotEmpty) {
              for (final name in rawAttNames) {
                _attachments.add(
                  AttachmentItem(
                    id: 'restored_${name.toString()}',
                    name: name.toString(),
                    sizeBytes: 0,
                  ),
                );
              }
            }
          }
        });
      } else if (widget.initialBody == null &&
          _bodyController.text.isEmpty &&
          mailbox.signatureEnabled &&
          mailbox.emailSignature.trim().isNotEmpty) {
        final sigText = '\n\n-- \n${mailbox.emailSignature.trim()}';
        _bodyController.value = TextEditingValue(
          text: sigText,
          selection: const TextSelection.collapsed(offset: 0),
        );
      }
    });
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    _subjectController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    _scheduleAutosave();
  }

  /// 5-second debounced background draft auto-saving
  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(seconds: 5), () {
      _executeAutosave();
    });
  }

  Future<void> _executeAutosave() async {
    if (_isSending || _isEmailSent) return;

    _toKey.currentState?.commitPending();
    _ccKey.currentState?.commitPending();
    _bccKey.currentState?.commitPending();

    final subject = _subjectController.text.trim();
    final body = _bodyController.text.trim();

    final mailboxProvider = Provider.of<MailboxProvider>(context, listen: false);
    final signatureOnly = mailboxProvider.signatureEnabled &&
        mailboxProvider.emailSignature.trim().isNotEmpty &&
        body == '-- \n${mailboxProvider.emailSignature.trim()}';

    if (_toRecipients.isEmpty &&
        _ccRecipients.isEmpty &&
        _bccRecipients.isEmpty &&
        subject.isEmpty &&
        (body.isEmpty || signatureOnly) &&
        _attachments.isEmpty) {
      return;
    }

    if (mounted) {
      setState(() => _draftStatus = 'Saving...');
    }

    await mailboxProvider.saveDraft(
      draftId: _draftId,
      to: _toRecipients,
      cc: _ccRecipients,
      bcc: _bccRecipients,
      subject: subject,
      bodyText: body,
      bodyHtml: _convertBodyToHtml(body),
      attachments: _attachments.map((a) => a.name).toList(),
      attachmentItems: List<AttachmentItem>.from(_attachments),
    );

    if (mounted) {
      final now = DateTime.now();
      final minuteStr = now.minute.toString().padLeft(2, '0');
      setState(() {
        _draftStatus = 'Saved at ${now.hour}:$minuteStr';
      });
    }
  }

  String _convertBodyToHtml(String raw) {
    if (raw.isEmpty) return '';
    if (raw.contains('<p>') || raw.contains('<b>') || raw.contains('<i>') || raw.contains('<a')) {
      return raw.replaceAll('\n', '<br/>');
    }
    final paragraphs = raw.split('\n\n');
    return paragraphs.map((p) => '<p>${p.replaceAll('\n', '<br/>')}</p>').join();
  }

  Future<void> _handleSend() async {
    final toValid = _toKey.currentState?.commitPending() ?? true;
    final ccValid = _ccKey.currentState?.commitPending() ?? true;
    final bccValid = _bccKey.currentState?.commitPending() ?? true;

    if (!toValid || !ccValid || !bccValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid recipient email address'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    final subject = _subjectController.text.trim();
    final body = _bodyController.text.trim();

    if (_toRecipients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter at least one recipient address')),
      );
      return;
    }

    setState(() => _isSending = true);
    final mailboxProvider = Provider.of<MailboxProvider>(context, listen: false);

    final success = await mailboxProvider.sendEmail(
      to: _toRecipients,
      cc: _ccRecipients,
      bcc: _bccRecipients,
      subject: subject.isEmpty ? 'No Subject' : subject,
      bodyText: body,
      bodyHtml: _convertBodyToHtml(body),
      attachments: _attachments.map((a) => a.name).toList(),
      draftIdToRemove: _draftId,
    );

    if (mounted) {
      setState(() => _isSending = false);
      if (success) {
        _isEmailSent = true;
        _autosaveTimer?.cancel();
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

  /// Attachment Picker modal
  void _showAttachmentOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.attach_file, color: Color(0xFF0F766E)),
                title: const Text('Attach Files (PDF, Docs, Archives)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickFiles();
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: Color(0xFF0F766E)),
                title: const Text('Photo Gallery'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF0F766E)),
                title: const Text('Take Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickFiles() async {
    final picked = await _attachmentService.pickFiles(allowMultiple: true);
    if (picked.isNotEmpty) {
      for (final item in picked) {
        _addAndUploadAttachment(item);
      }
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final item = await _attachmentService.pickImage(source: source);
    if (item != null) {
      _addAndUploadAttachment(item);
    }
  }

  void _addAndUploadAttachment(AttachmentItem item) {
    final uploadItem = item.copyWith(isUploading: true, uploadProgress: 0.0);
    setState(() {
      _attachments.add(uploadItem);
    });
    _scheduleAutosave();

    _attachmentService.uploadStream(uploadItem).listen((progress) {
      if (mounted) {
        final idx = _attachments.indexWhere((a) => a.id == uploadItem.id);
        if (idx != -1) {
          setState(() {
            _attachments[idx].uploadProgress = progress;
            if (progress >= 1.0) {
              _attachments[idx].isUploading = false;
            }
          });
        }
      }
    });
  }

  void _removeAttachment(String id) {
    setState(() {
      _attachments.removeWhere((a) => a.id == id);
    });
    _scheduleAutosave();
  }

  int get _totalAttachmentSize => _attachments.fold<int>(0, (sum, a) => sum + a.sizeBytes);

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_isEmailSent) {
          _executeAutosave();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('New Message', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              if (_draftStatus.isNotEmpty)
                Text(
                  _draftStatus,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF0F766E), fontWeight: FontWeight.normal),
                ),
            ],
          ),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0F172A),
          elevation: 0,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1.0),
            child: Container(color: const Color(0xFFE2E8F0), height: 1.0),
          ),
          actions: [
            IconButton(
              key: const Key('attach_file_button'),
              icon: const Icon(Icons.attach_file, color: Color(0xFF64748B)),
              tooltip: 'Attach Files or Photos',
              onPressed: _showAttachmentOptions,
            ),
            IconButton(
              key: const Key('save_draft_button'),
              icon: const Icon(Icons.save_outlined, color: Color(0xFF64748B)),
              tooltip: 'Save Draft Now',
              onPressed: () {
                _executeAutosave();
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
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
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
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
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
                            child: const Text(
                              'Alias',
                              style: TextStyle(fontSize: 10, color: Color(0xFF0F766E), fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // To Chip Input with Expandable Cc/Bcc Toggle
                    RecipientChipInput(
                      key: _toKey,
                      label: 'To',
                      inputKey: const Key('compose_to_input'),
                      recipients: _toRecipients,
                      hintText: 'Recipient email address...',
                      onChanged: (updated) {
                        setState(() => _toRecipients = updated);
                        _scheduleAutosave();
                      },
                      trailing: TextButton.icon(
                        key: const Key('toggle_cc_bcc_button'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        icon: Icon(
                          _isCcBccExpanded ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                          color: const Color(0xFF64748B),
                        ),
                        label: Text(
                          _isCcBccExpanded ? 'Hide' : 'Cc/Bcc',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                        ),
                        onPressed: () {
                          setState(() => _isCcBccExpanded = !_isCcBccExpanded);
                        },
                      ),
                    ),

                    // Expandable Cc & Bcc Chip Inputs
                    if (_isCcBccExpanded) ...[
                      RecipientChipInput(
                        key: _ccKey,
                        label: 'Cc',
                        inputKey: const Key('compose_cc_input'),
                        recipients: _ccRecipients,
                        hintText: 'Cc recipient email...',
                        onChanged: (updated) {
                          setState(() => _ccRecipients = updated);
                          _scheduleAutosave();
                        },
                      ),
                      RecipientChipInput(
                        key: _bccKey,
                        label: 'Bcc',
                        inputKey: const Key('compose_bcc_input'),
                        recipients: _bccRecipients,
                        hintText: 'Bcc recipient email...',
                        onChanged: (updated) {
                          setState(() => _bccRecipients = updated);
                          _scheduleAutosave();
                        },
                      ),
                    ],

                    // Subject Field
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

                    // Attachments List
                    if (_attachments.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        color: const Color(0xFFF8FAFC),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Attachments (${_attachments.length} • ${_formatSize(_totalAttachmentSize)})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const Spacer(),
                                InkWell(
                                  onTap: _showAttachmentOptions,
                                  child: const Text(
                                    '+ Add More',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F766E),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _attachments.map((item) {
                                return Container(
                                  key: Key('attachment_item_${item.name}'),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(item.icon, size: 16, color: item.iconColor),
                                          const SizedBox(width: 6),
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(maxWidth: 130),
                                            child: Text(
                                              item.name,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF0F172A),
                                                fontWeight: FontWeight.w500,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            item.formattedSize,
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                                          ),
                                          const SizedBox(width: 4),
                                          InkWell(
                                            onTap: () => _removeAttachment(item.id),
                                            child: const Icon(Icons.close, size: 14, color: Color(0xFF94A3B8)),
                                          ),
                                        ],
                                      ),
                                      if (item.isUploading) ...[
                                        const SizedBox(height: 4),
                                        SizedBox(
                                          width: 160,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(2),
                                            child: LinearProgressIndicator(
                                              value: item.uploadProgress > 0 ? item.uploadProgress : null,
                                              minHeight: 2,
                                              backgroundColor: const Color(0xFFE2E8F0),
                                              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF14B8A6)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),

                    // Body Field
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
            ),

            // Rich Text Formatting Toolbar pinned at bottom above system navigation bar
            Container(
              color: const Color(0xFFF8FAFC),
              child: SafeArea(
                top: false,
                child: RichComposerToolbar(
                  controller: _bodyController,
                  onContentChanged: _scheduleAutosave,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
