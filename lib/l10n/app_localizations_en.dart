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
}
