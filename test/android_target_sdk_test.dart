import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The target SDK is a decision this app makes, not one a Flutter upgrade
/// makes for it.
///
/// **Why it matters here.** The Nestwatch push is a connection to a PC on the
/// home network, and Android 17 blocks those for apps targeting SDK 37 or
/// higher unless `ACCESS_LOCAL_NETWORK` is declared *and granted at runtime*.
/// Refused, the connection looks like a timeout
/// (developer.android.com/privacy-and-security/local-network-permission), so
/// every push would read "unreached" — silent, retried forever — and the
/// child would be held short with nothing on any screen saying why.
///
/// `targetSdk = flutter.targetSdkVersion` followed Flutter's default (36 in
/// 3.47), so the first Flutter release to default to 37 would have crossed
/// that line in a routine upgrade. Pinned, crossing it is an edit somebody
/// makes on purpose — and this fails until the manifest declares the
/// permission. Declaring it is not the whole job: the request belongs before
/// the first push, and the pairing dialog is the natural place.
void main() {
  test('the target SDK is pinned, and stays below the local-network line '
      'until the permission is declared', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    final pinned = RegExp(r'^\s*targetSdk\s*=\s*(\d+)', multiLine: true)
        .firstMatch(gradle);
    expect(pinned, isNotNull,
        reason: 'targetSdk follows Flutter\'s default, so an upgrade can move '
            'it past 36 without anybody choosing to');

    final target = int.parse(pinned!.group(1)!);
    if (target >= 37) {
      expect(manifest, contains('android.permission.ACCESS_LOCAL_NETWORK'),
          reason: 'SDK $target blocks the LAN push without it');
    }
  });
}
