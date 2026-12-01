import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/thread_model.dart';
import '../providers/auth_provider.dart';
import '../providers/mailbox_provider.dart';
import '../services/mailto_intent_service.dart';
import '../theme/app_theme.dart';
import '../widgets/heads_up_notification_banner.dart';
import 'compose_screen.dart';
import 'inbox_screen.dart';
import 'message_detail_screen.dart';
import 'more_screen.dart';

class MainNavigationShell extends StatefulWidget {
  final int initialIndex;

  const MainNavigationShell({
    super.key,
    this.initialIndex = 0,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final mailbox = Provider.of<MailboxProvider>(context, listen: false);
      final user = auth.currentUser;
      if (user != null) {
        mailbox.connectWebSocket(
          mailboxId: user.mailboxId,
          token: user.token,
        );
      }
      MailtoIntentService.listenForMailtoIntents(_openComposeForMailto);
      unawaited(_checkInitialMailto());
    });
  }

  Future<void> _checkInitialMailto() async {
    final data = await MailtoIntentService.getInitialMailto();
    if (data != null && mounted) {
      _openComposeForMailto(data);
    }
  }

  void _openComposeForMailto(MailtoComposeData data) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ComposeScreen(
          initialToList: data.to,
          initialCc: data.cc,
          initialBcc: data.bcc,
          initialSubject: data.subject.isNotEmpty ? data.subject : null,
          initialBody: data.body.isNotEmpty ? data.body : null,
        ),
      ),
    );
  }

  void _onTabSelected(int index) {
    final mailbox = Provider.of<MailboxProvider>(context, listen: false);

    setState(() {
      _currentIndex = index;
    });

    switch (index) {
      case 0:
        mailbox.setFolder('inbox');
        break;
      case 1:
        mailbox.setFolder('starred');
        break;
      case 2:
        mailbox.setFolder('sent');
        break;
      case 3:
        mailbox.setFolder('drafts');
        break;
      case 4:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final mailbox = context.watch<MailboxProvider>();
    final bannerPayload = mailbox.latestArrivalPayload;

    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = constraints.maxWidth >= 720;

            return Scaffold(
              backgroundColor: Colors.white,
              body: Row(
                children: [
                  if (isTablet)
                    NavigationRail(
                      selectedIndex: _currentIndex,
                      onDestinationSelected: _onTabSelected,
                      labelType: NavigationRailLabelType.all,
                      selectedLabelTextStyle: const TextStyle(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      unselectedLabelTextStyle: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                      ),
                      selectedIconTheme: const IconThemeData(color: AppTheme.primary),
                      unselectedIconTheme: const IconThemeData(color: Color(0xFF94A3B8)),
                      leading: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.mail_outline_rounded, color: Colors.white, size: 22),
                        ),
                      ),
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.mail_outline_rounded),
                          selectedIcon: Icon(Icons.mail_rounded),
                          label: Text('Inbox'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.star_outline_rounded),
                          selectedIcon: Icon(Icons.star_rounded),
                          label: Text('Starred'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.send_outlined),
                          selectedIcon: Icon(Icons.send_rounded),
                          label: Text('Sent'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.description_outlined),
                          selectedIcon: Icon(Icons.description_rounded),
                          label: Text('Drafts'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.account_circle_outlined),
                          selectedIcon: Icon(Icons.account_circle_rounded),
                          label: Text('Profile'),
                        ),
                      ],
                    ),
                  Expanded(
                    child: IndexedStack(
                      index: _currentIndex,
                      children: [
                        const InboxScreen(folderKind: 'inbox'),
                        const InboxScreen(folderKind: 'starred'),
                        const InboxScreen(folderKind: 'sent'),
                        const InboxScreen(folderKind: 'drafts'),
                        MoreScreen(
                          onBack: () => _onTabSelected(0),
                          onFolderSelected: (folder) {
                            if (folder == 'inbox') {
                              _onTabSelected(0);
                            } else if (folder == 'starred') {
                              _onTabSelected(1);
                            } else if (folder == 'sent') {
                              _onTabSelected(2);
                            } else if (folder == 'drafts') {
                              _onTabSelected(3);
                            } else {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => InboxScreen(
                                    folderKind: folder,
                                    showBackButton: true,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: isTablet
                  ? null
                  : Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: Color(0xFFF1F5F9), width: 1.0),
                        ),
                      ),
                      child: BottomNavigationBar(
                        currentIndex: _currentIndex,
                        onTap: _onTabSelected,
                        backgroundColor: Colors.white,
                        elevation: 0,
                        type: BottomNavigationBarType.fixed,
                        selectedItemColor: AppTheme.primary,
                        unselectedItemColor: const Color(0xFF94A3B8),
                        selectedLabelStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          height: 1.6,
                        ),
                        unselectedLabelStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          height: 1.6,
                        ),
                        items: const [
                          BottomNavigationBarItem(
                            icon: Icon(Icons.mail_outline_rounded, size: 22),
                            activeIcon: Icon(Icons.mail_rounded, size: 22),
                            label: 'Inbox',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.star_outline_rounded, size: 22),
                            activeIcon: Icon(Icons.star_rounded, size: 22),
                            label: 'Starred',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.send_outlined, size: 22),
                            activeIcon: Icon(Icons.send_rounded, size: 22),
                            label: 'Sent',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.description_outlined, size: 22),
                            activeIcon: Icon(Icons.description_rounded, size: 22),
                            label: 'Drafts',
                          ),
                          BottomNavigationBarItem(
                            icon: Icon(Icons.account_circle_outlined, size: 22),
                            activeIcon: Icon(Icons.account_circle_rounded, size: 22),
                            label: 'Profile',
                          ),
                        ],
                      ),
                    ),
            );
          },
        ),
        if (bannerPayload != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: HeadsUpNotificationBanner(
              key: const Key('heads_up_banner'),
              payload: bannerPayload,
              onDismiss: () => mailbox.clearArrivalBanner(),
              onOpenThread: () {
                final existing = mailbox.allThreads.where((t) => t.id == bannerPayload.threadId);
                final thread = existing.isNotEmpty
                    ? existing.first
                    : ThreadModel(
                        id: bannerPayload.threadId,
                        mailboxId: bannerPayload.mailboxId,
                        subject: bannerPayload.subject,
                        snippet: bannerPayload.snippet,
                        sender: bannerPayload.fromAddress,
                        lastMessageAt: DateTime.now(),
                        isRead: false,
                      );
                mailbox.clearArrivalBanner();
                mailbox.markAsRead(thread.id, true);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => MessageDetailScreen(thread: thread)),
                );
              },
              onMarkAsRead: () async {
                mailbox.markAsRead(bannerPayload.threadId, true);
              },
              onQuickReply: (replyText) async {
                final subject = bannerPayload.subject.startsWith('Re:')
                    ? bannerPayload.subject
                    : 'Re: ${bannerPayload.subject}';
                await mailbox.sendEmail(
                  to: [bannerPayload.fromAddress],
                  subject: subject,
                  bodyText: replyText,
                );
                await mailbox.addLocalReplyToThread(
                  threadId: bannerPayload.threadId,
                  fromAddress: auth.currentUser?.email ?? 'me',
                  to: [bannerPayload.fromAddress],
                  subject: subject,
                  bodyText: replyText,
                );
              },
            ),
          ),
      ],
    );
  }
}
