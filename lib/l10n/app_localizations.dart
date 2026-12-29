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

  /// Sunday, with today's exercise already counted and the aim not met: no day can add one, but the week has not ended, so goalWeekOver would be early.
  ///
  /// In en, this message translates to:
  /// **'{counted}. No days left this week.'**
  String goalNoDaysLeft(String counted);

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

  /// No description provided for @countWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week} other{{count} weeks}}'**
  String countWeeks(int count);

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

  /// Beside today's running total, in place of upFrom and downFrom: half a day is not 'down from' a whole one.
  ///
  /// In en, this message translates to:
  /// **'against {before} yesterday'**
  String againstYesterday(String before);

  /// As againstYesterday, for a week that is not over.
  ///
  /// In en, this message translates to:
  /// **'against {before} in all of last week'**
  String againstLastWeek(String before);

  /// As againstYesterday, for a month that is not over.
  ///
  /// In en, this message translates to:
  /// **'against {before} in all of last month'**
  String againstLastMonth(String before);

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

  /// No description provided for @noBaselineNotChecked.
  ///
  /// In en, this message translates to:
  /// **'This app has not looked at all of {range} yet, so there is nothing to compare with.'**
  String noBaselineNotChecked(String range);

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

  /// Behind the info button beside the streak, and under it in the PDF. One sentence for every case: the two numbers are in different units, so which is larger says nothing.
  ///
  /// In en, this message translates to:
  /// **'StudyGo counts weeks with any practice, including kinds this app cannot see, such as word lists. This app counts days in a row with a finished exercise.'**
  String get streaksExplained;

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

  /// No description provided for @headlinePractised.
  ///
  /// In en, this message translates to:
  /// **'Practised {when}'**
  String headlinePractised(String when);

  /// Correct answers. Used by the header, the drill-down and the per-question review, which is why it is not named for any one of them. Phrased to match the per-run line in practice_detail_screen.dart, because that screen is the drill-down from this one and two counts on one screen that disagree are worse than one number.
  ///
  /// In en, this message translates to:
  /// **'{count} right'**
  String answersRight(int count);

  /// Today's incorrect answers. See answersRight.
  ///
  /// In en, this message translates to:
  /// **'{count} wrong'**
  String answersWrong(int count);

  /// Questions counted in today's total that came back neither right nor wrong, because StudyGo's payload carries a skipped flag. Shown ONLY when the three counts do not reconcile — naming the gap rather than leaving the reader to do arithmetic and then distrust it. Folding it into answersWrong would invent wrong answers the child never gave.
  ///
  /// In en, this message translates to:
  /// **'{count} unanswered'**
  String answersUnanswered(int count);

  /// Questions StudyGo marked skipped. The per-question review and the focus panel say 'skipped' where the drill-down says 'unanswered'; both words were already in the app and this change translates them rather than settling which is better.
  ///
  /// In en, this message translates to:
  /// **'{count} skipped'**
  String answersSkipped(int count);

  /// How many of a run's questions were right. {questions} arrives already counted and localised, e.g. '12 questions'.
  ///
  /// In en, this message translates to:
  /// **'{count} of {questions} right'**
  String correctOfQuestions(int count, String questions);

  /// The weak-spot row's evidence. See correctOfQuestions for {questions}.
  ///
  /// In en, this message translates to:
  /// **'{count} of {questions} wrong'**
  String wrongOfQuestions(int count, String questions);

  /// As wrongOfQuestions, for a topic whose misses were all skips.
  ///
  /// In en, this message translates to:
  /// **'{count} of {questions} skipped'**
  String skippedOfQuestions(int count, String questions);

  /// A weak-spot row with no misses at all. Unreachable through MetricsEngine.weakSpots, written out anyway because a row that rendered no evidence would look like an accusation.
  ///
  /// In en, this message translates to:
  /// **'{questions} on record, none wrong or skipped'**
  String noneWrongOrSkipped(String questions);

  /// The drill-down's subtitle, and the figure in whatHePractised. Both arrive already counted and localised.
  ///
  /// In en, this message translates to:
  /// **'{exercises} across {topics}'**
  String exercisesAcrossTopics(String exercises, String topics);

  /// classifyDay's 'token' case: something happened, little enough to be worth saying so — without the sneer 'barely' would carry.
  ///
  /// In en, this message translates to:
  /// **'A short session {when}'**
  String headlineShortSession(String when);

  /// Not 'No practice': word lists, quizzes and live battles never reach the endpoints this app reads, so the evidence is only that no exercise was finished — StudyGo's own streak counts practice this app sees nothing of. The week strip and the aim already say 'finished exercise'.
  ///
  /// In en, this message translates to:
  /// **'No finished exercise {when}'**
  String headlineNoPractice(String when);

  /// A day the app was not yet watching. Never headlineNoPractice, which would assert something the store cannot support.
  ///
  /// In en, this message translates to:
  /// **'Nothing on record yet'**
  String get headlineNothingOnRecord;

  /// No description provided for @nothingSyncedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been synced from StudyGo yet.'**
  String get nothingSyncedYet;

  /// No description provided for @noCompletedExercises.
  ///
  /// In en, this message translates to:
  /// **'No completed exercises in what has been synced so far.'**
  String get noCompletedExercises;

  /// No description provided for @lastPractised.
  ///
  /// In en, this message translates to:
  /// **'Last practised {day}.'**
  String lastPractised(String day);

  /// In place of headlineNoPractice when the last answer from StudyGo is from before today: the day is empty because nobody looked, not because nothing was done.
  ///
  /// In en, this message translates to:
  /// **'Not checked today'**
  String get headlineNotChecked;

  /// Under headlineNotChecked. day is 'yesterday', a weekday, or a date.
  ///
  /// In en, this message translates to:
  /// **'Last synced {day}.'**
  String lastSyncedOn(String day);

  /// After lastSyncedOn. Not lastPractised, which would say there has been none since, on days nobody checked.
  ///
  /// In en, this message translates to:
  /// **'Last practice on record: {day}.'**
  String lastPracticeOnRecord(String day);

  /// Under the week's marks, in place of a count, when the last answer from StudyGo is from before this week.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet this week.'**
  String get weekNotChecked;

  /// After the week's count, when the days since {day} have not been checked. day is 'yesterday' or a weekday.
  ///
  /// In en, this message translates to:
  /// **'Counted up to {day}.'**
  String countedUpTo(String day);

  /// No description provided for @notSynced.
  ///
  /// In en, this message translates to:
  /// **'Not synced'**
  String get notSynced;

  /// Under 'No finished exercise today', when StudyGo's streak is active this week and no exercise explains it. 'This week' and not 'today': StudyGo says which week, never which day.
  ///
  /// In en, this message translates to:
  /// **'StudyGo did count practice this week that this app cannot see, such as a word list.'**
  String get practiceUnseenThisWeek;

  /// No description provided for @noStreak.
  ///
  /// In en, this message translates to:
  /// **'No streak'**
  String get noStreak;

  /// The age is said because the number is StudyGo's and was heard at a moment: 13 heard last Tuesday is not 13 today.
  ///
  /// In en, this message translates to:
  /// **'StudyGo\'s count, as of {age}.'**
  String studyGoCountAsOf(String age);

  /// Directly under the line that says when StudyGo was asked, on the dashboard and in the PDF, which is what 'that moment' refers to. How every week starts, so never worded as a lapse.
  ///
  /// In en, this message translates to:
  /// **'At that moment StudyGo had counted no practice for the week yet.'**
  String get streakNotThisWeekYet;

  /// No description provided for @neverSynced.
  ///
  /// In en, this message translates to:
  /// **'Never synced.'**
  String get neverSynced;

  /// No description provided for @syncedAgo.
  ///
  /// In en, this message translates to:
  /// **'Synced {age}.'**
  String syncedAgo(String age);

  /// No description provided for @staleWarning.
  ///
  /// In en, this message translates to:
  /// **'Anything practised since then is not on this screen.'**
  String get staleWarning;

  /// No description provided for @sessionExpired.
  ///
  /// In en, this message translates to:
  /// **'The StudyGo sign-in has expired. Sign in again to sync.'**
  String get sessionExpired;

  /// Over a store that has data but no session at all — a backup restored on a new device, or a cleared session. Offered with a Sign in button, like sessionExpired, and never shown while the saved session is still being read.
  ///
  /// In en, this message translates to:
  /// **'Not signed in to StudyGo. Sign in to sync.'**
  String get notSignedIn;

  /// Shown on the header strip, with a Sign in button, in the last three days before the stored StudyGo sign-in expires. days is calendar days: 0 is today, 1 tomorrow.
  ///
  /// In en, this message translates to:
  /// **'The StudyGo sign-in runs out {days, plural, =0{today} =1{tomorrow} other{in {days} days}}. Sign in again now to keep syncing.'**
  String signInRunsOut(int days);

  /// On the header strip with a tryAgain button, after a sync that StudyGo did not answer: no connection, a login page of a public network, or StudyGo being down.
  ///
  /// In en, this message translates to:
  /// **'Could not reach StudyGo. Check the internet connection, or try again later.'**
  String get studyGoUnreachable;

  /// Under the synced line, when a topic or an exercise result fetched lately did not have the shape this app knows. Usually StudyGo changed something and the app needs an update.
  ///
  /// In en, this message translates to:
  /// **'StudyGo sent something this app could not read. Some practice may be missing.'**
  String get practiceUnread;

  /// No description provided for @syncIncomplete.
  ///
  /// In en, this message translates to:
  /// **'The last sync did not get everything, so these numbers may be low.'**
  String get syncIncomplete;

  /// The period as a noun inside a sentence. `ReportPeriod.label` keeps its English value for export filenames, which should not change with the reader's language.
  ///
  /// In en, this message translates to:
  /// **'day'**
  String get periodDay;

  /// No description provided for @periodWeek.
  ///
  /// In en, this message translates to:
  /// **'week'**
  String get periodWeek;

  /// No description provided for @periodMonth.
  ///
  /// In en, this message translates to:
  /// **'month'**
  String get periodMonth;

  /// No description provided for @tabDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get tabDay;

  /// No description provided for @tabWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get tabWeek;

  /// No description provided for @tabMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get tabMonth;

  /// No description provided for @previousPeriod.
  ///
  /// In en, this message translates to:
  /// **'Previous {period}'**
  String previousPeriod(String period);

  /// No description provided for @nextPeriod.
  ///
  /// In en, this message translates to:
  /// **'Next {period}'**
  String nextPeriod(String period);

  /// No description provided for @backToThisPeriod.
  ///
  /// In en, this message translates to:
  /// **'Back to this {period}'**
  String backToThisPeriod(String period);

  /// No description provided for @periodNotStarted.
  ///
  /// In en, this message translates to:
  /// **'This {period} has not started yet.'**
  String periodNotStarted(String period);

  /// No description provided for @nothingToReport.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been synced yet, so there is nothing to report.'**
  String get nothingToReport;

  /// No description provided for @comparedWith.
  ///
  /// In en, this message translates to:
  /// **'Compared with {range}.'**
  String comparedWith(String range);

  /// No description provided for @periodNotOver.
  ///
  /// In en, this message translates to:
  /// **'So far — this {period} is not over.'**
  String periodNotOver(String period);

  /// The row that opens the practice detail. The figure is exercisesAcrossTopics, or the exercises alone when only chapter tests were done.
  ///
  /// In en, this message translates to:
  /// **'What he practised — {practised}'**
  String whatHePractised(String practised);

  /// No description provided for @accuracyBySubject.
  ///
  /// In en, this message translates to:
  /// **'Accuracy by subject'**
  String get accuracyBySubject;

  /// No description provided for @noSubjectPractice.
  ///
  /// In en, this message translates to:
  /// **'No subject has any practice on record yet.'**
  String get noSubjectPractice;

  /// In place of noSubjectPractice when there is practice on record, but all of it is older than the two stretches the panel compares.
  ///
  /// In en, this message translates to:
  /// **'No practice in the last {days} days.'**
  String noSubjectPracticeLately(int days);

  /// No description provided for @weakSpots.
  ///
  /// In en, this message translates to:
  /// **'Weak spots'**
  String get weakSpots;

  /// No description provided for @weakSpotsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Topics with wrong or skipped answers, most recent and most frequent first.'**
  String get weakSpotsSubtitle;

  /// The empty case is the good one and should read like it, without turning into congratulation.
  ///
  /// In en, this message translates to:
  /// **'Nothing flagged.'**
  String get nothingFlagged;

  /// No description provided for @nothingFlaggedDetail.
  ///
  /// In en, this message translates to:
  /// **'No topic has a wrong or skipped answer on record that a later clean attempt has not already cleared.'**
  String get nothingFlaggedDetail;

  /// No description provided for @showingHighestRanked.
  ///
  /// In en, this message translates to:
  /// **'Showing the {limit} highest-ranked of {total}.'**
  String showingHighestRanked(int limit, int total);

  /// No description provided for @lastMissedOn.
  ///
  /// In en, this message translates to:
  /// **'Last missed a question on {day}'**
  String lastMissedOn(String day);

  /// No description provided for @lastMissedThenPractised.
  ///
  /// In en, this message translates to:
  /// **'{missed}, practised again on {day}.'**
  String lastMissedThenPractised(String missed, String day);

  /// No description provided for @flagDifficultAlso.
  ///
  /// In en, this message translates to:
  /// **'StudyGo also marks this topic as difficult.'**
  String get flagDifficultAlso;

  /// No description provided for @flagDifficult.
  ///
  /// In en, this message translates to:
  /// **'StudyGo marks this topic as difficult.'**
  String get flagDifficult;

  /// No description provided for @worthGoingBackTo.
  ///
  /// In en, this message translates to:
  /// **'Worth going back to'**
  String get worthGoingBackTo;

  /// No description provided for @worthGoingBackToSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Topics he had, and has not practised since. Longest untouched relative to how much practice they had, first.'**
  String get worthGoingBackToSubtitle;

  /// No description provided for @nothingDueRevisit.
  ///
  /// In en, this message translates to:
  /// **'Nothing due a revisit.'**
  String get nothingDueRevisit;

  /// No description provided for @nothingDueRevisitDetail.
  ///
  /// In en, this message translates to:
  /// **'Every topic with three or more questions in the last {days} days has either been practised recently enough, or is already listed as a weak spot above.'**
  String nothingDueRevisitDetail(int days);

  /// No description provided for @showingLongestUntouched.
  ///
  /// In en, this message translates to:
  /// **'Showing the {limit} longest untouched of {total}.'**
  String showingLongestUntouched(int limit, int total);

  /// No description provided for @daysAgoAndDate.
  ///
  /// In en, this message translates to:
  /// **'{days} ago · {date}'**
  String daysAgoAndDate(String days, String date);

  /// No description provided for @bookedLessons.
  ///
  /// In en, this message translates to:
  /// **'Booked lessons'**
  String get bookedLessons;

  /// No description provided for @bookedLessonsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Signed up for. These are commitments.'**
  String get bookedLessonsSubtitle;

  /// No description provided for @nothingBooked.
  ///
  /// In en, this message translates to:
  /// **'Nothing booked.'**
  String get nothingBooked;

  /// Names the reach of the claim rather than making a bare one: the app only knows about lessons a sync fetched.
  ///
  /// In en, this message translates to:
  /// **'The last sync found no lesson signed up for after now.'**
  String get nothingBookedDetail;

  /// No description provided for @showingSoonest.
  ///
  /// In en, this message translates to:
  /// **'Showing the {limit} soonest of {total}.'**
  String showingSoonest(int limit, int total);

  /// No description provided for @recommendedNotBooked.
  ///
  /// In en, this message translates to:
  /// **'Recommended, not booked'**
  String get recommendedNotBooked;

  /// No description provided for @recommendedNotBookedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'StudyGo suggests these. Nobody has signed up.'**
  String get recommendedNotBookedSubtitle;

  /// No description provided for @nothingRecommended.
  ///
  /// In en, this message translates to:
  /// **'Nothing suggested.'**
  String get nothingRecommended;

  /// Names the reach of the claim, as nothingBookedDetail does, and adds the one cause a parent cannot otherwise see: a suggestion that has simply aged out.
  ///
  /// In en, this message translates to:
  /// **'The last sync found no lesson StudyGo suggests after now. Suggestions disappear once their date passes.'**
  String get nothingRecommendedDetail;

  /// No description provided for @recommendedByStudyGo.
  ///
  /// In en, this message translates to:
  /// **'Recommended by StudyGo, not booked.'**
  String get recommendedByStudyGo;

  /// No description provided for @availableToBook.
  ///
  /// In en, this message translates to:
  /// **'Available to book'**
  String get availableToBook;

  /// No description provided for @availableToBookSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Also on offer for his year. Nobody has signed up and StudyGo has not suggested these.'**
  String get availableToBookSubtitle;

  /// No description provided for @nothingAvailable.
  ///
  /// In en, this message translates to:
  /// **'Nothing else on offer.'**
  String get nothingAvailable;

  /// Names the reach of the claim, as nothingBookedDetail does. "His school year" matters: the catalogue is filtered by the grade and track get_user_data reports.
  ///
  /// In en, this message translates to:
  /// **'The last sync found no other lesson for his school year after now.'**
  String get nothingAvailableDetail;

  /// How long one tutoring session runs. Only the catalogue reports this.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String lessonLength(int minutes);

  /// No description provided for @upcomingInSeries.
  ///
  /// In en, this message translates to:
  /// **'StudyGo counts {count} upcoming in this series; only this one has a time.'**
  String upcomingInSeries(int count);

  /// No description provided for @suggestedPractice.
  ///
  /// In en, this message translates to:
  /// **'Suggested practice'**
  String get suggestedPractice;

  /// No description provided for @suggestedPracticeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Topics StudyGo suggests with no attempt on record, the ones it marks difficult first. Then the chapters it suggests.'**
  String get suggestedPracticeSubtitle;

  /// No description provided for @nothingWaiting.
  ///
  /// In en, this message translates to:
  /// **'Nothing waiting.'**
  String get nothingWaiting;

  /// No description provided for @nothingWaitingDetail.
  ///
  /// In en, this message translates to:
  /// **'StudyGo suggests no chapter, and no topic without an attempt on record.'**
  String get nothingWaitingDetail;

  /// How many of a suggested chapter's topics StudyGo counts as finished. Worded so that no plural depends on the numbers.
  ///
  /// In en, this message translates to:
  /// **'Topics done: {done} of {total}'**
  String topicsDone(int done, int total);

  /// No description provided for @showingOf.
  ///
  /// In en, this message translates to:
  /// **'Showing {limit} of {total}.'**
  String showingOf(int limit, int total);

  /// No description provided for @startingNow.
  ///
  /// In en, this message translates to:
  /// **'Starting now, {date}'**
  String startingNow(String date);

  /// No description provided for @startedAgo.
  ///
  /// In en, this message translates to:
  /// **'Started {minutes} ago, {date}'**
  String startedAgo(String minutes, String date);

  /// No description provided for @inMinutes.
  ///
  /// In en, this message translates to:
  /// **'In {minutes}, {date}'**
  String inMinutes(String minutes, String date);

  /// No description provided for @laterToday.
  ///
  /// In en, this message translates to:
  /// **'Later today, {date}'**
  String laterToday(String date);

  /// No description provided for @tomorrowAt.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow, {date}'**
  String tomorrowAt(String date);

  /// No description provided for @inDays.
  ///
  /// In en, this message translates to:
  /// **'In {days} days, {date}'**
  String inDays(int days, String date);

  /// No description provided for @now.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get now;

  /// No description provided for @minutesLeftOf.
  ///
  /// In en, this message translates to:
  /// **'{remaining} of {estimate} min left'**
  String minutesLeftOf(int remaining, int estimate);

  /// No description provided for @aboutMinutes.
  ///
  /// In en, this message translates to:
  /// **'about {estimate} min'**
  String aboutMinutes(int estimate);

  /// No description provided for @aboutMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'about {remaining} min left'**
  String aboutMinutesLeft(int remaining);

  /// No description provided for @noTimeEstimate.
  ///
  /// In en, this message translates to:
  /// **'no time estimate'**
  String get noTimeEstimate;

  /// The app bar. The launcher already says Voortgang, so the English bar said something different a centimetre away.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get appTitle;

  /// No description provided for @syncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncing;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// First-run screen, once signed in. A text button rather than the filled Sign in: signing in over a session the app holds starts from an empty browser and asks for the password, which is right for another account and a surprise for anyone who pressed it to continue.
  ///
  /// In en, this message translates to:
  /// **'Sign in with another account'**
  String get signInAnotherAccount;

  /// After a push: this app's own bar was met, but Nestwatch judged the work short of every rung it pays on — the two bars disagree. Said because the header has just told the parent there was enough.
  ///
  /// In en, this message translates to:
  /// **'Practice counted, but the PC asks for more before it adds time.'**
  String get earnedTimeBelowThreshold;

  /// After a push: Nestwatch added no minutes (no rung met) but the work met its gate's bar, so the PC is unlocked. Read back from the gate, because the answer to the push is identical to earnedTimeBelowThreshold's.
  ///
  /// In en, this message translates to:
  /// **'Practice counted: the PC is unlocked for today. Extra time takes more practice.'**
  String get earnedTimeGateOpened;

  /// Shown when the child cleared the bar but Nestwatch rejected the pairing itself (401/403). Names re-linking, which is the remedy — distinct from the integration being switched off.
  ///
  /// In en, this message translates to:
  /// **'Practice done, but PC time was not added — link this device to Nestwatch again.'**
  String get earnedTimeNeedsPairing;

  /// Shown when the child cleared the bar but Nestwatch refused because the integration is missing or off. Names the remedy, which is on the PC.
  ///
  /// In en, this message translates to:
  /// **'Practice done, but PC time was not added — switch the StudyGo integration on in Nestwatch.'**
  String get earnedTimeNotConfigured;

  /// Shown when a grant succeeded but the server reported no minutes figure. Says the true thing without inventing a number.
  ///
  /// In en, this message translates to:
  /// **'Earned PC time'**
  String get earnedTimeGrantedUnknown;

  /// A grant for practice that finished before midnight and had never been paid. The minutes land on today because a grant for a past day is not something the wire can express — so the sentence names the day rather than implying the child practised today.
  ///
  /// In en, this message translates to:
  /// **'Yesterday\'s practice earned {minutes} extra minutes on the PC. They have been added to today.'**
  String earnedTimeGrantedYesterday(int minutes);

  /// No description provided for @earnedTimeGrantedYesterdayUnknown.
  ///
  /// In en, this message translates to:
  /// **'Yesterday\'s practice earned extra time on the PC. It has been added to today.'**
  String get earnedTimeGrantedYesterdayUnknown;

  /// Snackbar shown when a practice session just earned bonus PC time on the paired Nestwatch.
  ///
  /// In en, this message translates to:
  /// **'Earned {minutes} minutes of PC time'**
  String earnedTimeGranted(int minutes);

  /// No description provided for @weeklyAim.
  ///
  /// In en, this message translates to:
  /// **'Weekly aim'**
  String get weeklyAim;

  /// Same as earnedTimeProgress, but with the reward the PC reports. Used only when Nestwatch has told this app what the integration grants; otherwise the shorter sentence is used, because the number belongs to the PC and this app must not invent one. States the rule, not a promise about tonight.
  ///
  /// In en, this message translates to:
  /// **'{done} of {needed} questions towards {minutes} minutes of PC time.'**
  String earnedTimeProgressReward(int done, int needed, int minutes);

  /// Pairing screen. The link is correct and the session is valid; the integration behind it is installed but disabled, so every grant is refused. Names the remedy and where it is. Said "switches it on there" until 2026-09-06, which pointed at the PC: the integration runs there, but the on/off toggle is the dashboard's (saveProvider posts {enabled, minutes} to POST /api/providers/{name} from the Integrations card), so a parent could act from the phone they are holding. Third string in this file to name the PC for an action that was always a dashboard one — see nestwatchScopeNoIntegration and nestwatchExplain.
  ///
  /// In en, this message translates to:
  /// **'Linked, but the StudyGo integration is switched off on the PC. Nothing will be added until somebody switches it on under Integrations in Nestwatch.'**
  String get nestwatchScopeSwitchedOff;

  /// Pairing screen. The session is valid but the PC reports no such integration at all — distinct from it being switched off, because the remedy is to add it rather than to enable it. Names the Integrations card because installing is a dashboard action (POST /api/providers/{name}); the label stays English because the Nestwatch dashboard is lang="en". Until 2026-09-06 this string said 'run: nestwatch pair --integration studygo', which mints a credential rather than installing anything — nestwatch's print_pairing doc: a token for an uninstalled name 'grants nothing until the parent installs it from the dashboard'. The remedy contradicted this very description.
  ///
  /// In en, this message translates to:
  /// **'Linked, but that PC has no StudyGo integration installed. Add StudyGo under Integrations in Nestwatch — pairing again will not install it.'**
  String get nestwatchScopeNoIntegration;

  /// Banner on the dashboard when a sync or parse threw. Names the exception type only — never its message, because a sqlite exception can quote a statement parameter holding a raw StudyGo response body.
  ///
  /// In en, this message translates to:
  /// **'The sync did not finish ({type}), so nothing new came in.\n\nDiagnostics, in the settings menu, shows what each step did.'**
  String syncDidNotFinish(String type);

  /// Shown on the cannot-open screen when discarding the unreadable store failed too. Type only, for the same reason as databaseOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'The local copy could not be deleted ({type}).'**
  String localCopyNotDeleted(String type);

  /// Header line, shown only when a Nestwatch is linked and today's practice has not yet reached the bar. Counts only questions that cleared the pace floor, which is why it can be lower than the day's question total; earnedTimeTooFast explains the gap when there is one.
  ///
  /// In en, this message translates to:
  /// **'{done} of {needed} questions towards PC time.'**
  String earnedTimeProgress(int done, int needed);

  /// Appended to earnedTimeProgress when some of today's questions were answered faster than the pace floor allows. Without it the two question counts on the same screen disagree with no explanation.
  ///
  /// In en, this message translates to:
  /// **'{skipped} went too fast to count.'**
  String earnedTimeTooFast(int skipped);

  /// Header line, shown when today's practice has cleared the bar. Says the practice is enough, not that the PC has been told — the grant is reported separately, and claiming delivery here would be a promise this line cannot keep.
  ///
  /// In en, this message translates to:
  /// **'Enough practice for PC time today.'**
  String get earnedTimeReached;

  /// After earnedTimeReached, when the last attempt to tell the PC did not get through. Tried again whenever the app comes forward and after every sync, so it names no remedy.
  ///
  /// In en, this message translates to:
  /// **'The PC has not been reached yet.'**
  String get pcNotReached;

  /// The settings-menu route into the debug shell. Named for what a parent would be looking for rather than for what the screen is: they reach it because an error screen told them to, not because they wanted to debug. The bar it left holds three actions — Sync, Export, Settings — where a fourth tool icon sat beside them looking like an equal.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagnostics;

  /// No description provided for @daysAWeekToAimFor.
  ///
  /// In en, this message translates to:
  /// **'Days a week to aim for'**
  String get daysAWeekToAimFor;

  /// No description provided for @noAim.
  ///
  /// In en, this message translates to:
  /// **'No aim'**
  String get noAim;

  /// No description provided for @openingDatabase.
  ///
  /// In en, this message translates to:
  /// **'Opening the local database…'**
  String get openingDatabase;

  /// The exception TYPE, never its message. A jsonDecode failure quotes the source it choked on, and that source is the stored payload holding a child's own answers.
  ///
  /// In en, this message translates to:
  /// **'The stored practice could not be read ({type}).'**
  String couldNotReadEvents(String type);

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @practiceReport.
  ///
  /// In en, this message translates to:
  /// **'Practice report'**
  String get practiceReport;

  /// No description provided for @nothingToShowYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show yet'**
  String get nothingToShowYet;

  /// No description provided for @firstRunIntro.
  ///
  /// In en, this message translates to:
  /// **'This screen shows practice once it has been fetched. There are two steps, and they only need doing in order the first time:'**
  String get firstRunIntro;

  /// No description provided for @stepSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get stepSignIn;

  /// No description provided for @stepSignInDetail.
  ///
  /// In en, this message translates to:
  /// **'Opens StudyGo\'s own login page. The app never sees the password — it reads the sign-in afterwards.'**
  String get stepSignInDetail;

  /// No description provided for @stepSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get stepSync;

  /// Step 2 of 2 on the first-run screen. There was a step 3, 'Parse — turns the stored responses into the numbers on this screen', and it described something the parent never does: the dashboard's Sync fetches and parses in one press, which is the entire reason StoreRefresh exists. Parse is a button in the debug shell only, and that screen explains itself in its own words. So the sentence was folded into this one rather than moved: a first-run screen that teaches three steps for a two-button app is teaching the app's internals.
  ///
  /// In en, this message translates to:
  /// **'Fetches the practice history and works out the numbers on this screen. The first run takes a few minutes and is paced deliberately; later runs are seconds.'**
  String get stepSyncDetail;

  /// No description provided for @openDebugShell.
  ///
  /// In en, this message translates to:
  /// **'Open Diagnostics'**
  String get openDebugShell;

  /// No description provided for @fetchingFromStudyGo.
  ///
  /// In en, this message translates to:
  /// **'Fetching practice from StudyGo — {elapsed}'**
  String fetchingFromStudyGo(String elapsed);

  /// Cancels a running sync, on the progress strip that appears once one has been going for two seconds. One word because it sits beside a sentence that already says what is happening. Stopping is cooperative and lands at the next request, so it can take a moment on a slow connection; the strip says so rather than pretending the press was instant.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopSync;

  /// Replaces the elapsed line between the press and the run actually ending. Names the wait instead of freezing the button, because an in-flight request still has to come back and a strip that changed nothing would read as a press that missed.
  ///
  /// In en, this message translates to:
  /// **'Stopping after this request—'**
  String get stoppingSync;

  /// Shown after a cancelled run. Says the thing a parent is actually unsure of after pressing Stop mid-fetch: that stopping did not throw away the part that had already downloaded. Deliberately not phrased as a failure — the run is incomplete, but they asked for that, and syncIncomplete would describe their own choice back to them as a fault.
  ///
  /// In en, this message translates to:
  /// **'Sync stopped. What had arrived by then has been kept.'**
  String get syncStopped;

  /// Tooltip and title of the info affordance beside the Streak label. The sentence behind it used to be a paragraph rendered under the streak on every open — the longest text on a phone's first screen, saying the same thing every day, pushing 'Synced 3 hours ago' below the fold. It is an explanation somebody wants once, not a caption they want daily.
  ///
  /// In en, this message translates to:
  /// **'Why the two numbers differ'**
  String get whyStreaksDiffer;

  /// Dismisses an informational dialog that asks nothing. Not 'Not now', which is for an action being declined.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// First line of the shareable week block, so a message says which week it is about whenever it is read. range is '14–20 December 2026'.
  ///
  /// In en, this message translates to:
  /// **'StudyGo practice, {range}'**
  String weekShareHeading(String range);

  /// Heading of the shareable week block, while the week is still running.
  ///
  /// In en, this message translates to:
  /// **'This week so far'**
  String get weekSoFar;

  /// The same heading once the week is over — the block describes whichever week the period cursor is on, which is often not the current one.
  ///
  /// In en, this message translates to:
  /// **'That week'**
  String get weekWhole;

  /// Second sentence of the week block. Takes an already-composed phrase from minutesPhrase rather than a number, so "under a minute" and "no minutes" read correctly instead of arriving as a 0.
  ///
  /// In en, this message translates to:
  /// **'{minutes} in all.'**
  String weekTotalMinutes(String minutes);

  /// Third sentence, and the only one that is a suggestion rather than a count. {topic} is a subject and a topic, "Wiskunde › Breuken": the highest-ranked entry of StandingMetrics.weakSpots, which the focus panel already ranks and shows — so this points at something the app decided elsewhere rather than inventing a rule for one paragraph. Omitted entirely when there is no weak spot, because an empty recommendation is worse than none.
  ///
  /// In en, this message translates to:
  /// **'Worth sitting down with: {topic}.'**
  String weekWorthSittingWith(String topic);

  /// Sends the block's sentences as plain text. The audit's framing: a parent sending a teacher or the other parent one honest paragraph on Sunday. Text rather than the CSV or PDF the export button already offers, which are for a spreadsheet rather than a message.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareThisWeek;

  /// Title of the weekly volume chart. 'Over time' rather than 'trend', which this app reserves for the accuracy panel where a direction is actually computed and qualified in words.
  ///
  /// In en, this message translates to:
  /// **'Practice over time'**
  String get practiceOverTime;

  /// Says the thing a reader cannot see: an absent week is a real zero, not a week the app has no record of. `dailySummaries` is documented as sparse for exactly this reason, so the dense series is built here.
  ///
  /// In en, this message translates to:
  /// **'One bar per week. Weeks with nothing in them are shown as gaps rather than skipped.'**
  String get practiceOverTimeSubtitle;

  /// No description provided for @volumeMinutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get volumeMinutes;

  /// Label for the second of two stacked charts. Two charts rather than two lines on one: minutes and questions are different scales, and a second y-axis is the most reliable way to make a chart say something untrue.
  ///
  /// In en, this message translates to:
  /// **'Questions'**
  String get volumeQuestions;

  /// Read out for the last bar of a weekly chart when that week is still running, e.g. 'Minutes: 40, 25, 10 so far'.
  ///
  /// In en, this message translates to:
  /// **'{value} so far'**
  String volumeSoFar(String value);

  /// No description provided for @notEnoughWeeks.
  ///
  /// In en, this message translates to:
  /// **'Not enough weeks yet.'**
  String get notEnoughWeeks;

  /// Empty state for the volume chart, phrased as what is missing rather than as a fault.
  ///
  /// In en, this message translates to:
  /// **'Two weeks of practice on record is the least that can show a change. One bar is a number, not a shape.'**
  String get notEnoughWeeksDetail;

  /// Dismisses the backup and restore dialogs. Not 'Cancel': this file labels dialog actions by what they do -- see keepIt beside deleteAndStartAgain -- and neither of these dialogs cancels anything, they are simply not done yet.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// Settings menu item, and the confirm button on its dialog. Names the thing rather than the mechanism: not 'Export encrypted database'.
  ///
  /// In en, this message translates to:
  /// **'Back up'**
  String get backUp;

  /// Under Back up in the settings menu: the day of the newest backup kept on this device.
  ///
  /// In en, this message translates to:
  /// **'Last made {date}'**
  String backUpLast(String date);

  /// In place of backUpLast on a Mac, while no backup was ever saved to a folder the parent chose. {button} is saveTo.
  ///
  /// In en, this message translates to:
  /// **'Last made {date}. Not saved with “{button}” yet.'**
  String backUpLastNotSaved(String date, String button);

  /// In place of backUpLast once a backup was saved to a folder the parent chose.
  ///
  /// In en, this message translates to:
  /// **'Saved outside the app on {date}'**
  String backUpSavedOn(String date);

  /// In place of backUpLast when no backup is kept on this device.
  ///
  /// In en, this message translates to:
  /// **'Not made yet'**
  String get backUpNotYet;

  /// The dialog body. Says what it is for and, in the second paragraph, the exact thing a re-sync cannot rebuild, which is the reason a backup is worth the trouble at all.
  ///
  /// In en, this message translates to:
  /// **'Makes a copy of everything this app has recorded, locked with a passphrase you choose. The copy can be opened on another device; this one cannot open it without the passphrase either.\n\nWorth doing before you change phones, reinstall, or reset. A sync afterwards fetches back only what StudyGo still shows. Earlier chapter tests and exercises it no longer shows do not come back, and nor does the record of when this app checked and found nothing had changed.'**
  String get backUpExplain;

  /// No description provided for @passphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get passphrase;

  /// No description provided for @passphraseAgain.
  ///
  /// In en, this message translates to:
  /// **'Type it again'**
  String get passphraseAgain;

  /// Tooltip on the eye button in the backup and restore passphrase fields.
  ///
  /// In en, this message translates to:
  /// **'Show the passphrase'**
  String get showPassphrase;

  /// The same button once the passphrase is showing.
  ///
  /// In en, this message translates to:
  /// **'Hide the passphrase'**
  String get hidePassphrase;

  /// Validation under the second field.
  ///
  /// In en, this message translates to:
  /// **'Those two do not match.'**
  String get passphraseMismatch;

  /// Validation under the first field. Eight rather than a strength meter: the file is one a parent keeps, not a login anybody can hammer at.
  ///
  /// In en, this message translates to:
  /// **'Use at least eight characters.'**
  String get passphraseTooShort;

  /// Under the fields on the backup dialog. Said plainly because it is the one irreversible thing about the feature, and because the app deliberately has no recovery path — see database_key.dart.
  ///
  /// In en, this message translates to:
  /// **'Nothing here can recover this passphrase. Without it the backup cannot be opened, by anyone.'**
  String get passphraseWarning;

  /// Snackbar after a backup went to the share sheet, which does not say where it ended up.
  ///
  /// In en, this message translates to:
  /// **'Backup made. Keep it somewhere you will still have it if this device is gone.'**
  String get backUpDone;

  /// Snackbar after a backup was saved to a folder the parent chose.
  ///
  /// In en, this message translates to:
  /// **'Backup saved. It opens only with the passphrase you chose.'**
  String get backUpSaved;

  /// Snackbar after a backup whose sheet was closed without saving or sharing. {button} is saveTo on a Mac and share on a phone.
  ///
  /// In en, this message translates to:
  /// **'This backup is only inside the app, and is lost if the app is. To keep one elsewhere, back up again and choose “{button}”.'**
  String backUpOnlyInside(String button);

  /// The exception TYPE only, for the reason every other error string in this app gives: a sqlite message can quote a statement parameter, and here that parameter is the passphrase.
  ///
  /// In en, this message translates to:
  /// **'The backup could not be made ({type}).'**
  String backUpFailed(String type);

  /// First-run screen, under the sign-in step, and in the settings menu. Also the confirm button on its dialog, which says what it replaces.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup'**
  String get restore;

  /// No description provided for @restoreExplain.
  ///
  /// In en, this message translates to:
  /// **'Opens a backup made by this app on this or another device. You will need the passphrase it was locked with.\n\nThis replaces everything this app has on this device now. Practice from after the backup comes back with the next sync, as far as StudyGo still shows it. There is no undo.'**
  String get restoreExplain;

  /// By far the likeliest failure, and the only one the parent can act on — so it is told apart from a damaged file rather than folded into one message.
  ///
  /// In en, this message translates to:
  /// **'That passphrase does not open this backup.'**
  String get restoreWrongPassphrase;

  /// The passphrase opened the file and the rest of it cannot be read. Apart from restoreWrongPassphrase, so nobody goes on retyping a passphrase that was right.
  ///
  /// In en, this message translates to:
  /// **'This backup is damaged and cannot be restored. Try another copy of it. Nothing on this device has changed.'**
  String get restoreDamaged;

  /// Anything that is not a wrong passphrase: a file that is not a backup, a damaged one, a disk that is full. TYPE only, as everywhere else.
  ///
  /// In en, this message translates to:
  /// **'That file could not be restored ({type}).'**
  String restoreFailed(String type);

  /// No description provided for @restoreDone.
  ///
  /// In en, this message translates to:
  /// **'Backup restored.'**
  String get restoreDone;

  /// No description provided for @startAgainTitle.
  ///
  /// In en, this message translates to:
  /// **'Start the local copy again?'**
  String get startAgainTitle;

  /// No description provided for @startAgainBody.
  ///
  /// In en, this message translates to:
  /// **'This deletes the copy on this device. It does not touch anything on StudyGo.\n\nA sync afterwards fetches back what StudyGo still shows, which is most of the practice. Earlier chapter tests and exercises it no longer shows do not come back, and nor does the record of when this app checked and found nothing had changed.\n\nThere is no undo.'**
  String get startAgainBody;

  /// No description provided for @keepIt.
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get keepIt;

  /// No description provided for @deleteAndStartAgain.
  ///
  /// In en, this message translates to:
  /// **'Delete and start again'**
  String get deleteAndStartAgain;

  /// No description provided for @cannotBeReadTitle.
  ///
  /// In en, this message translates to:
  /// **'The local copy cannot be read'**
  String get cannotBeReadTitle;

  /// No description provided for @cannotBeReadBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing has happened to the StudyGo account. This app keeps its own copy of what it has fetched, and it is that copy which cannot be read.'**
  String get cannotBeReadBody;

  /// No description provided for @deleteLocalCopy.
  ///
  /// In en, this message translates to:
  /// **'Delete the local copy and start again'**
  String get deleteLocalCopy;

  /// The exception TYPE, never its message: a sqlite exception can quote the statement parameter holding a raw response body.
  ///
  /// In en, this message translates to:
  /// **'The local database could not be opened ({type}).\n\nNothing has been lost from StudyGo — this app keeps its own copy, and the copy is what could not be read. Deleting it and syncing again brings back what StudyGo still shows. If you made a backup, delete the copy and restore the backup instead: it has earlier chapter tests too.'**
  String databaseOpenFailed(String type);

  /// No description provided for @databaseFromNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'This history was saved by a newer version of this app, so this version cannot open it.\n\nNothing is wrong with it. Install the newest version of the app and it opens again.'**
  String get databaseFromNewerVersion;

  /// No description provided for @restoreFromNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'That backup was made by a newer version of this app. Install the newest version, then restore it.'**
  String get restoreFromNewerVersion;

  /// Shown when the device's key store (keychain / Android keystore) refused to hand over the database key. Unlike databaseOpenFailed, the store is intact and a later attempt may succeed, so the screen offers tryAgain first. Deleting after this also resets the key store, which can sign the parent out of StudyGo. The exception TYPE only, never its message.
  ///
  /// In en, this message translates to:
  /// **'The key that unlocks the local copy could not be read ({type}).\n\nThe copy itself has not been touched. This is often temporary: try again, or restart the device first. Deleting the local copy and starting again also works, but it cannot be undone and may ask you to sign in again.'**
  String keystoreUnavailable(String type);

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @finishedAtRight.
  ///
  /// In en, this message translates to:
  /// **'Finished {day} at {time} · {correct} of {total} right'**
  String finishedAtRight(String day, String time, String correct, String total);

  /// No description provided for @answerSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get answerSkipped;

  /// No description provided for @answerRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get answerRight;

  /// No description provided for @answerWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong'**
  String get answerWrong;

  /// No description provided for @theOptions.
  ///
  /// In en, this message translates to:
  /// **'The options:'**
  String get theOptions;

  /// No description provided for @correctAnswer.
  ///
  /// In en, this message translates to:
  /// **'Correct answer'**
  String get correctAnswer;

  /// No description provided for @givenAnswer.
  ///
  /// In en, this message translates to:
  /// **'Given answer'**
  String get givenAnswer;

  /// The title of a finished chapter test in the practice detail, where a topic's title stands otherwise. The chapter is StudyGo's own title.
  ///
  /// In en, this message translates to:
  /// **'Chapter test: {chapter}'**
  String chapterTest(String chapter);

  /// In the settings menu: the days of tests at school, one per chapter.
  ///
  /// In en, this message translates to:
  /// **'Test dates'**
  String get testDates;

  /// No description provided for @testsComingUp.
  ///
  /// In en, this message translates to:
  /// **'Tests coming up'**
  String get testsComingUp;

  /// No description provided for @testsComingUpSubtitle.
  ///
  /// In en, this message translates to:
  /// **'On the dates you entered.'**
  String get testsComingUpSubtitle;

  /// When a test at school is today. Beside 'Tomorrow, 3 Sep' and 'In 6 days, 3 Sep'.
  ///
  /// In en, this message translates to:
  /// **'Today, {date}'**
  String todayAt(String date);

  /// No description provided for @chapterTestNone.
  ///
  /// In en, this message translates to:
  /// **'No chapter test on record.'**
  String get chapterTestNone;

  /// No description provided for @chapterTestDoneOn.
  ///
  /// In en, this message translates to:
  /// **'Chapter test done on {date}.'**
  String chapterTestDoneOn(String date);

  /// No description provided for @whichChapter.
  ///
  /// In en, this message translates to:
  /// **'Which chapter is the test about?'**
  String get whichChapter;

  /// No description provided for @changeTestDate.
  ///
  /// In en, this message translates to:
  /// **'Change the test date'**
  String get changeTestDate;

  /// No description provided for @pickAnotherDay.
  ///
  /// In en, this message translates to:
  /// **'Pick another day'**
  String get pickAnotherDay;

  /// No description provided for @removeTestDate.
  ///
  /// In en, this message translates to:
  /// **'Remove the test date'**
  String get removeTestDate;

  /// Under a topic he gets wrong. Opens every question he was asked on it, the wrong ones unfolded.
  ///
  /// In en, this message translates to:
  /// **'See the questions'**
  String get seeQuestions;

  /// Beside a topic he gets wrong, and under one he practised. Opens StudyGo's own explanation of it.
  ///
  /// In en, this message translates to:
  /// **'What is this topic about?'**
  String get aboutTopic;

  /// No description provided for @topicTextSource.
  ///
  /// In en, this message translates to:
  /// **'StudyGo\'s own explanation.'**
  String get topicTextSource;

  /// No description provided for @topicTextNone.
  ///
  /// In en, this message translates to:
  /// **'StudyGo sent no explanation with this topic.'**
  String get topicTextNone;

  /// No description provided for @topicTextDrawing.
  ///
  /// In en, this message translates to:
  /// **'StudyGo shows pictures with this, which the app does not fetch.'**
  String get topicTextDrawing;

  /// No description provided for @allQuestionsOnTopic.
  ///
  /// In en, this message translates to:
  /// **'All {questions} on this topic'**
  String allQuestionsOnTopic(String questions);

  /// No description provided for @studyGoGraded.
  ///
  /// In en, this message translates to:
  /// **'StudyGo graded it {grade}'**
  String studyGoGraded(String grade);

  /// No description provided for @studyGoGradedTarget.
  ///
  /// In en, this message translates to:
  /// **'StudyGo graded it {grade}, against a target of {target}'**
  String studyGoGradedTarget(String grade, String target);

  /// No description provided for @leftOpenCountedAs.
  ///
  /// In en, this message translates to:
  /// **'Left open for {measured}, counted as {counted}'**
  String leftOpenCountedAs(String measured, String counted);

  /// No description provided for @savedFile.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}'**
  String savedFile(String name);

  /// Under the filename on the sheet that follows an export or a backup. Says the thing that is not obvious and that decides whether the file is any use: the app documents directory is app-private on Android, so nothing else on the phone can open it. Phrased for both platforms because on macOS it is a sandbox container, which is reachable but not where anybody would look.
  ///
  /// In en, this message translates to:
  /// **'It is kept inside this app. Share it to put it somewhere you can reach — on a phone that is the only way out.'**
  String get savedFileReach;

  /// In place of savedFileReach on a Mac, where the app can ask for a folder and the share menu has none.
  ///
  /// In en, this message translates to:
  /// **'This copy is inside the app, in a folder that is hard to find. Save one where you can find it.'**
  String get savedFileSave;

  /// Title of the sheet that follows a CSV or PDF export, in place of savedFile. Not 'saved': an export is written to scratch space and cleared a day later, so nothing keeps it unless it is shared.
  ///
  /// In en, this message translates to:
  /// **'{name} is ready'**
  String exportReady(String name);

  /// Under the filename on the sheet that follows an export, in place of savedFileReach. True of an export and not of a backup: the file is cleared a day later, and a new one costs a tap because it is rebuilt from the store.
  ///
  /// In en, this message translates to:
  /// **'Share it to keep it: the app does not keep exports for long. You can make another at any time.'**
  String get exportReadyReach;

  /// In place of exportReadyReach on a Mac. See savedFileSave.
  ///
  /// In en, this message translates to:
  /// **'Save it to keep it: the app does not keep exports for long. You can make another at any time.'**
  String get exportReadySave;

  /// Button on the file-ready sheet on a Mac. Opens the system's save window, hence the ellipsis.
  ///
  /// In en, this message translates to:
  /// **'Save to…'**
  String get saveTo;

  /// On the file-ready sheet, after the chosen folder refused the file. The sheet stays open.
  ///
  /// In en, this message translates to:
  /// **'It could not be saved there ({type}). Try another place.'**
  String saveFailed(String type);

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @shareSubject.
  ///
  /// In en, this message translates to:
  /// **'StudyGo practice'**
  String get shareSubject;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String exportFailed(String error);

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @thisPeriodAsPdf.
  ///
  /// In en, this message translates to:
  /// **'This {period} as a PDF'**
  String thisPeriodAsPdf(String period);

  /// No description provided for @thisPeriodAsSpreadsheet.
  ///
  /// In en, this message translates to:
  /// **'This {period} as a spreadsheet'**
  String thisPeriodAsSpreadsheet(String period);

  /// No description provided for @everyAttemptAsSpreadsheet.
  ///
  /// In en, this message translates to:
  /// **'Every attempt as a spreadsheet'**
  String get everyAttemptAsSpreadsheet;

  /// No description provided for @reportNoPeriod.
  ///
  /// In en, this message translates to:
  /// **'No period was selected for this export, so there is nothing here to report.'**
  String get reportNoPeriod;

  /// No description provided for @generatedOn.
  ///
  /// In en, this message translates to:
  /// **'Generated on {date}.'**
  String generatedOn(String date);

  /// No description provided for @pageNumber.
  ///
  /// In en, this message translates to:
  /// **'Page {n}'**
  String pageNumber(int n);

  /// No description provided for @reportNothingSynced.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been synced from StudyGo yet, so this page reports what this app has seen, which is nothing. It is not a statement about practice.'**
  String get reportNothingSynced;

  /// No description provided for @reportPeriodNotStarted.
  ///
  /// In en, this message translates to:
  /// **'This {period} has not started yet. Every figure below is zero because nothing has had the chance to happen.'**
  String reportPeriodNotStarted(String period);

  /// No description provided for @reportPeriodNotOver.
  ///
  /// In en, this message translates to:
  /// **'This {period} is not over. The figures below are a running count as at {date}, not a final one.'**
  String reportPeriodNotOver(String period, String date);

  /// No description provided for @reportRecordBeginsLater.
  ///
  /// In en, this message translates to:
  /// **'This app has no record reaching back to the start of this {period}, so the figures below are a floor rather than a count: the record begins on {date}.'**
  String reportRecordBeginsLater(String period, String date);

  /// A subject's accuracy in the PDF, then how many exercises it was spread over: '87% of 30 questions, over 3 exercises'.
  ///
  /// In en, this message translates to:
  /// **'{figure}, over {exercises}'**
  String acrossExercises(String figure, String exercises);

  /// No description provided for @reportTrendMeasuredFrom.
  ///
  /// In en, this message translates to:
  /// **'Measured from the day this report was taken, not from the period above.'**
  String get reportTrendMeasuredFrom;

  /// No description provided for @reportStreakNotSynced.
  ///
  /// In en, this message translates to:
  /// **'StudyGo\'s own count has not been synced.'**
  String get reportStreakNotSynced;

  /// No description provided for @reportStreakNone.
  ///
  /// In en, this message translates to:
  /// **'StudyGo counts no streak.'**
  String get reportStreakNone;

  /// No description provided for @reportStreakWeeks.
  ///
  /// In en, this message translates to:
  /// **'StudyGo counts {weeks}.'**
  String reportStreakWeeks(String weeks);

  /// Under the streak in the PDF. {when} is a timestamp rather than an age, because a page read months later outlives '3 hours ago'.
  ///
  /// In en, this message translates to:
  /// **'StudyGo\'s count, from a snapshot taken {when}.'**
  String reportStreakSnapshot(String when);

  /// No description provided for @sectionPractice.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get sectionPractice;

  /// No description provided for @figureTimePractised.
  ///
  /// In en, this message translates to:
  /// **'Time practised'**
  String get figureTimePractised;

  /// No description provided for @figureExercisesFinished.
  ///
  /// In en, this message translates to:
  /// **'Exercises finished'**
  String get figureExercisesFinished;

  /// No description provided for @figureQuestionsAttempted.
  ///
  /// In en, this message translates to:
  /// **'Questions attempted'**
  String get figureQuestionsAttempted;

  /// No description provided for @figureOfThose.
  ///
  /// In en, this message translates to:
  /// **'Of those'**
  String get figureOfThose;

  /// No description provided for @figureAccuracy.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get figureAccuracy;

  /// No description provided for @figureTopicsPractised.
  ///
  /// In en, this message translates to:
  /// **'Topics practised'**
  String get figureTopicsPractised;

  /// No description provided for @figureChaptersTouched.
  ///
  /// In en, this message translates to:
  /// **'Chapters touched'**
  String get figureChaptersTouched;

  /// No description provided for @comparedWithRange.
  ///
  /// In en, this message translates to:
  /// **'Compared with {range}'**
  String comparedWithRange(String range);

  /// No description provided for @sectionStreak.
  ///
  /// In en, this message translates to:
  /// **'Streak'**
  String get sectionStreak;

  /// No description provided for @lastPractisedOn.
  ///
  /// In en, this message translates to:
  /// **'Last practised on {date}.'**
  String lastPractisedOn(String date);

  /// No description provided for @sectionAccuracyBySubjectPeriod.
  ///
  /// In en, this message translates to:
  /// **'Accuracy by subject, in this period'**
  String get sectionAccuracyBySubjectPeriod;

  /// No description provided for @noSubjectInPeriod.
  ///
  /// In en, this message translates to:
  /// **'No subject has practice on record in this period.'**
  String get noSubjectInPeriod;

  /// No description provided for @sectionAccuracyTrend.
  ///
  /// In en, this message translates to:
  /// **'Accuracy trend'**
  String get sectionAccuracyTrend;

  /// No description provided for @sectionWeakSpots.
  ///
  /// In en, this message translates to:
  /// **'Weak spots'**
  String get sectionWeakSpots;

  /// No description provided for @nothingFlaggedFull.
  ///
  /// In en, this message translates to:
  /// **'Nothing flagged. No topic has a wrong or skipped answer on record that a later clean attempt has not already cleared.'**
  String get nothingFlaggedFull;

  /// No description provided for @sectionUpcomingLessons.
  ///
  /// In en, this message translates to:
  /// **'Upcoming lessons'**
  String get sectionUpcomingLessons;

  /// No description provided for @upcomingLessonsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What StudyGo had on the calendar when this report was taken.'**
  String get upcomingLessonsSubtitle;

  /// No description provided for @noLessonsScheduled.
  ///
  /// In en, this message translates to:
  /// **'No lessons scheduled. The last sync found nothing booked or recommended after that point.'**
  String get noLessonsScheduled;

  /// No description provided for @practisedOnThisDay.
  ///
  /// In en, this message translates to:
  /// **'Practised on this day.'**
  String get practisedOnThisDay;

  /// No description provided for @noPracticeOnThisDay.
  ///
  /// In en, this message translates to:
  /// **'No finished exercise on this day.'**
  String get noPracticeOnThisDay;

  /// No description provided for @practisedInThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Practised in this week.'**
  String get practisedInThisWeek;

  /// No description provided for @noPracticeInThisWeek.
  ///
  /// In en, this message translates to:
  /// **'No finished exercise in this week.'**
  String get noPracticeInThisWeek;

  /// No description provided for @practisedInThisMonth.
  ///
  /// In en, this message translates to:
  /// **'Practised in this month.'**
  String get practisedInThisMonth;

  /// No description provided for @noPracticeInThisMonth.
  ///
  /// In en, this message translates to:
  /// **'No finished exercise in this month.'**
  String get noPracticeInThisMonth;

  /// No description provided for @reportTitleDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily report'**
  String get reportTitleDaily;

  /// No description provided for @reportTitleWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly report'**
  String get reportTitleWeekly;

  /// No description provided for @reportTitleMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly report'**
  String get reportTitleMonthly;

  /// No description provided for @notMeasured.
  ///
  /// In en, this message translates to:
  /// **'not measured, no questions answered'**
  String get notMeasured;

  /// No description provided for @theNextDay.
  ///
  /// In en, this message translates to:
  /// **'the next day, {date}'**
  String theNextDay(String date);

  /// No description provided for @inDaysLower.
  ///
  /// In en, this message translates to:
  /// **'in {days} days, {date}'**
  String inDaysLower(int days, String date);

  /// The PDF's own metadata title, which describes the content. `appName` names the software and stays Voortgang.
  ///
  /// In en, this message translates to:
  /// **'StudyGo practice report'**
  String get pdfDocumentTitle;

  /// The unit under a large figure, always plural: it labels the tile rather than agreeing with the number.
  ///
  /// In en, this message translates to:
  /// **'minutes'**
  String get unitMinutes;

  /// No description provided for @unitQuestions.
  ///
  /// In en, this message translates to:
  /// **'questions'**
  String get unitQuestions;

  /// No description provided for @trendWindow.
  ///
  /// In en, this message translates to:
  /// **'{days} days to {end}, against the {days} before'**
  String trendWindow(int days, String end);

  /// Tooltip for the app-bar menu holding the aim, the language and the PC-time link.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// App-bar tooltip and dialog title for the Nestwatch link.
  ///
  /// In en, this message translates to:
  /// **'PC time'**
  String get nestwatchTitle;

  /// Dialog body explaining what linking does. States plainly that the reward is set on the PC, not here. Named the CLI (nestwatch pair --integration studygo) until nestwatch f6ce83d shipped POST /api/providers/{name}/pair on 2026-09-06 — before that a parent had to walk to the child's PC and open an administrator console, which their own route doc calls the reason the feature went unused. Integrations and Pair stay English in every locale: their dashboard is lang="en".
  ///
  /// In en, this message translates to:
  /// **'When enough practice is done, this app can add PC time on the computer Nestwatch is watching. Nestwatch decides how many minutes. In Nestwatch, open Integrations and press Pair on the StudyGo row. A plain pairing link is meant for the dashboard app and would give this app far more access than it needs.'**
  String get nestwatchExplain;

  /// Label for the field taking the https://.../p/TOKEN#fp=... pairing link.
  ///
  /// In en, this message translates to:
  /// **'Paste the integration link'**
  String get nestwatchPasteLink;

  /// Button that redeems the pasted pairing link.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get nestwatchLink;

  /// Button that forgets the paired Nestwatch.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get nestwatchUnlink;

  /// Shown when a Nestwatch is already paired.
  ///
  /// In en, this message translates to:
  /// **'Linked to {authority}'**
  String nestwatchLinked(String authority);

  /// Shown when no pairing exists.
  ///
  /// In en, this message translates to:
  /// **'Not linked to a Nestwatch yet'**
  String get nestwatchNotLinked;

  /// Error when the pasted text is not a complete pairing link. Names the fragment because dropping it is the likely mistake.
  ///
  /// In en, this message translates to:
  /// **'That does not look like a Nestwatch link. Copy the whole line, including the part after the #.'**
  String get nestwatchBadLink;

  /// Error when the token was rejected or unreachable.
  ///
  /// In en, this message translates to:
  /// **'Nestwatch did not accept that link. They expire after 15 minutes and work once — ask it for a new one.'**
  String get nestwatchLinkRefused;

  /// Confirmation after a successful pairing.
  ///
  /// In en, this message translates to:
  /// **'Linked. PC time will be added after enough practice.'**
  String get nestwatchLinkedNow;

  /// Shown when a pasted link pairs successfully but turns out to carry the wrong scope, so nothing is saved. Names the same dashboard route as nestwatchExplain; see that key for why the CLI wording was dropped. Distinct from nestwatchScopeNoIntegration, whose remedy is to INSTALL the integration rather than to pair with it.
  ///
  /// In en, this message translates to:
  /// **'That link was not made for this app. In Nestwatch, open Integrations and press Pair on the StudyGo row — a dashboard link would give this app far more access than adding PC time needs.'**
  String get nestwatchLinkWrongScope;

  /// Pairing health line when the server confirms this app's own integration scope.
  ///
  /// In en, this message translates to:
  /// **'Checked: this link may only add PC time.'**
  String get nestwatchScopeVerified;

  /// Pairing health line when the scope check could not run — an older Nestwatch, which has nothing to say about it.
  ///
  /// In en, this message translates to:
  /// **'Could not check what this link may do just now.'**
  String get nestwatchScopeUnknown;

  /// Pairing health line when nothing answered at the address in the link. Being off, or away from home, is ordinary; an address the router gave to something else is not, and nothing else says so.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the PC just now. If it is on, its address may have changed: unlink, then link again.'**
  String get nestwatchScopeUnreached;

  /// Pairing health line when the stored session is no longer recognised.
  ///
  /// In en, this message translates to:
  /// **'The PC no longer accepts this link. Unlink, then link again to keep earning PC time.'**
  String get nestwatchScopeLapsed;

  /// Pairing health line when the pairing row exists but this device's keychain has no session cookie for it — after restoring a backup on another device, or a keychain that lost it. Not nestwatchScopeLapsed: the PC has refused nothing.
  ///
  /// In en, this message translates to:
  /// **'This device no longer holds the key for this link, so it cannot add PC time. Unlink, then link again.'**
  String get nestwatchLinkKeyMissing;

  /// Pairing health line when a stored pairing turns out to carry a scope that is not this app's.
  ///
  /// In en, this message translates to:
  /// **'This is the wrong kind of link: it gives this app more access than adding PC time needs. Unlink, then link again with the integration link.'**
  String get nestwatchScopeWrong;

  /// Label for the practice threshold setting.
  ///
  /// In en, this message translates to:
  /// **'Questions needed each day'**
  String get nestwatchQuestionsNeeded;

  /// Tooltip on the stepper's minus button. Says what pressing it does rather than restating the number on it: the tooltip is what a screen reader announces, and "minus five" names a quantity without naming the action.
  ///
  /// In en, this message translates to:
  /// **'{count} fewer questions'**
  String nestwatchFewerQuestions(int count);

  /// Tooltip on the stepper's plus button. See nestwatchFewerQuestions.
  ///
  /// In en, this message translates to:
  /// **'{count} more questions'**
  String nestwatchMoreQuestions(int count);

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// The default. Named as a choice rather than shown as an absence, the same way 'No aim' is.
  ///
  /// In en, this message translates to:
  /// **'Follow the device'**
  String get languageFollowDevice;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageDutch.
  ///
  /// In en, this message translates to:
  /// **'Dutch'**
  String get languageDutch;

  /// The practice-detail screen when the chosen period holds no finished exercise.
  ///
  /// In en, this message translates to:
  /// **'No exercises finished in this period.'**
  String get noExercisesInPeriod;

  /// Named rather than silently omitted: a topic whose second exercise failed to fetch would otherwise show one exercise and look complete.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One other exercise on this topic has not had its questions fetched, so it is not listed.} other{{count} other exercises on this topic have not had their questions fetched, so they are not listed.}}'**
  String otherExercisesNotFetched(int count);

  /// Stands where a topic's title would, for the questions of a chapter test at which StudyGo names no topic.
  ///
  /// In en, this message translates to:
  /// **'Topic not named'**
  String get topicNotNamed;

  /// Under the count on the questions screen, when StudyGo's own right and wrong counts do not match the marks on its answers. A question with several right answers can be half right.
  ///
  /// In en, this message translates to:
  /// **'The count is StudyGo\'s own. The answers below add up differently, and StudyGo does not say at which question.'**
  String get answersAddUpDifferently;

  /// No description provided for @questionsNotFetched.
  ///
  /// In en, this message translates to:
  /// **'The questions for this topic have not been fetched yet. Sync again and they will appear here.'**
  String get questionsNotFetched;

  /// No description provided for @hideHisAnswer.
  ///
  /// In en, this message translates to:
  /// **'Hide his answer'**
  String get hideHisAnswer;

  /// Opens one question: all of it, the options, his answer and the right one. The first line of the question is always shown.
  ///
  /// In en, this message translates to:
  /// **'Show his answer'**
  String get showHisAnswer;

  /// No description provided for @questionTextNotKept.
  ///
  /// In en, this message translates to:
  /// **'The question itself was not kept when this was last read. Sync once and it will be recovered from what is already stored.'**
  String get questionTextNotKept;

  /// No description provided for @answeredNothingSkipped.
  ///
  /// In en, this message translates to:
  /// **'nothing — this one was skipped'**
  String get answeredNothingSkipped;

  /// A drawing question carries no text answer. Named rather than left blank, which would read as an empty answer.
  ///
  /// In en, this message translates to:
  /// **'by drawing, so there is no text to show'**
  String get answeredByDrawing;

  /// No description provided for @givenSuffix.
  ///
  /// In en, this message translates to:
  /// **'· given'**
  String get givenSuffix;

  /// No description provided for @signInToStudyGo.
  ///
  /// In en, this message translates to:
  /// **'Sign in to StudyGo'**
  String get signInToStudyGo;

  /// Shown when a parent presses "I've signed in" while the page still holds the session StudyGo already refused or that has expired.
  ///
  /// In en, this message translates to:
  /// **'That is the sign-in that ran out. Sign in on this page first.'**
  String get loginStillExpired;

  /// No description provided for @loginNothingYet.
  ///
  /// In en, this message translates to:
  /// **'Not signed in yet. Sign in on this page first.'**
  String get loginNothingYet;

  /// The manual fallback for a session not picked up automatically. Named for what the parent has done rather than for the mechanism — it read 'Capture cookies now'.
  ///
  /// In en, this message translates to:
  /// **'I\'ve signed in'**
  String get iHaveSignedIn;

  /// No description provided for @doneSigningIn.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneSigningIn;

  /// Confirms the session was picked up. The page deliberately stays open so endpoints can be observed, which left a parent with no sign that anything had happened.
  ///
  /// In en, this message translates to:
  /// **'Signed in. You can close this page.'**
  String get sessionCaptured;

  /// Shown where a question's body carried an image. The image is deliberately not fetched — that would be a fresh request against StudyGo for every question a parent opens.
  ///
  /// In en, this message translates to:
  /// **'This question included a drawing, which the app does not fetch. StudyGo shows it in full.'**
  String get questionIncludedDrawing;

  /// A keystore fault, which otherwise looks exactly like never having signed in. The exception TYPE only, never its message: the session store decodes stored JSON, so a FormatException there quotes the token itself. Named the Mac until 2026-09-09 and was shown on Android too, where there is no keychain: flutter_secure_storage is Keystore-backed there, an AES key wrapped by an RSA key. Device-neutral rather than two strings behind Platform.isMacOS, because the remedy is identical on both and the app already calls it secure storage in main.dart.
  ///
  /// In en, this message translates to:
  /// **'The saved sign-in could not be read from this device\'s secure storage ({type}).\n\nSigning in again may fix it. If it keeps happening, the storage itself is refusing — nothing has been lost from StudyGo.'**
  String sessionCouldNotBeRead(String type);

  /// The write side of sessionCouldNotBeRead, and a different remedy: nothing is broken now, so the message must not send a parent to sign in again — they just did, and it worked. What it has to say is that the session is memory-only, because the symptom (being asked to sign in on every launch) otherwise looks like the app losing the session for no reason. The exception TYPE only, for the reason sessionCouldNotBeRead gives.
  ///
  /// In en, this message translates to:
  /// **'Signed in, but the sign-in could not be stored in this device\'s secure storage ({type}).\n\nSyncing works until the app closes. After that it will ask you to sign in again, every time, until the storage accepts it.'**
  String sessionCouldNotBeSaved(String type);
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
