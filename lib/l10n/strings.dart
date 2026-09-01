import 'dart:ui';

import 'app_localizations.dart';

/// The bundle for [locale], falling back to English rather than throwing.
///
/// **`lookupAppLocalizations` throws for anything it does not support.** Read
/// its generated body: two cases and a `FlutterError`. That is the right
/// behaviour inside the delegate, which is only ever handed a locale
/// `supportedLocales` already matched — and the wrong behaviour anywhere
/// else, because everywhere else the locale comes from the device.
///
/// The device can be French. Nothing about this app stops someone running it
/// on a French machine, and the one caller that needs a bundle without a
/// widget tree is `_openDatabase`'s error path — so an unguarded lookup would
/// turn a recoverable database failure into a crash *inside the handler for
/// it*, on the one screen whose whole job is to explain what went wrong.
///
/// English rather than the first supported locale, because English is the
/// template: every message exists in it by construction, where a Dutch
/// fallback would be whatever happened to be translated.
AppLocalizations stringsForLocale(Locale locale) {
  final supported = AppLocalizations.supportedLocales
      .any((l) => l.languageCode == locale.languageCode);
  return lookupAppLocalizations(
    supported ? locale : const Locale('en'),
  );
}

/// The bundle for whatever language the device is set to.
///
/// For the callers that have no `BuildContext` to read a `Localizations`
/// ancestor from — which in this app means the composition root before its
/// first frame, and nothing else. Anything inside the widget tree should use
/// `AppLocalizations.of(context)`, which follows the app's resolved locale
/// rather than the platform's raw one.
AppLocalizations deviceStrings() =>
    stringsForLocale(PlatformDispatcher.instance.locale);
