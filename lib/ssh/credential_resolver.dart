import 'package:termiux/data/models/host.dart';
import 'package:termiux/data/models/other_models.dart';
import 'package:termiux/data/store/record_repository.dart';
import 'package:termiux/ssh/ssh_connector.dart';

/// Turns a [Host]'s [AuthRef] into concrete [SshCredentials].
class CredentialResolver {
  CredentialResolver({required this.identities, required this.keys});

  final RecordRepository<Identity> identities;
  final RecordRepository<SshKey> keys;

  /// [passwordOverride] is for a password typed at connect time.
  SshCredentials resolve(Host host, {String? passwordOverride}) {
    final auth = host.auth;
    var username = host.username;
    String? password = passwordOverride;
    SshKey? key;
    switch (auth?.kind) {
      case AuthKind.identity:
        final id = identities.get(auth!.refId!);
        if (id != null) {
          if (username.isEmpty) {
            username = id.username;
          }
          password ??= id.password;
          key = id.sshKeyId == null ? null : keys.get(id.sshKeyId!);
        }
      case AuthKind.key:
        key = keys.get(auth!.refId!);
      case AuthKind.password:
        password ??= auth!.password;
      case null:
        break;
    }
    return SshCredentials(
      username: username,
      password: password,
      privateKeyPem: key?.privateKeyPem,
      passphrase: key?.passphrase,
    );
  }
}
