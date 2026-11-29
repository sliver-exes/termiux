import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// OS logos for host tiles: Simple Icons (CC0) glyphs converted to SVG in
/// `assets/os/`. [osSlug] maps the stored `Host.osId` to a slug that has an
/// asset, or null (the UI then shows a generic server icon).
const _aliases = <String, String>{
  'arch': 'archlinux',
  'alpine': 'alpinelinux',
  'alma': 'almalinux',
  'rocky': 'rockylinux',
  'rhel': 'redhat',
  'red hat': 'redhat',
  'redhat': 'redhat',
  'mint': 'linuxmint',
  'kali': 'kalilinux',
  'suse': 'opensuse',
  'opensuse-leap': 'opensuse',
  'opensuse-tumbleweed': 'opensuse',
  'sles': 'opensuse',
  'darwin': 'apple',
  'macos': 'apple',
  'osx': 'apple',
  'raspbian': 'raspberrypi',
  'raspberry': 'raspberrypi',
  'nixos': 'nixos',
};

const osSlugs = <String>{
  'ubuntu',
  'debian',
  'fedora',
  'archlinux',
  'centos',
  'android',
  'apple',
  'raspberrypi',
  'freebsd',
  'linux',
  'redhat',
  'opensuse',
  'alpinelinux',
  'almalinux',
  'rockylinux',
  'kalilinux',
  'linuxmint',
  'manjaro',
  'netbsd',
  'nixos',
  'gentoo',
  'proxmox',
  'openwrt',
  'docker',
};

/// Brand colours (Simple Icons) used to tint the tile.
const osColors = <String, Color>{
  'ubuntu': Color(0xffe95420),
  'debian': Color(0xffa81d33),
  'fedora': Color(0xff51a2da),
  'archlinux': Color(0xff1793d1),
  'centos': Color(0xff262577),
  'android': Color(0xff3ddc84),
  'apple': Color(0xff000000),
  'raspberrypi': Color(0xffa22846),
  'freebsd': Color(0xffab2b28),
  'linux': Color(0xfffcc624),
  'redhat': Color(0xffee0000),
  'opensuse': Color(0xff73ba25),
  'alpinelinux': Color(0xff0d597f),
  'almalinux': Color(0xff000000),
  'rockylinux': Color(0xff10b981),
  'kalilinux': Color(0xff557c94),
  'linuxmint': Color(0xff86be43),
  'manjaro': Color(0xff35bfa4),
  'netbsd': Color(0xffff6600),
  'nixos': Color(0xff5277c3),
  'gentoo': Color(0xff54487a),
  'proxmox': Color(0xffe57000),
  'openwrt': Color(0xff00b5e2),
  'docker': Color(0xff2496ed),
};

String? osSlug(String? osId) {
  if (osId == null) {
    return null;
  }
  final id = osId.trim().toLowerCase();
  if (id.isEmpty) {
    return null;
  }
  if (osSlugs.contains(id)) {
    return id;
  }
  final alias = _aliases[id];
  return alias != null && osSlugs.contains(alias) ? alias : null;
}

/// Square tile with the host's OS logo (or a generic server glyph).
class OsTile extends StatelessWidget {
  const OsTile({
    super.key,
    required this.osId,
    this.size = 44,
    this.fallbackColor,
    this.fallbackIcon = Icons.dns_rounded,
  });

  final String? osId;
  final double size;
  final Color? fallbackColor;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final slug = osSlug(osId);
    final bg = slug == null
        ? (fallbackColor ?? const Color(0xff004878))
        : osColors[slug]!;
    final fg = bg.computeLuminance() > 0.55 ? Colors.black87 : Colors.white;
    return Container(
      key: slug == null ? const Key('osTileGeneric') : Key('osTile_$slug'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: slug == null
          ? Icon(fallbackIcon, color: fg, size: size * 0.52)
          : SvgPicture.asset(
              'assets/os/$slug.svg',
              width: size * 0.56,
              height: size * 0.56,
              colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
            ),
    );
  }
}
