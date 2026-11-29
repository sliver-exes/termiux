import 'package:flutter/material.dart';

import 'package:termiux/core/ui/glass_background.dart';
import 'package:termiux/core/ui/glass_chrome.dart';
import 'package:termiux/view/hosts/hosts_screen.dart';
import 'package:termiux/view/placeholders/coming_soon_screen.dart';
import 'package:termiux/view/settings/settings_screen.dart';

/// Bottom-navigation shell: Hosts, SFTP, Keychain, Snippets, Settings.
/// Each tab keeps its state ([IndexedStack]). P1 agents replace the
/// [ComingSoonScreen] tabs with real screens.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _index = 0;

  static const _destinations = <({IconData icon, String label})>[
    (icon: Icons.dns_rounded, label: 'Hosts'),
    (icon: Icons.folder_open_rounded, label: 'SFTP'),
    (icon: Icons.key_rounded, label: 'Keychain'),
    (icon: Icons.code_rounded, label: 'Snippets'),
    (icon: Icons.settings_rounded, label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: IndexedStack(
          index: _index,
          children: const [
            HostsScreen(),
            ComingSoonScreen(
              title: 'SFTP',
              icon: Icons.folder_open_rounded,
              text: 'Browse and transfer files over SFTP.',
            ),
            ComingSoonScreen(
              title: 'Keychain',
              icon: Icons.key_rounded,
              text: 'Identities and SSH keys.',
            ),
            ComingSoonScreen(
              title: 'Snippets',
              icon: Icons.code_rounded,
              text: 'Saved commands to run on any host.',
            ),
            SettingsScreen(),
          ],
        ),
        bottomNavigationBar: GlassSurface(
          child: NavigationBar(
            backgroundColor: Colors.transparent,
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              for (final d in _destinations)
                NavigationDestination(icon: Icon(d.icon), label: d.label),
            ],
          ),
        ),
      ),
    );
  }
}
