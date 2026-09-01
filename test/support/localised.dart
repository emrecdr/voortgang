import 'package:flutter/material.dart';
import 'package:voortgang/l10n/app_localizations.dart';

/// The localisation wiring every widget test needs, in one place.
///
/// `AppLocalizations.of(context)` returns null without the delegates, and the
/// widgets that call it use `!` — so a test harness missing this fails with a
/// null check on a screen that renders perfectly in the app. That is a
/// confusing failure to meet in four separate files, which is how many
/// harnesses render the header.
///
/// [locale] defaults to English because the assertions in this suite are
/// written in English and because English is the template: a test that did
/// not care which language it got should get the one its expectations are
/// written in. Tests that are *about* Dutch pass `const Locale('nl')` and say
/// so in their name.
MaterialApp localisedApp({
  required Widget home,
  ThemeData? theme,
  Locale locale = const Locale('en'),
}) =>
    MaterialApp(
      theme: theme,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

/// The bundle for [locale], with no `BuildContext` involved.
///
/// The same call `copy.dart` and the PDF export make. Exposed here so a test
/// of a pure function can name the language it is asserting about instead of
/// hard-coding the sentences twice.
AppLocalizations stringsFor([Locale locale = const Locale('en')]) =>
    lookupAppLocalizations(locale);
