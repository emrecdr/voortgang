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

  @override
  String countAttempts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pogingen',
      one: '1 poging',
    );
    return '$_temp0';
  }

  @override
  String countDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dagen',
      one: '1 dag',
    );
    return '$_temp0';
  }

  @override
  String countExercises(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count oefeningen',
      one: '1 oefening',
    );
    return '$_temp0';
  }

  @override
  String countHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uur',
      one: '1 uur',
    );
    return '$_temp0';
  }

  @override
  String countMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuten',
      one: '1 minuut',
    );
    return '$_temp0';
  }

  @override
  String countQuestions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vragen',
      one: '1 vraag',
    );
    return '$_temp0';
  }

  @override
  String countSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconden',
      one: '1 seconde',
    );
    return '$_temp0';
  }

  @override
  String countSessions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sessies',
      one: '1 sessie',
    );
    return '$_temp0';
  }

  @override
  String countTopics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count onderwerpen',
      one: '1 onderwerp',
    );
    return '$_temp0';
  }

  @override
  String get noMinutes => 'geen minuten';

  @override
  String get underAMinute => 'minder dan een minuut';

  @override
  String get noTime => 'geen tijd';

  @override
  String hoursAndMinutes(String hours, String minutes) {
    return '$hours $minutes';
  }

  @override
  String upFrom(String before) {
    return 'meer dan $before';
  }

  @override
  String downFrom(String before) {
    return 'minder dan $before';
  }

  @override
  String sameAs(String before) {
    return 'hetzelfde als $before';
  }

  @override
  String get against => 'tegenover';

  @override
  String get noBaselineNoRecord =>
      'Er is nog niets opgehaald, dus er valt niets te vergelijken.';

  @override
  String noBaselineStillRunning(String range) {
    return '$range is nog niet geweest, dus er valt niets te vergelijken.';
  }

  @override
  String noBaselineRecordBeginsLater(String range) {
    return 'Deze app heeft geen gegevens die tot $range teruggaan, dus er valt niets te vergelijken.';
  }

  @override
  String get cappedTimeOne =>
      'Eén oefening stond veel langer open dan eraan gewerkt is; die tijd is op een aannemelijk maximum gezet.';

  @override
  String cappedTimeMany(int count) {
    return '$count oefeningen stonden veel langer open dan eraan gewerkt is; die tijd is op een aannemelijk maximum gezet.';
  }

  @override
  String get cappedTimeNamesOne =>
      ' Wat StudyGo meldde staat er hieronder naast.';

  @override
  String get cappedTimeNamesMany =>
      ' Wat StudyGo meldde staat hieronder bij elk ervan.';

  @override
  String questionNumbered(int id) {
    return 'Vraag $id';
  }

  @override
  String get underASecondPerAnswer => 'minder dan een seconde per antwoord';

  @override
  String perCorrectAnswer(String time) {
    return '$time per goed antwoord';
  }

  @override
  String get justNow => 'zojuist';

  @override
  String ago(String span) {
    return '$span geleden';
  }

  @override
  String get noQuestionsAttempted => 'geen vragen gemaakt';

  @override
  String percentOfQuestions(String percent, String questions) {
    return '$percent van $questions';
  }

  @override
  String trendPair(String recent, String direction, String previous) {
    return '$recent, $direction $previous';
  }

  @override
  String get notEnoughPractice => 'Te weinig geoefend om iets te zeggen.';

  @override
  String get noClearDirection =>
      'Geen duidelijke richting bij deze hoeveelheid oefening.';

  @override
  String noPracticeToCompare(String range) {
    return 'In $range is helemaal niet geoefend, dus er valt niets te vergelijken.';
  }

  @override
  String tooLittlePracticeToCompare(String range) {
    return 'In $range is te weinig geoefend om mee te vergelijken.';
  }

  @override
  String noPracticeInWindow(int days, String end) {
    return 'Niet geoefend in de $days dagen tot $end.';
  }

  @override
  String attemptsOverQuestions(
    String attempts,
    String questions,
    int days,
    String end,
  ) {
    return '$attempts over $questions in de $days dagen tot $end.';
  }

  @override
  String get streakNoRun => 'Geen reeks in de oefeningen die deze app ziet';

  @override
  String streakRun(String days) {
    return '$days in de oefeningen die deze app ziet';
  }

  @override
  String get divergenceUnknown =>
      'De telling van StudyGo is nog niet opgehaald, dus er valt niets mee te vergelijken.';

  @override
  String get divergenceAgreeNoRun =>
      'StudyGo is het ermee eens dat er geen reeks loopt.';

  @override
  String get divergenceAgree => 'De telling van StudyGo komt hiermee overeen.';

  @override
  String divergenceUnseen(String days) {
    return 'Het verschil van $days is oefenen buiten de oefeningen om — woordenlijsten, live battles — dat deze app niet ziet.';
  }

  @override
  String get divergenceUnexplained =>
      'Deze app telt meer dagen dan StudyGo, en oefenen dat de app niet ziet verklaart dat niet. Misschien is de telling van StudyGo verouderd, of eindigt hun dag op een ander tijdstip.';

  @override
  String get directionUp => 'meer dan';

  @override
  String get directionDown => 'minder dan';
}
