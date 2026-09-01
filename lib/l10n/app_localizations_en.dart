// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get thisWeek => 'THIS WEEK';

  @override
  String get streak => 'STREAK';

  @override
  String goalHeadline(int practised, int target) {
    return '$practised of $target days';
  }

  @override
  String get goalCounted => 'Days this week with a finished exercise';

  @override
  String goalWeekOver(String counted) {
    return '$counted. The week is over.';
  }

  @override
  String goalOutOfReach(String counted, String left, int target) {
    return '$counted. $left left, which cannot reach $target.';
  }

  @override
  String goalDaysLeft(String counted, String left) {
    return '$counted. $left left.';
  }

  @override
  String goalMet(String counted) {
    return '$counted.';
  }

  @override
  String practiceWeekSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Practised on $count days so far.',
      one: 'Practised on 1 day so far.',
      zero: 'No finished exercise yet this week.',
    );
    return '$_temp0';
  }

  @override
  String practiceWeekSummaryOver(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Practised on $count days.',
      one: 'Practised on 1 day.',
      zero: 'No finished exercise this week.',
    );
    return '$_temp0';
  }

  @override
  String get practiceWeekLabelNone => 'Practice this week: none yet.';

  @override
  String practiceWeekLabelOne(String day) {
    return 'Practised this week on $day.';
  }

  @override
  String practiceWeekLabelMany(String days, String last) {
    return 'Practised this week on $days and $last.';
  }

  @override
  String days(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get weekday1 => 'Monday';

  @override
  String get weekday2 => 'Tuesday';

  @override
  String get weekday3 => 'Wednesday';

  @override
  String get weekday4 => 'Thursday';

  @override
  String get weekday5 => 'Friday';

  @override
  String get weekday6 => 'Saturday';

  @override
  String get weekday7 => 'Sunday';

  @override
  String get monthShort1 => 'Jan';

  @override
  String get monthShort2 => 'Feb';

  @override
  String get monthShort3 => 'Mar';

  @override
  String get monthShort4 => 'Apr';

  @override
  String get monthShort5 => 'May';

  @override
  String get monthShort6 => 'Jun';

  @override
  String get monthShort7 => 'Jul';

  @override
  String get monthShort8 => 'Aug';

  @override
  String get monthShort9 => 'Sep';

  @override
  String get monthShort10 => 'Oct';

  @override
  String get monthShort11 => 'Nov';

  @override
  String get monthShort12 => 'Dec';

  @override
  String get monthFull1 => 'January';

  @override
  String get monthFull2 => 'February';

  @override
  String get monthFull3 => 'March';

  @override
  String get monthFull4 => 'April';

  @override
  String get monthFull5 => 'May';

  @override
  String get monthFull6 => 'June';

  @override
  String get monthFull7 => 'July';

  @override
  String get monthFull8 => 'August';

  @override
  String get monthFull9 => 'September';

  @override
  String get monthFull10 => 'October';

  @override
  String get monthFull11 => 'November';

  @override
  String get monthFull12 => 'December';

  @override
  String get today => 'today';

  @override
  String get yesterday => 'yesterday';

  @override
  String dayMonth(int day, String month) {
    return '$day $month';
  }

  @override
  String dayMonthYear(int day, String month, int year) {
    return '$day $month $year';
  }

  @override
  String onDay(String day) {
    return 'on $day';
  }

  @override
  String rangeSameMonth(int firstDay, String last) {
    return '$firstDay–$last';
  }

  @override
  String rangeAcrossMonths(String first, String last) {
    return '$first – $last';
  }

  @override
  String countAttempts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attempts',
      one: '1 attempt',
    );
    return '$_temp0';
  }

  @override
  String countDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String countExercises(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count exercises',
      one: '1 exercise',
    );
    return '$_temp0';
  }

  @override
  String countHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String countMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String countQuestions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count questions',
      one: '1 question',
    );
    return '$_temp0';
  }

  @override
  String countSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconds',
      one: '1 second',
    );
    return '$_temp0';
  }

  @override
  String countSessions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sessions',
      one: '1 session',
    );
    return '$_temp0';
  }

  @override
  String countTopics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count topics',
      one: '1 topic',
    );
    return '$_temp0';
  }

  @override
  String get noMinutes => 'no minutes';

  @override
  String get underAMinute => 'under a minute';

  @override
  String get noTime => 'no time';

  @override
  String hoursAndMinutes(String hours, String minutes) {
    return '$hours $minutes';
  }

  @override
  String upFrom(String before) {
    return 'up from $before';
  }

  @override
  String downFrom(String before) {
    return 'down from $before';
  }

  @override
  String sameAs(String before) {
    return 'the same as $before';
  }

  @override
  String get against => 'against';

  @override
  String get noBaselineNoRecord =>
      'Nothing has been synced yet, so there is nothing to compare with.';

  @override
  String noBaselineStillRunning(String range) {
    return '$range has not happened yet, so there is nothing to compare with.';
  }

  @override
  String noBaselineRecordBeginsLater(String range) {
    return 'This app has no record reaching back to $range, so there is nothing to compare with.';
  }

  @override
  String get cappedTimeOne =>
      'One exercise was left open far longer than it was worked on; its time is counted at a plausible maximum.';

  @override
  String cappedTimeMany(int count) {
    return '$count exercises were left open far longer than they were worked on; their time is counted at a plausible maximum.';
  }

  @override
  String get cappedTimeNamesOne =>
      ' What StudyGo reported is shown beside it below.';

  @override
  String get cappedTimeNamesMany =>
      ' What StudyGo reported is shown beside each below.';

  @override
  String questionNumbered(int id) {
    return 'Question $id';
  }

  @override
  String get underASecondPerAnswer => 'under a second per answer';

  @override
  String perCorrectAnswer(String time) {
    return '$time per correct answer';
  }

  @override
  String get justNow => 'just now';

  @override
  String ago(String span) {
    return '$span ago';
  }

  @override
  String get noQuestionsAttempted => 'no questions attempted';

  @override
  String percentOfQuestions(String percent, String questions) {
    return '$percent of $questions';
  }

  @override
  String trendPair(String recent, String direction, String previous) {
    return '$recent, $direction $previous';
  }

  @override
  String get notEnoughPractice => 'Not enough practice to say.';

  @override
  String get noClearDirection => 'No clear direction at this much practice.';

  @override
  String noPracticeToCompare(String range) {
    return 'No practice at all in $range to compare with.';
  }

  @override
  String tooLittlePracticeToCompare(String range) {
    return 'Too little practice in $range to compare with.';
  }

  @override
  String noPracticeInWindow(int days, String end) {
    return 'No practice in the $days days to $end.';
  }

  @override
  String attemptsOverQuestions(
    String attempts,
    String questions,
    int days,
    String end,
  ) {
    return '$attempts over $questions in the $days days to $end.';
  }

  @override
  String get streakNoRun => 'No run in the exercises this app can see';

  @override
  String streakRun(String days) {
    return '$days in the exercises this app can see';
  }

  @override
  String get divergenceUnknown =>
      'StudyGo\'s own count has not been synced, so there is nothing to compare this with.';

  @override
  String get divergenceAgreeNoRun => 'StudyGo agrees there is no run going.';

  @override
  String get divergenceAgree => 'StudyGo\'s count agrees with this one.';

  @override
  String divergenceUnseen(String days) {
    return 'The $days of difference is practice outside exercises — word lists, live battles — which this app cannot see.';
  }

  @override
  String get divergenceUnexplained =>
      'This app counts more days than StudyGo does, which practice it cannot see does not explain. StudyGo\'s count may be out of date, or their day may end at a different hour.';

  @override
  String get directionUp => 'up from';

  @override
  String get directionDown => 'down from';
}
