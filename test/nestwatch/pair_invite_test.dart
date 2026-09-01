import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/nestwatch/pair_invite.dart';

void main() {
  // The exact string `nestwatch install` prints, fingerprint and all.
  const link = 'https://192.168.31.105:8443/p/9MNTV0MWJ25C36J0'
      '#fp=D3:CA:F7:C7:0A:2D:50:F3:67:9C:94:A1:A6:67:DE:2E'
      ':F5:53:EE:25:56:BA:4D:BA:35:FA:56:2B:80:21:5D:65';

  group('a complete invite parses', () {
    test('address, token, and fingerprint all come through', () {
      final invite = PairInvite.parse(link)!;
      expect(invite.host, '192.168.31.105');
      expect(invite.port, 8443);
      expect(invite.token, '9MNTV0MWJ25C36J0');
      expect(invite.authority, '192.168.31.105:8443');
      expect(invite.fingerprint.length, 32);
    });

    test('the fingerprint round-trips to the spelling the server printed', () {
      final invite = PairInvite.parse(link)!;
      expect(
        invite.fingerprintHex,
        'D3:CA:F7:C7:0A:2D:50:F3:67:9C:94:A1:A6:67:DE:2E'
        ':F5:53:EE:25:56:BA:4D:BA:35:FA:56:2B:80:21:5D:65',
      );
    });

    test('surrounding whitespace from a paste is tolerated', () {
      expect(PairInvite.parse('  $link\n'), isNotNull);
    });
  });

  group('anything less than a complete invite is refused', () {
    test('a link with no fingerprint fragment', () {
      // Verified first-use is the whole point; a link that cannot deliver it
      // is not a downgrade to trust-on-first-use, it is a rejection.
      expect(
        PairInvite.parse('https://192.168.31.105:8443/p/9MNTV0MWJ25C36J0'),
        isNull,
      );
    });

    test('plain http', () {
      expect(PairInvite.parse(link.replaceFirst('https', 'http')), isNull);
    });

    test('a fingerprint of the wrong length', () {
      expect(PairInvite.parse('https://h:8443/p/tok#fp=AA:BB:CC'), isNull);
    });

    test('a fingerprint with a non-hex byte', () {
      final bad = link.replaceFirst('D3:', 'ZZ:');
      expect(PairInvite.parse(bad), isNull);
    });

    test('the wrong path shape', () {
      expect(PairInvite.parse('https://h:8443/pair/tok#fp=$_thirtyTwo'), isNull);
    });

    test('an empty token', () {
      expect(PairInvite.parse('https://h:8443/p/#fp=$_thirtyTwo'), isNull);
    });

    test('junk', () {
      expect(PairInvite.parse('not a url'), isNull);
      expect(PairInvite.parse(''), isNull);
    });
  });
}

/// A syntactically valid 32-byte fingerprint, for tests about the *rest* of
/// the link.
const _thirtyTwo = 'AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99'
    ':AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99';
