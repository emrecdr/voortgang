import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_nl.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('nl'),
  ];

  /// Label above the seven-day practice strip in the dashboard header.
  ///
  /// In en, this message translates to:
  /// **'THIS WEEK'**
  String get thisWeek;

  /// Label above the streak figure in the dashboard header.
  ///
  /// In en, this message translates to:
  /// **'STREAK'**
  String get streak;

  /// Days practised this week against the target somebody set.
  ///
  /// In en, this message translates to:
  /// **'{practised} of {target} days'**
  String goalHeadline(int practised, int target);

  /// Names the unit under goalHeadline. Always said, because '3 of 4 days' is ambiguous alone and the count is a floor rather than a measurement.
  ///
  /// In en, this message translates to:
  /// **'Days this week with a finished exercise'**
  String get goalCounted;

  /// No description provided for @goalWeekOver.
  ///
  /// In en, this message translates to:
  /// **'{counted}. The week is over.'**
  String goalWeekOver(String counted);

  /// Stated as arithmetic, never as a verdict.
  ///
  /// In en, this message translates to:
  /// **'{counted}. {left} left, which cannot reach {target}.'**
  String goalOutOfReach(String counted, String left, int target);

  /// No description provided for @goalDaysLeft.
  ///
  /// In en, this message translates to:
  /// **'{counted}. {left} left.'**
  String goalDaysLeft(String counted, String left);

  /// No description provided for @goalMet.
  ///
  /// In en, this message translates to:
  /// **'{counted}.'**
  String goalMet(String counted);

  /// The week as a sentence when no aim has been set, while the week is still running.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No finished exercise yet this week.} =1{Practised on 1 day so far.} other{Practised on {count} days so far.}}'**
  String practiceWeekSummary(int count);

  /// The same, once the week has finished. Drops 'so far', which on Sunday night implies a day that is no longer possible.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No finished exercise this week.} =1{Practised on 1 day.} other{Practised on {count} days.}}'**
  String practiceWeekSummaryOver(int count);

  /// Screen-reader label for the strip when nothing has been practised.
  ///
  /// In en, this message translates to:
  /// **'Practice this week: none yet.'**
  String get practiceWeekLabelNone;

  /// No description provided for @practiceWeekLabelOne.
  ///
  /// In en, this message translates to:
  /// **'Practised this week on {day}.'**
  String practiceWeekLabelOne(String day);

  /// Screen-reader label listing only the days that were practised, never the ones that have not arrived.
  ///
  /// In en, this message translates to:
  /// **'Practised this week on {days} and {last}.'**
  String practiceWeekLabelMany(String days, String last);

  /// No description provided for @days.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String days(int count);

  /// Monday. Weekday names are held here rather than taken from intl's DateFormat, which needs initializeDateFormatting and therefore ambient global state — copy.dart is documented as pure and the PDF export has no widget tree to have loaded it.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get weekday1;

  /// No description provided for @weekday2.
  ///
  /// In en, this message translates to:
  /// **'Tuesday'**
  String get weekday2;

  /// No description provided for @weekday3.
  ///
  /// In en, this message translates to:
  /// **'Wednesday'**
  String get weekday3;

  /// No description provided for @weekday4.
  ///
  /// In en, this message translates to:
  /// **'Thursday'**
  String get weekday4;

  /// No description provided for @weekday5.
  ///
  /// In en, this message translates to:
  /// **'Friday'**
  String get weekday5;

  /// No description provided for @weekday6.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get weekday6;

  /// No description provided for @weekday7.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get weekday7;

  /// Abbreviated January, for the dashboard where a spelled-out month pushes the figure off a phone.
  ///
  /// In en, this message translates to:
  /// **'Jan'**
  String get monthShort1;

  /// No description provided for @monthShort2.
  ///
  /// In en, this message translates to:
  /// **'Feb'**
  String get monthShort2;

  /// No description provided for @monthShort3.
  ///
  /// In en, this message translates to:
  /// **'Mar'**
  String get monthShort3;

  /// No description provided for @monthShort4.
  ///
  /// In en, this message translates to:
  /// **'Apr'**
  String get monthShort4;

  /// No description provided for @monthShort5.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get monthShort5;

  /// No description provided for @monthShort6.
  ///
  /// In en, this message translates to:
  /// **'Jun'**
  String get monthShort6;

  /// No description provided for @monthShort7.
  ///
  /// In en, this message translates to:
  /// **'Jul'**
  String get monthShort7;

  /// No description provided for @monthShort8.
  ///
  /// In en, this message translates to:
  /// **'Aug'**
  String get monthShort8;

  /// No description provided for @monthShort9.
  ///
  /// In en, this message translates to:
  /// **'Sep'**
  String get monthShort9;

  /// No description provided for @monthShort10.
  ///
  /// In en, this message translates to:
  /// **'Oct'**
  String get monthShort10;

  /// No description provided for @monthShort11.
  ///
  /// In en, this message translates to:
  /// **'Nov'**
  String get monthShort11;

  /// No description provided for @monthShort12.
  ///
  /// In en, this message translates to:
  /// **'Dec'**
  String get monthShort12;

  /// January spelled out, for exports — a PDF read next April has no context to resolve 'Jan'.
  ///
  /// In en, this message translates to:
  /// **'January'**
  String get monthFull1;

  /// No description provided for @monthFull2.
  ///
  /// In en, this message translates to:
  /// **'February'**
  String get monthFull2;

  /// No description provided for @monthFull3.
  ///
  /// In en, this message translates to:
  /// **'March'**
  String get monthFull3;

  /// No description provided for @monthFull4.
  ///
  /// In en, this message translates to:
  /// **'April'**
  String get monthFull4;

  /// No description provided for @monthFull5.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get monthFull5;

  /// No description provided for @monthFull6.
  ///
  /// In en, this message translates to:
  /// **'June'**
  String get monthFull6;

  /// No description provided for @monthFull7.
  ///
  /// In en, this message translates to:
  /// **'July'**
  String get monthFull7;

  /// No description provided for @monthFull8.
  ///
  /// In en, this message translates to:
  /// **'August'**
  String get monthFull8;

  /// No description provided for @monthFull9.
  ///
  /// In en, this message translates to:
  /// **'September'**
  String get monthFull9;

  /// No description provided for @monthFull10.
  ///
  /// In en, this message translates to:
  /// **'October'**
  String get monthFull10;

  /// No description provided for @monthFull11.
  ///
  /// In en, this message translates to:
  /// **'November'**
  String get monthFull11;

  /// No description provided for @monthFull12.
  ///
  /// In en, this message translates to:
  /// **'December'**
  String get monthFull12;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'yesterday'**
  String get yesterday;

  /// A date without a year. Ordered here rather than built by concatenation so a locale that puts the month first can say so.
  ///
  /// In en, this message translates to:
  /// **'{day} {month}'**
  String dayMonth(int day, String month);

  /// No description provided for @dayMonthYear.
  ///
  /// In en, this message translates to:
  /// **'{day} {month} {year}'**
  String dayMonthYear(int day, String month, int year);

  /// relativeDayName in a form that can end a sentence. A separate message rather than a prefix, because the old code compared the result to the literal 'today' to decide whether to add 'on' — a test that silently fails in every other language.
  ///
  /// In en, this message translates to:
  /// **'on {day}'**
  String onDay(String day);

  /// '1–28 Jul': the month is said once.
  ///
  /// In en, this message translates to:
  /// **'{firstDay}–{last}'**
  String rangeSameMonth(int firstDay, String last);

  /// No description provided for @rangeAcrossMonths.
  ///
  /// In en, this message translates to:
  /// **'{first} – {last}'**
  String rangeAcrossMonths(String first, String last);

  /// Dutch forms differ per noun (poging/pogingen, vraag/vragen), so each noun is its own message rather than a shared helper that adds a letter.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 attempt} other{{count} attempts}}'**
  String countAttempts(int count);

  /// No description provided for @countDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String countDays(int count);

  /// No description provided for @countExercises.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String countExercises(int count);

  /// Dutch does not pluralise 'uur' after a numeral: 2 uur, not 2 uren.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String countHours(int count);

  /// No description provided for @countMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String countMinutes(int count);

  /// No description provided for @countQuestions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 question} other{{count} questions}}'**
  String countQuestions(int count);

  /// No description provided for @countSeconds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 second} other{{count} seconds}}'**
  String countSeconds(int count);

  /// No description provided for @countSessions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 session} other{{count} sessions}}'**
  String countSessions(int count);

  /// No description provided for @countTopics.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 topic} other{{count} topics}}'**
  String countTopics(int count);

  /// No description provided for @noMinutes.
  ///
  /// In en, this message translates to:
  /// **'no minutes'**
  String get noMinutes;

  /// No description provided for @underAMinute.
  ///
  /// In en, this message translates to:
  /// **'under a minute'**
  String get underAMinute;

  /// No description provided for @noTime.
  ///
  /// In en, this message translates to:
  /// **'no time'**
  String get noTime;

  /// No description provided for @hoursAndMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours} {minutes}'**
  String hoursAndMinutes(String hours, String minutes);

  /// '18 minutes, up from 12 minutes'. Dutch has no idiomatic 'omhoog van'; 'meer dan' states the same relation and reads as a person wrote it.
  ///
  /// In en, this message translates to:
  /// **'up from {before}'**
  String upFrom(String before);

  /// No description provided for @downFrom.
  ///
  /// In en, this message translates to:
  /// **'down from {before}'**
  String downFrom(String before);

  /// No description provided for @sameAs.
  ///
  /// In en, this message translates to:
  /// **'the same as {before}'**
  String sameAs(String before);

  /// Used where the direction is inside the noise band: states both numbers and asserts nothing about the gap.
  ///
  /// In en, this message translates to:
  /// **'against'**
  String get against;

  /// No description provided for @noBaselineNoRecord.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been synced yet, so there is nothing to compare with.'**
  String get noBaselineNoRecord;

  /// No description provided for @noBaselineStillRunning.
  ///
  /// In en, this message translates to:
  /// **'{range} has not happened yet, so there is nothing to compare with.'**
  String noBaselineStillRunning(String range);

  /// No description provided for @noBaselineRecordBeginsLater.
  ///
  /// In en, this message translates to:
  /// **'This app has no record reaching back to {range}, so there is nothing to compare with.'**
  String noBaselineRecordBeginsLater(String range);

  /// No description provided for @cappedTimeOne.
  ///
  /// In en, this message translates to:
  /// **'One exercise was left open far longer than it was worked on; its time is counted at a plausible maximum.'**
  String get cappedTimeOne;

  /// No description provided for @cappedTimeMany.
  ///
  /// In en, this message translates to:
  /// **'{count} exercises were left open far longer than they were worked on; their time is counted at a plausible maximum.'**
  String cappedTimeMany(int count);

  /// No description provided for @cappedTimeNamesOne.
  ///
  /// In en, this message translates to:
  /// **' What StudyGo reported is shown beside it below.'**
  String get cappedTimeNamesOne;

  /// No description provided for @cappedTimeNamesMany.
  ///
  /// In en, this message translates to:
  /// **' What StudyGo reported is shown beside each below.'**
  String get cappedTimeNamesMany;

  /// The fallback when a question has neither a body nor a title, so a row is never blank.
  ///
  /// In en, this message translates to:
  /// **'Question {id}'**
  String questionNumbered(int id);

  /// No description provided for @underASecondPerAnswer.
  ///
  /// In en, this message translates to:
  /// **'under a second per answer'**
  String get underASecondPerAnswer;

  /// 'Per correct answer' in full rather than 'each': the denominator is the whole point.
  ///
  /// In en, this message translates to:
  /// **'{time} per correct answer'**
  String perCorrectAnswer(String time);

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get justNow;

  /// No description provided for @ago.
  ///
  /// In en, this message translates to:
  /// **'{span} ago'**
  String ago(String span);

  /// No description provided for @noQuestionsAttempted.
  ///
  /// In en, this message translates to:
  /// **'no questions attempted'**
  String get noQuestionsAttempted;

  /// No description provided for @percentOfQuestions.
  ///
  /// In en, this message translates to:
  /// **'{percent} of {questions}'**
  String percentOfQuestions(String percent, String questions);

  /// No description provided for @trendPair.
  ///
  /// In en, this message translates to:
  /// **'{recent}, {direction} {previous}'**
  String trendPair(String recent, String direction, String previous);

  /// No description provided for @notEnoughPractice.
  ///
  /// In en, this message translates to:
  /// **'Not enough practice to say.'**
  String get notEnoughPractice;

  /// No description provided for @noClearDirection.
  ///
  /// In en, this message translates to:
  /// **'No clear direction at this much practice.'**
  String get noClearDirection;

  /// No description provided for @noPracticeToCompare.
  ///
  /// In en, this message translates to:
  /// **'No practice at all in {range} to compare with.'**
  String noPracticeToCompare(String range);

  /// No description provided for @tooLittlePracticeToCompare.
  ///
  /// In en, this message translates to:
  /// **'Too little practice in {range} to compare with.'**
  String tooLittlePracticeToCompare(String range);

  /// No description provided for @noPracticeInWindow.
  ///
  /// In en, this message translates to:
  /// **'No practice in the {days} days to {end}.'**
  String noPracticeInWindow(int days, String end);

  /// No description provided for @attemptsOverQuestions.
  ///
  /// In en, this message translates to:
  /// **'{attempts} over {questions} in the {days} days to {end}.'**
  String attemptsOverQuestions(
    String attempts,
    String questions,
    int days,
    String end,
  );

  /// No full stop: the screen renders this as a heading and the export appends to it.
  ///
  /// In en, this message translates to:
  /// **'No run in the exercises this app can see'**
  String get streakNoRun;

  /// No description provided for @streakRun.
  ///
  /// In en, this message translates to:
  /// **'{days} in the exercises this app can see'**
  String streakRun(String days);

  /// No description provided for @divergenceUnknown.
  ///
  /// In en, this message translates to:
  /// **'StudyGo\'s own count has not been synced, so there is nothing to compare this with.'**
  String get divergenceUnknown;

  /// No description provided for @divergenceAgreeNoRun.
  ///
  /// In en, this message translates to:
  /// **'StudyGo agrees there is no run going.'**
  String get divergenceAgreeNoRun;

  /// No description provided for @divergenceAgree.
  ///
  /// In en, this message translates to:
  /// **'StudyGo\'s count agrees with this one.'**
  String get divergenceAgree;

  /// No description provided for @divergenceUnseen.
  ///
  /// In en, this message translates to:
  /// **'The {days} of difference is practice outside exercises — word lists, live battles — which this app cannot see.'**
  String divergenceUnseen(String days);

  /// No description provided for @divergenceUnexplained.
  ///
  /// In en, this message translates to:
  /// **'This app counts more days than StudyGo does, which practice it cannot see does not explain. StudyGo\'s count may be out of date, or their day may end at a different hour.'**
  String get divergenceUnexplained;

  /// The bare direction word between two samples in a trend headline. Distinct from `upFrom`, which is a complete phrase ending in the previous value — reusing that one with an empty placeholder left a double space.
  ///
  /// In en, this message translates to:
  /// **'up from'**
  String get directionUp;

  /// No description provided for @directionDown.
  ///
  /// In en, this message translates to:
  /// **'down from'**
  String get directionDown;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'nl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'nl':
      return AppLocalizationsNl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
