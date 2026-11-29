/// Result of [parseQuickConnect]: where to connect.
class QuickTarget {
  const QuickTarget({required this.host, this.username = '', this.port = 22});

  final String host;
  final String username;
  final int port;

  @override
  bool operator ==(Object other) =>
      other is QuickTarget &&
      other.host == host &&
      other.username == username &&
      other.port == port;

  @override
  int get hashCode => Object.hash(host, username, port);

  @override
  String toString() => 'QuickTarget($username@$host:$port)';
}

final _hostName = RegExp(r'^[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?$');
final _ipv6 = RegExp(r'^[0-9A-Fa-f:.]+$');

/// Parses what a person types into the quick-connect field. Accepted:
///
/// * `ssh user@host -p 2222` (also `-p2222`, and options before the target)
/// * `user@host:2222`, `host:2222`, `host`
/// * `ssh://user@host:2222`
/// * IPv6 as `[::1]:2222` or `user@[::1]`
///
/// Returns null for anything that is not a plausible target (empty text,
/// spaces inside a bare target, a port outside 1-65535, a bad host name).
/// Pure Dart, no I/O.
QuickTarget? parseQuickConnect(String input) {
  var text = input.trim();
  if (text.isEmpty) {
    return null;
  }
  int? port;
  String? target;
  if (text.startsWith('ssh://')) {
    text = text.substring(6);
    target = text.split('/').first;
  } else {
    final words = text.split(RegExp(r'\s+'));
    var i = 0;
    if (words.first == 'ssh') {
      i = 1;
    } else if (words.length > 1) {
      return null;
    }
    for (; i < words.length; i++) {
      final w = words[i];
      if (w == '-p') {
        if (i + 1 >= words.length) {
          return null;
        }
        port = _port(words[++i]);
        if (port == null) {
          return null;
        }
      } else if (w.startsWith('-p') && w.length > 2) {
        port = _port(w.substring(2));
        if (port == null) {
          return null;
        }
      } else if (w.startsWith('-')) {
        // Other ssh options are not supported; refuse instead of guessing.
        return null;
      } else if (target == null) {
        target = w;
      } else {
        return null;
      }
    }
  }
  if (target == null || target.isEmpty) {
    return null;
  }
  var user = '';
  var hostPart = target;
  final at = target.lastIndexOf('@');
  if (at >= 0) {
    user = target.substring(0, at);
    hostPart = target.substring(at + 1);
    if (user.isEmpty || user.contains(RegExp(r'[\s:]'))) {
      return null;
    }
  }
  String host;
  if (hostPart.startsWith('[')) {
    final end = hostPart.indexOf(']');
    if (end < 0) {
      return null;
    }
    host = hostPart.substring(1, end);
    final rest = hostPart.substring(end + 1);
    if (rest.isNotEmpty) {
      if (!rest.startsWith(':')) {
        return null;
      }
      final p = _port(rest.substring(1));
      if (p == null) {
        return null;
      }
      port ??= p;
    }
    if (!host.contains(':') || !_ipv6.hasMatch(host)) {
      return null;
    }
  } else {
    final colon = hostPart.indexOf(':');
    if (colon >= 0) {
      host = hostPart.substring(0, colon);
      final p = _port(hostPart.substring(colon + 1));
      if (p == null) {
        return null;
      }
      port ??= p;
    } else {
      host = hostPart;
    }
    if (!_hostName.hasMatch(host)) {
      return null;
    }
  }
  return QuickTarget(host: host, username: user, port: port ?? 22);
}

int? _port(String s) {
  final n = int.tryParse(s);
  return n != null && n >= 1 && n <= 65535 ? n : null;
}
