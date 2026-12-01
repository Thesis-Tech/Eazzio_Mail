import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final ValueChanged<String>? onFolderSelected;

  const MoreScreen({
    super.key,
    this.onBack,
    this.onFolderSelected,
  });

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  String? _fallbackAvatarPath;
  bool _isUpdatingAvatar = false;

  Future<void> _showAvatarPickerSheet(BuildContext context, bool hasPhoto) async {
    if (_isUpdatingAvatar) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    'Profile Photo',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  key: const Key('avatar_take_photo'),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F4F3),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.camera_alt_outlined, color: Color(0xFF007A78), size: 20),
                  ),
                  title: const Text(
                    'Take Photo',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                  ),
                  subtitle: const Text(
                    'Use your device camera',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndSaveAvatar(ImageSource.camera);
                  },
                ),
                ListTile(
                  key: const Key('avatar_choose_gallery'),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.photo_library_outlined, color: AppTheme.primary, size: 20),
                  ),
                  title: const Text(
                    'Choose from Gallery',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                  ),
                  subtitle: const Text(
                    'Select an existing image',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _pickAndSaveAvatar(ImageSource.gallery);
                  },
                ),
                if (hasPhoto)
                  ListTile(
                    key: const Key('avatar_remove_photo'),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
                    ),
                    title: const Text(
                      'Remove Photo',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFDC2626)),
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _removeAvatar();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickAndSaveAvatar(ImageSource source) async {
    setState(() => _isUpdatingAvatar = true);
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) {
        if (mounted) setState(() => _isUpdatingAvatar = false);
        return;
      }

      String savedPath = picked.path;
      try {
        final appDir = await getApplicationDocumentsDirectory();
        final ext = picked.path.contains('.') ? picked.path.split('.').last : 'jpg';
        final targetPath = '${appDir.path}/profile_avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
        final copiedFile = await File(picked.path).copy(targetPath);
        savedPath = copiedFile.path;
      } catch (_) {
        // Fallback to picked.path if documents directory copy fails
      }

      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final oldPath = auth.currentUser?.avatarPath ?? _fallbackAvatarPath;
      if (oldPath != null && oldPath != savedPath && oldPath.contains('profile_avatar_')) {
        try {
          final oldFile = File(oldPath);
          if (await oldFile.exists()) {
            await oldFile.delete();
          }
        } catch (_) {}
      }

      if (auth.currentUser != null) {
        await auth.updateAvatarPath(savedPath);
      }
      if (mounted) {
        setState(() {
          _fallbackAvatarPath = savedPath;
          _isUpdatingAvatar = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUpdatingAvatar = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update profile photo: $e')),
        );
      }
    }
  }

  Future<void> _removeAvatar() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final oldPath = auth.currentUser?.avatarPath ?? _fallbackAvatarPath;
    if (oldPath != null && oldPath.contains('profile_avatar_')) {
      try {
        final oldFile = File(oldPath);
        if (await oldFile.exists()) {
          await oldFile.delete();
        }
      } catch (_) {}
    }

    if (auth.currentUser != null) {
      await auth.updateAvatarPath(null);
    }
    if (mounted) {
      setState(() {
        _fallbackAvatarPath = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mailbox = Provider.of<MailboxProvider>(context);
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.currentUser;

    final emailHandle = (user?.email != null && user!.email.contains('@'))
        ? user.email.split('@').first
        : '';
    final displayName = (user?.displayName != null &&
            user!.displayName.trim().isNotEmpty &&
            user.displayName != 'Eazzio User')
        ? user.displayName.trim()
        : (emailHandle.isNotEmpty ? emailHandle : 'Eazzio User');

    final rawAvatarPath = user?.avatarPath ?? _fallbackAvatarPath;
    final hasValidAvatar = rawAvatarPath != null &&
        rawAvatarPath.isNotEmpty &&
        File(rawAvatarPath).existsSync();

    // Compute initials from displayName (e.g. "Shahil kumar gupta" -> "SG")
    final nameParts = displayName.trim().split(RegExp(r'\s+'));
    final initials = nameParts.length >= 2
        ? '${nameParts.first[0]}${nameParts.last[0]}'.toUpperCase()
        : (displayName.isNotEmpty ? displayName.substring(0, displayName.length.clamp(1, 2)).toUpperCase() : 'SG');

    const headerColor = Color(0xFF007A78);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: headerColor,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = constraints.maxWidth >= 600;
            final contentWidth = isTablet ? 560.0 : constraints.maxWidth;
            final topPadding = MediaQuery.of(context).padding.top;

            return Center(
              child: SizedBox(
                width: contentWidth,
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    // Top Teal Header + Overlapping Profile Picture
                    SizedBox(
                      width: double.infinity,
                      height: 160 + topPadding + 55,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.topCenter,
                        children: [
                          // Teal Banner Container
                          Container(
                            width: double.infinity,
                            height: 160 + topPadding,
                            color: headerColor,
                            padding: EdgeInsets.only(
                              top: topPadding + 16,
                              left: 20,
                              right: 20,
                            ),
                            alignment: Alignment.topLeft,
                            child: const Text(
                              'My Profile',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),

                          // Overlapping Circular Avatar (inside SizedBox bounds so entire avatar + badge are tappable)
                          Positioned(
                            top: 160 + topPadding - 55,
                            child: _buildProfileAvatar(
                              context,
                              initials: initials,
                              accentColor: headerColor,
                              avatarPath: hasValidAvatar ? rawAvatarPath : null,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Spacing below avatar (13dp, since bottom 55dp is inside SizedBox above)
                    const SizedBox(height: 13),

                    // User Name
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        displayName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Main Content: Everything after profile pic & name
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          // Section 1: Mailbox Folders
                          _buildSectionTitle('FOLDERS'),
                          const SizedBox(height: 8),
                          _buildGroupContainer([
                            _buildRowItem(
                              icon: Icons.schedule_outlined,
                              title: 'Snoozed',
                              onTap: () {
                                mailbox.setFolder('snoozed');
                                widget.onFolderSelected?.call('snoozed');
                              },
                            ),
                            _buildDivider(),
                            _buildRowItem(
                              icon: Icons.archive_outlined,
                              title: 'Archive',
                              onTap: () {
                                mailbox.setFolder('archive');
                                widget.onFolderSelected?.call('archive');
                              },
                            ),
                            _buildDivider(),
                            _buildRowItem(
                              icon: Icons.report_gmailerrorred_outlined,
                              title: 'Spam',
                              onTap: () {
                                mailbox.setFolder('spam');
                                widget.onFolderSelected?.call('spam');
                              },
                            ),
                            _buildDivider(),
                            _buildRowItem(
                              icon: Icons.delete_outline_rounded,
                              title: 'Trash',
                              onTap: () {
                                mailbox.setFolder('trash');
                                widget.onFolderSelected?.call('trash');
                              },
                            ),
                          ]),
                          const SizedBox(height: 20),

                          // Section 2: Account & Settings
                          _buildSectionTitle('ACCOUNT & SETTINGS'),
                          const SizedBox(height: 8),
                          _buildGroupContainer([
                            _buildRowItem(
                              icon: Icons.settings_outlined,
                              title: 'Settings',
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                                );
                              },
                            ),
                            _buildDivider(),
                            _buildRowItem(
                              icon: Icons.help_outline_rounded,
                              title: 'Help & Support',
                              onTap: () {
                                _showInfoDialog(
                                  context,
                                  'Help & Support',
                                  'Need assistance with your Eazzio Mailbox? Visit support.eazzio.com or email support@eazzio.com.',
                                );
                              },
                            ),
                            _buildDivider(),
                            _buildRowItem(
                              icon: Icons.info_outline_rounded,
                              title: 'About Eazzio Mail',
                              onTap: () {
                                _showInfoDialog(
                                  context,
                                  'About Eazzio Mail',
                                  'Eazzio Mail v1.0.4 (Build 14)\nPrivate, Zero-Access Encrypted Mailbox Client.\nDesigned for cross-platform speed and security.',
                                );
                              },
                            ),
                          ]),
                          const SizedBox(height: 20),

                          // Logout Button
                          _buildLogoutItem(context),
                          const SizedBox(height: 16),

                          // Stay Connected Card
                          _buildStayConnectedBanner(context),
                          const SizedBox(height: 28),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildProfileAvatar(
    BuildContext context, {
    required String initials,
    required Color accentColor,
    String? avatarPath,
  }) {
    final hasPhoto = avatarPath != null;

    return GestureDetector(
      key: const Key('profile_avatar_tap'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _showAvatarPickerSheet(context, hasPhoto),
      child: Container(
        width: 110,
        height: 110,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF5B2274),
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (hasPhoto)
              ClipOval(
                child: Image.file(
                  File(avatarPath),
                  width: 102,
                  height: 102,
                  fit: BoxFit.cover,
                ),
              )
            else ...[
              // Initials background text
              Text(
                initials,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2.0,
                ),
              ),
              // Center Camera Watermark Icon
              Icon(
                Icons.camera_alt_rounded,
                color: Colors.white.withValues(alpha: 0.9),
                size: 34,
              ),
            ],
            if (_isUpdatingAvatar)
              Container(
                width: 102,
                height: 102,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x66000000),
                ),
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              ),
            // Teal Camera Badge at bottom-right
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.camera_alt,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: const TextStyle(
            color: Color(0xFF64748B),
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  Widget _buildGroupContainer(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x050F172A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 1,
      indent: 64,
      endIndent: 16,
      color: Color(0xFFF1F5F9),
    );
  }

  Widget _buildLogoutItem(BuildContext context) {
    return InkWell(
      key: const Key('more_logout_button'),
      onTap: () => _confirmAndLogout(context),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
        ),
        child: const Row(
          children: [
            Icon(
              Icons.logout_rounded,
              size: 20,
              color: Color(0xFFDC2626),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Log Out',
                style: TextStyle(
                  color: Color(0xFFDC2626),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFFFECACA),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  void _confirmAndLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Log Out',
          style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Are you sure you want to log out of your Eazzio Mail account?',
          style: TextStyle(color: Color(0xFF64748B), fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            key: const Key('confirm_logout_button'),
            onPressed: () async {
              Navigator.pop(ctx);
              final authProvider = Provider.of<AuthProvider>(context, listen: false);
              final mailboxProvider = Provider.of<MailboxProvider>(context, listen: false);
              await authProvider.logout();
              mailboxProvider.clearSession();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Log Out', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildRowItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 19,
                color: const Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStayConnectedBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDBEAFE), width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFDBEAFE),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.send_rounded,
              color: AppTheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Stay connected',
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Privacy-first email infrastructure',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showInfoDialog(BuildContext context, String title, String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
        content: Text(message, style: const TextStyle(color: Color(0xFF64748B), fontSize: 14, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
