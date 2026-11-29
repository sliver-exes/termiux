import 'package:flutter/material.dart';

/// Round avatar for a host: an icon for the detected OS (`osId` is a Simple
/// Icons slug from the core's OS detection), or the first letter of the
/// host's name until the OS is known. Own glyphs, no vendor logos.
class HostOsAvatar extends StatelessWidget {
  const HostOsAvatar({
    super.key,
    required this.name,
    this.osId,
    this.radius = 20,
  });
  final String name;
  final String? osId;
  final double radius;

  static IconData? iconFor(String? osId) => switch (osId) {
    null || '' => null,
    'windows' => Icons.window,
    'apple' => Icons.laptop_mac,
    'android' => Icons.android,
    'raspberrypi' => Icons.memory,
    'synology' || 'openwrt' || 'proxmox' => Icons.dns_outlined,
    'freebsd' || 'openbsd' => Icons.terminal,
    _ => Icons.computer,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = iconFor(osId);
    return CircleAvatar(
      key: Key(osId == null ? 'osAvatar_placeholder' : 'osAvatar_$osId'),
      radius: radius,
      backgroundColor: scheme.secondaryContainer,
      foregroundColor: scheme.onSecondaryContainer,
      child: icon != null
          ? Icon(icon, size: radius)
          : Text(name.isEmpty ? '?' : name.characters.first.toUpperCase()),
    );
  }
}
