import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/chat_socket.dart';
import 'chat_screen.dart';
import 'call_history_screen.dart';
import 'discover_screen.dart';
import 'feed_screen.dart';
import 'live_rooms_screen.dart';
import 'notification_centre_screen.dart';
import 'profile_screen.dart';
import 'video_call_history_screen.dart';
import 'vip_subscription_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _titles = ['Pulse', 'Discover', 'Chats', 'Profile'];

  int _index = 0;
  bool _vipCheckoutHandled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vipCheckoutHandled) return;
    // Stripe Checkout returns to /?vip_checkout=success&payment=VIP-... (or
    // cancelled). Open Subscription Management so the pending payment can be
    // verified and its real status shown.
    if (Uri.base.queryParameters.containsKey('vip_checkout')) {
      _vipCheckoutHandled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const VipSubscriptionScreen()),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<ChatRealtime>().totalUnread;
    final pages = const [
      FeedScreen(),
      DiscoverScreen(),
      ChatScreen(),
      ProfileScreen(),
    ];
    return Scaffold(
      appBar: _index == 3
          ? null
          : AppBar(
              title: Text(_titles[_index]),
              actions: [
                if (_index == 0)
                  IconButton(
                    tooltip: 'LIVE rooms',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const LiveRoomsScreen()),
                      );
                    },
                    icon: const Icon(Icons.sensors_rounded, color: Color(0xFFE0245E)),
                  ),
                if (_index == 2) ...[
                  IconButton(
                    tooltip: 'Call history',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const CallHistoryScreen()),
                      );
                    },
                    icon: const Icon(Icons.call_rounded),
                  ),
                  IconButton(
                    tooltip: 'Video call history',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const VideoCallHistoryScreen()),
                      );
                    },
                    icon: const Icon(Icons.videocam_rounded),
                  ),
                ],
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const NotificationCentreScreen()),
                    );
                  },
                  icon: _NotificationIcon(count: context.watch<ChatRealtime>().notificationUnreadCount),
                ),
              ],
            ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Feed',
          ),
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Discover',
          ),
          NavigationDestination(
            icon: _ChatTabIcon(icon: Icons.chat_bubble_outline, count: unread),
            selectedIcon: _ChatTabIcon(icon: Icons.chat_bubble, count: unread),
            label: 'Chats',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _ChatTabIcon extends StatelessWidget {
  const _ChatTabIcon({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return Icon(icon);
    return Badge(
      backgroundColor: const Color(0xFF6C63FF),
      textColor: Colors.white,
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon),
    );
  }
}

class _NotificationIcon extends StatelessWidget {
  const _NotificationIcon({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const Icon(Icons.notifications_none_rounded);
    return Badge(
      backgroundColor: const Color(0xFF6C63FF),
      textColor: Colors.white,
      label: Text(count > 99 ? '99+' : '$count'),
      child: const Icon(Icons.notifications_rounded),
    );
  }
}
