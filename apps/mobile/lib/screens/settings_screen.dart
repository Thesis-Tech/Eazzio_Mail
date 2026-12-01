import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import '../services/mailbox_service.dart';
import 'login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _quotaData;
  bool _isLoadingQuota = true;

  @override
  void initState() {
    super.initState();
    _loadQuota();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<MailboxProvider>().loadMailboxPreferences();
      }
    });
  }

  Future<void> _loadQuota() async {
    final auth = context.read<AuthProvider>();
    final service = MailboxService(
      token: auth.currentUser?.token,
      userEmail: auth.currentUser?.email,
    );
    try {
      final quota = await service.fetchStorageQuota();
      if (mounted) {
        setState(() {
          _quotaData = quota != null && quota['data'] != null ? quota['data'] as Map<String, dynamic> : null;
          _isLoadingQuota = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingQuota = false);
      }
    }
  }

  void _showSignatureSheet() {
    final mailbox = context.read<MailboxProvider>();
    final controller = TextEditingController(text: mailbox.emailSignature);
    bool enabled = mailbox.signatureEnabled;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.draw_outlined, color: Color(0xFF00BFA5), size: 22),
                        SizedBox(width: 10),
                        Text(
                          'Email Signature',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: const Color(0xFF00BFA5),
                      title: const Text(
                        'Automatically append signature',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                      value: enabled,
                      onChanged: (val) => setSheetState(() => enabled = val),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('signature_input_field'),
                      controller: controller,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Best regards,\nRahul Kumar',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      key: const Key('save_signature_button'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00BFA5),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        await mailbox.setEmailSignature(
                          signature: controller.text,
                          enabled: enabled,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Email signature saved')),
                          );
                        }
                      },
                      child: const Text('Save Signature', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showManageLabelsSheet() {
    final labelController = TextEditingController();
    String? errorMsg;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final mailbox = ctx.watch<MailboxProvider>();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.label_outline_rounded, color: Color(0xFF00BFA5), size: 22),
                          SizedBox(width: 10),
                          Text(
                            'Mailbox Labels',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('add_label_input'),
                              controller: labelController,
                              decoration: InputDecoration(
                                hintText: 'New label name (e.g. Finance)',
                                errorText: errorMsg,
                                isDense: true,
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            key: const Key('add_label_button'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00BFA5),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () async {
                              final added = await mailbox.addCustomLabel(labelController.text);
                              if (!added) {
                                setSheetState(() => errorMsg = 'Enter a unique label name');
                              } else {
                                labelController.clear();
                                setSheetState(() => errorMsg = null);
                              }
                            },
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Default Labels',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: MailboxProvider.defaultCategories
                            .map((cat) => Chip(
                                  label: Text(cat, style: const TextStyle(fontSize: 12)),
                                  backgroundColor: const Color(0xFFF1F5F9),
                                  side: BorderSide.none,
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Custom Labels',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                      ),
                      if (mailbox.customLabels.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No custom labels yet.',
                            style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                          ),
                        )
                      else
                        ...mailbox.customLabels.map(
                          (label) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.label_rounded, color: Color(0xFF00BFA5), size: 20),
                            title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            trailing: IconButton(
                              tooltip: 'Delete label $label',
                              icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                              onPressed: () => mailbox.removeCustomLabel(label),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showBlockedSendersSheet() {
    final emailController = TextEditingController();
    String? errorMsg;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final mailbox = ctx.watch<MailboxProvider>();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.security_outlined, color: Color(0xFF00BFA5), size: 22),
                          SizedBox(width: 10),
                          Text(
                            'Security & Privacy',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Tracking Pixel Shield', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        subtitle: Text('Enabled — external 1x1 beacons blocked by default', style: TextStyle(fontSize: 12)),
                      ),
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('HTML Sandbox', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        subtitle: Text('Active — JavaScript & unsafe tags stripped', style: TextStyle(fontSize: 12)),
                      ),
                      const Divider(height: 20),
                      Text(
                        'Blocked Senders (${mailbox.blockedSenders.length})',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('block_sender_input'),
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: InputDecoration(
                                hintText: 'spammer@domain.com',
                                errorText: errorMsg,
                                isDense: true,
                                filled: true,
                                fillColor: const Color(0xFFF8FAFC),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            key: const Key('block_sender_button'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () async {
                              final blocked = await mailbox.blockSender(emailController.text);
                              if (!blocked) {
                                setSheetState(() => errorMsg = 'Enter a valid, unblocked email');
                              } else {
                                emailController.clear();
                                setSheetState(() => errorMsg = null);
                              }
                            },
                            child: const Text('Block'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (mailbox.blockedSenders.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '0 blocked addresses in this mailbox',
                            style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                          ),
                        )
                      else
                        ...mailbox.blockedSenders.map(
                          (addr) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.block, color: Color(0xFFDC2626), size: 18),
                            title: Text(addr, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                            trailing: TextButton(
                              onPressed: () => mailbox.unblockSender(addr),
                              child: const Text('Unblock', style: TextStyle(color: Color(0xFF0F766E))),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showDomainsSheet(String email) {
    final domain = email.contains('@') ? email.split('@')[1] : 'eazzio.com';
    final items = [
      (label: email, detail: 'Primary verified sending identity'),
      (label: 'support@$domain', detail: 'Active mailbox alias'),
      (label: 'Custom Domain: $domain', detail: 'Managed in Eazzio Web Admin'),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.alternate_email_rounded, color: Color(0xFF00BFA5), size: 22),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Domains & Sending Aliases',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...items.map(
                  (entry) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      entry.label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    subtitle: Text(
                      entry.detail,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final mailbox = context.watch<MailboxProvider>();
    final user = auth.currentUser;
    final avatarPath = user?.avatarPath;
    final hasValidAvatar =
        avatarPath != null && avatarPath.isNotEmpty && File(avatarPath).existsSync();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: const Color(0xFFE2E8F0), height: 1.0),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Account Profile Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFF2D5BFF),
                  backgroundImage: hasValidAvatar ? FileImage(File(avatarPath)) : null,
                  child: hasValidAvatar
                      ? null
                      : Text(
                          user?.displayName.isNotEmpty == true ? user!.displayName[0].toUpperCase() : 'E',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.displayName ?? 'Eazzio User',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user?.email ?? 'user@eazzio.com',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Storage Quota Section
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.cloud_outlined, size: 20, color: Color(0xFF0D9488)),
                    SizedBox(width: 8),
                    Text('Storage Quota', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  ],
                ),
                const SizedBox(height: 12),
                if (_isLoadingQuota)
                  const Center(child: Padding(padding: EdgeInsets.all(8.0), child: CircularProgressIndicator(strokeWidth: 2)))
                else if (_quotaData != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ((_quotaData!['percentage'] as num?)?.toDouble() ?? 1.0) / 100.0,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE2E8F0),
                      color: const Color(0xFF0D9488),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_quotaData!['usedMb'] ?? '0 MB'} used of ${_quotaData!['quotaMb'] ?? '500 MB'}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                      Text(
                        '${_quotaData!['percentage'] ?? 0}%',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                ] else ...[
                  const Text('500 MB Free Tier Available', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // General Settings Options
          Material(
            color: Colors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.draw_outlined, color: Color(0xFF64748B), size: 20),
                  title: const Text('Email Signature', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  subtitle: Text(
                    mailbox.emailSignature.isEmpty
                        ? 'Tap to set a custom signature'
                        : (mailbox.signatureEnabled ? 'Enabled' : 'Disabled'),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 18),
                  onTap: _showSignatureSheet,
                ),
                const Divider(height: 1, indent: 56, color: Color(0xFFF1F5F9)),
                ListTile(
                  leading: const Icon(Icons.label_outline_rounded, color: Color(0xFF64748B), size: 20),
                  title: const Text('Manage Labels', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  subtitle: Text(
                    '${mailbox.customLabels.length} custom label(s)',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 18),
                  onTap: _showManageLabelsSheet,
                ),
                const Divider(height: 1, indent: 56, color: Color(0xFFF1F5F9)),
                ListTile(
                  leading: const Icon(Icons.security_outlined, color: Color(0xFF64748B), size: 20),
                  title: const Text('Security & Blocked Addresses', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  subtitle: Text(
                    '${mailbox.blockedSenders.length} blocked sender(s)',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 18),
                  onTap: _showBlockedSendersSheet,
                ),
                const Divider(height: 1, indent: 56, color: Color(0xFFF1F5F9)),
                ListTile(
                  leading: const Icon(Icons.alternate_email_rounded, color: Color(0xFF64748B), size: 20),
                  title: const Text('Custom Domains & Aliases', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 18),
                  onTap: () => _showDomainsSheet(user?.email ?? 'user@eazzio.com'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Logout Button
          ElevatedButton.icon(
            key: const Key('settings_logout_button'),
            onPressed: () async {
              final mailboxProvider = Provider.of<MailboxProvider>(context, listen: false);
              await auth.logout();
              mailboxProvider.clearSession();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFEF2F2),
              foregroundColor: const Color(0xFFDC2626),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFFFECACA)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
