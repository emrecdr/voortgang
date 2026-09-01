import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:voortgang/l10n/app_localizations.dart';
import 'package:voortgang/l10n/strings.dart';

/// Resolving a locale that is not one of ours.
///
/// `lookupAppLocalizations` is generated with two cases and a `FlutterError`
/// for everything else. Inside the delegate that is correct — it only ever
/// sees a locale `supportedLocales` already matched. Outside it, the locale
/// comes from the device, and the device can be anything.
void main() {
  test('a supported locale resolves to itself', () {
    expect(stringsForLocale(const Locale('nl')).localeName, 'nl');
    expect(stringsForLocale(const Locale('en')).localeName, 'en');
  });

  test('a regional variant still resolves', () {
    // `nl_BE` is Flemish. It is not listed, and matching on the language code
    // is what stops it falling all the way back to English.
    expect(stringsForLocale(const Locale('nl', 'BE')).localeName, 'nl');
  });

  test('an unsupported locale falls back instead of throwing', () {
    // The failure this exists to prevent: the one caller with no widget tree
    // is the database-open error path, so an unguarded lookup would crash
    // inside the handler whose whole job is to explain a failure.
    expect(() => lookupAppLocalizations(const Locale('fr')), throwsA(anything),
        reason: 'the generated lookup throws — that is the premise here');
    expect(stringsForLocale(const Locale('fr')).localeName, 'en');
  });

  test('the fallback is the template, not merely a supported locale', () {
    // English is the ARB template, so every message exists in it by
    // construction. A Dutch fallback would be whatever happened to be
    // translated on the day.
    expect(AppLocalizations.supportedLocales.first.languageCode, 'en');
    expect(stringsForLocale(const Locale('de')).localeName, 'en');
  });
}
