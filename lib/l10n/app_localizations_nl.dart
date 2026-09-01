// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get thisWeek => 'DEZE WEEK';

  @override
  String get streak => 'REEKS';

  @override
  String goalHeadline(int practised, int target) {
    return '$practised van $target dagen';
  }

  @override
  String get goalCounted => 'Dagen deze week met een afgeronde oefening';

  @override
  String goalWeekOver(String counted) {
    return '$counted. De week is voorbij.';
  }

  @override
  String goalOutOfReach(String counted, String left, int target) {
    return '$counted. Nog $left, en dat haalt de $target niet.';
  }

  @override
  String goalDaysLeft(String counted, String left) {
    return '$counted. Nog $left.';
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
      other: 'Tot nu toe op $count dagen geoefend.',
      one: 'Tot nu toe op 1 dag geoefend.',
      zero: 'Deze week nog geen afgeronde oefening.',
    );
    return '$_temp0';
  }

  @override
  String practiceWeekSummaryOver(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Op $count dagen geoefend.',
      one: 'Op 1 dag geoefend.',
      zero: 'Deze week geen afgeronde oefening.',
    );
    return '$_temp0';
  }

  @override
  String get practiceWeekLabelNone => 'Oefenen deze week: nog niet.';

  @override
  String practiceWeekLabelOne(String day) {
    return 'Deze week geoefend op $day.';
  }

  @override
  String practiceWeekLabelMany(String days, String last) {
    return 'Deze week geoefend op $days en $last.';
  }

  @override
  String days(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dagen',
      one: '1 dag',
    );
    return '$_temp0';
  }

  @override
  String get weekday1 => 'maandag';

  @override
  String get weekday2 => 'dinsdag';

  @override
  String get weekday3 => 'woensdag';

  @override
  String get weekday4 => 'donderdag';

  @override
  String get weekday5 => 'vrijdag';

  @override
  String get weekday6 => 'zaterdag';

  @override
  String get weekday7 => 'zondag';

  @override
  String get monthShort1 => 'jan';

  @override
  String get monthShort2 => 'feb';

  @override
  String get monthShort3 => 'mrt';

  @override
  String get monthShort4 => 'apr';

  @override
  String get monthShort5 => 'mei';

  @override
  String get monthShort6 => 'jun';

  @override
  String get monthShort7 => 'jul';

  @override
  String get monthShort8 => 'aug';

  @override
  String get monthShort9 => 'sep';

  @override
  String get monthShort10 => 'okt';

  @override
  String get monthShort11 => 'nov';

  @override
  String get monthShort12 => 'dec';

  @override
  String get monthFull1 => 'januari';

  @override
  String get monthFull2 => 'februari';

  @override
  String get monthFull3 => 'maart';

  @override
  String get monthFull4 => 'april';

  @override
  String get monthFull5 => 'mei';

  @override
  String get monthFull6 => 'juni';

  @override
  String get monthFull7 => 'juli';

  @override
  String get monthFull8 => 'augustus';

  @override
  String get monthFull9 => 'september';

  @override
  String get monthFull10 => 'oktober';

  @override
  String get monthFull11 => 'november';

  @override
  String get monthFull12 => 'december';

  @override
  String get today => 'vandaag';

  @override
  String get yesterday => 'gisteren';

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
    return 'op $day';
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
