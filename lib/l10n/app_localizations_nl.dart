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
  String goalNoDaysLeft(String counted) {
    return '$counted. Deze week zijn er geen dagen meer over.';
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
  String countWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weken',
      one: '1 week',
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
  String againstYesterday(String before) {
    return 'tegenover $before gisteren';
  }

  @override
  String againstLastWeek(String before) {
    return 'tegenover $before in heel vorige week';
  }

  @override
  String againstLastMonth(String before) {
    return 'tegenover $before in heel vorige maand';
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
  String noBaselineNotChecked(String range) {
    return 'Deze app heeft $range nog niet helemaal opgehaald, dus er valt niets te vergelijken.';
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
  String get streaksExplained =>
      'StudyGo telt weken waarin is geoefend, ook op manieren die deze app niet ziet, zoals woordenlijsten. Deze app telt dagen op rij met een afgemaakte oefening.';

  @override
  String get directionUp => 'meer dan';

  @override
  String get directionDown => 'minder dan';

  @override
  String headlinePractised(String when) {
    return 'Geoefend $when';
  }

  @override
  String answersRight(int count) {
    return '$count goed';
  }

  @override
  String answersWrong(int count) {
    return '$count fout';
  }

  @override
  String answersUnanswered(int count) {
    return '$count onbeantwoord';
  }

  @override
  String answersSkipped(int count) {
    return '$count overgeslagen';
  }

  @override
  String correctOfQuestions(int count, String questions) {
    return '$count van $questions goed';
  }

  @override
  String wrongOfQuestions(int count, String questions) {
    return '$count van $questions fout';
  }

  @override
  String skippedOfQuestions(int count, String questions) {
    return '$count van $questions overgeslagen';
  }

  @override
  String noneWrongOrSkipped(String questions) {
    return '$questions geregistreerd, geen fout of overgeslagen';
  }

  @override
  String exercisesAcrossTopics(String exercises, String topics) {
    return '$exercises over $topics';
  }

  @override
  String headlineShortSession(String when) {
    return 'Een korte sessie $when';
  }

  @override
  String headlineNoPractice(String when) {
    return 'Geen afgeronde oefening $when';
  }

  @override
  String get headlineNothingOnRecord => 'Nog niets vastgelegd';

  @override
  String get nothingSyncedYet => 'Er is nog niets van StudyGo opgehaald.';

  @override
  String get noCompletedExercises =>
      'Geen afgeronde oefeningen in wat tot nu toe is opgehaald.';

  @override
  String lastPractised(String day) {
    return 'Laatst geoefend $day.';
  }

  @override
  String get headlineNotChecked => 'Vandaag nog niet opgehaald';

  @override
  String lastSyncedOn(String day) {
    return 'Laatst opgehaald $day.';
  }

  @override
  String lastPracticeOnRecord(String day) {
    return 'Laatst bekende oefening: $day.';
  }

  @override
  String get weekNotChecked => 'Deze week nog niet opgehaald.';

  @override
  String countedUpTo(String day) {
    return 'Geteld tot en met $day.';
  }

  @override
  String get notSynced => 'Niet opgehaald';

  @override
  String get practiceUnseenThisWeek =>
      'StudyGo heeft deze week wel oefenwerk geteld dat deze app niet ziet, zoals een woordenlijst.';

  @override
  String get noStreak => 'Geen reeks';

  @override
  String studyGoCountAsOf(String age) {
    return 'De telling van StudyGo, van $age.';
  }

  @override
  String get streakNotThisWeekYet =>
      'Op dat moment had StudyGo voor die week nog geen oefening geteld.';

  @override
  String get neverSynced => 'Nog nooit opgehaald.';

  @override
  String syncedAgo(String age) {
    return 'Opgehaald $age.';
  }

  @override
  String get staleWarning =>
      'Wat er daarna geoefend is, staat niet op dit scherm.';

  @override
  String get sessionExpired =>
      'De StudyGo-login is verlopen. Log opnieuw in om op te halen.';

  @override
  String get notSignedIn => 'Niet ingelogd bij StudyGo. Log in om op te halen.';

  @override
  String signInRunsOut(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'over $days dagen',
      one: 'morgen',
      zero: 'vandaag',
    );
    return 'De StudyGo-login verloopt $_temp0. Log nu opnieuw in om te blijven ophalen.';
  }

  @override
  String get studyGoUnreachable =>
      'StudyGo is niet bereikbaar. Controleer de internetverbinding of probeer het later opnieuw.';

  @override
  String get practiceUnread =>
      'StudyGo heeft iets gestuurd dat deze app niet kon lezen. Er kan geoefend werk ontbreken.';

  @override
  String get syncIncomplete =>
      'De laatste keer ophalen heeft niet alles binnengehaald, dus deze getallen kunnen te laag zijn.';

  @override
  String get periodDay => 'dag';

  @override
  String get periodWeek => 'week';

  @override
  String get periodMonth => 'maand';

  @override
  String get tabDay => 'Dag';

  @override
  String get tabWeek => 'Week';

  @override
  String get tabMonth => 'Maand';

  @override
  String previousPeriod(String period) {
    return 'Vorige $period';
  }

  @override
  String nextPeriod(String period) {
    return 'Volgende $period';
  }

  @override
  String backToThisPeriod(String period) {
    return 'Terug naar deze $period';
  }

  @override
  String periodNotStarted(String period) {
    return 'Deze $period is nog niet begonnen.';
  }

  @override
  String get nothingToReport =>
      'Er is nog niets opgehaald, dus er valt niets te melden.';

  @override
  String comparedWith(String range) {
    return 'Vergeleken met $range.';
  }

  @override
  String periodNotOver(String period) {
    return 'Tot nu toe — deze $period is nog niet voorbij.';
  }

  @override
  String whatHePractised(String practised) {
    return 'Wat hij geoefend heeft — $practised';
  }

  @override
  String get accuracyBySubject => 'Scores per vak';

  @override
  String get noSubjectPractice =>
      'Van geen enkel vak is nog geoefend werk vastgelegd.';

  @override
  String noSubjectPracticeLately(int days) {
    return 'De afgelopen $days dagen is er niet geoefend.';
  }

  @override
  String get weakSpots => 'Zwakke plekken';

  @override
  String get weakSpotsSubtitle =>
      'Onderwerpen met foute of overgeslagen antwoorden, meest recent en meest frequent eerst.';

  @override
  String get nothingFlagged => 'Niets gemarkeerd.';

  @override
  String get nothingFlaggedDetail =>
      'Geen enkel onderwerp heeft een fout of overgeslagen antwoord dat niet al door een latere foutloze poging is rechtgezet.';

  @override
  String showingHighestRanked(int limit, int total) {
    return 'De $limit hoogst gerangschikte van $total worden getoond.';
  }

  @override
  String lastMissedOn(String day) {
    return 'Laatst een vraag fout op $day';
  }

  @override
  String lastMissedThenPractised(String missed, String day) {
    return '$missed, daarna opnieuw geoefend op $day.';
  }

  @override
  String get flagDifficultAlso =>
      'StudyGo markeert dit onderwerp ook als moeilijk.';

  @override
  String get flagDifficult => 'StudyGo markeert dit onderwerp als moeilijk.';

  @override
  String get worthGoingBackTo => 'De moeite om op terug te komen';

  @override
  String get worthGoingBackToSubtitle =>
      'Onderwerpen die hij gehad heeft en sindsdien niet meer geoefend. Het langst onaangeroerd ten opzichte van hoeveel er geoefend is, eerst.';

  @override
  String get nothingDueRevisit => 'Niets dat om herhaling vraagt.';

  @override
  String nothingDueRevisitDetail(int days) {
    return 'Elk onderwerp met drie of meer vragen in de afgelopen $days dagen is óf recent genoeg geoefend, óf staat hierboven al als zwakke plek.';
  }

  @override
  String showingLongestUntouched(int limit, int total) {
    return 'De $limit langst onaangeroerde van $total worden getoond.';
  }

  @override
  String daysAgoAndDate(String days, String date) {
    return '$days geleden · $date';
  }

  @override
  String get bookedLessons => 'Ingeplande lessen';

  @override
  String get bookedLessonsSubtitle =>
      'Waarvoor is ingeschreven. Dit zijn afspraken.';

  @override
  String get nothingBooked => 'Niets ingepland.';

  @override
  String get nothingBookedDetail =>
      'De laatste keer ophalen vond geen les waarvoor na nu is ingeschreven.';

  @override
  String showingSoonest(int limit, int total) {
    return 'De $limit eerstvolgende van $total worden getoond.';
  }

  @override
  String get recommendedNotBooked => 'Aanbevolen, niet ingepland';

  @override
  String get recommendedNotBookedSubtitle =>
      'StudyGo stelt deze voor. Niemand heeft zich ingeschreven.';

  @override
  String get nothingRecommended => 'Niets voorgesteld.';

  @override
  String get nothingRecommendedDetail =>
      'De laatste keer ophalen vond geen les die StudyGo na nu voorstelt. Voorstellen verdwijnen zodra hun datum voorbij is.';

  @override
  String get recommendedByStudyGo => 'Aanbevolen door StudyGo, niet ingepland.';

  @override
  String get availableToBook => 'Beschikbaar om in te schrijven';

  @override
  String get availableToBookSubtitle =>
      'Ook aangeboden voor zijn leerjaar. Niemand heeft zich ingeschreven en StudyGo stelt deze niet voor.';

  @override
  String get nothingAvailable => 'Niets anders aangeboden.';

  @override
  String get nothingAvailableDetail =>
      'De laatste keer ophalen vond geen andere les voor zijn leerjaar na nu.';

  @override
  String lessonLength(int minutes) {
    return '$minutes min';
  }

  @override
  String upcomingInSeries(int count) {
    return 'StudyGo telt er $count komende in deze reeks; alleen deze heeft een tijd.';
  }

  @override
  String get suggestedPractice => 'Voorgesteld om te oefenen';

  @override
  String get suggestedPracticeSubtitle =>
      'Onderwerpen die StudyGo voorstelt en waarvan geen poging is vastgelegd, de moeilijk gemarkeerde vooraan. Daarna de hoofdstukken die het voorstelt.';

  @override
  String get nothingWaiting => 'Niets in de wacht.';

  @override
  String get nothingWaitingDetail =>
      'StudyGo stelt geen hoofdstuk voor, en geen onderwerp waarvan geen poging is vastgelegd.';

  @override
  String topicsDone(int done, int total) {
    return 'Onderwerpen klaar: $done van $total';
  }

  @override
  String showingOf(int limit, int total) {
    return '$limit van $total worden getoond.';
  }

  @override
  String startingNow(String date) {
    return 'Begint nu, $date';
  }

  @override
  String startedAgo(String minutes, String date) {
    return '$minutes geleden begonnen, $date';
  }

  @override
  String inMinutes(String minutes, String date) {
    return 'Over $minutes, $date';
  }

  @override
  String laterToday(String date) {
    return 'Later vandaag, $date';
  }

  @override
  String tomorrowAt(String date) {
    return 'Morgen, $date';
  }

  @override
  String inDays(int days, String date) {
    return 'Over $days dagen, $date';
  }

  @override
  String get now => 'Nu';

  @override
  String minutesLeftOf(int remaining, int estimate) {
    return 'nog $remaining van $estimate min';
  }

  @override
  String aboutMinutes(int estimate) {
    return 'ongeveer $estimate min';
  }

  @override
  String aboutMinutesLeft(int remaining) {
    return 'nog ongeveer $remaining min';
  }

  @override
  String get noTimeEstimate => 'geen tijdsindicatie';

  @override
  String get appTitle => 'Voortgang';

  @override
  String get syncing => 'Bezig met ophalen…';

  @override
  String get syncNow => 'Nu ophalen';

  @override
  String get signInAnotherAccount => 'Met een ander account inloggen';

  @override
  String get earnedTimeBelowThreshold =>
      'Oefenen geteld, maar de pc vraagt meer voordat er tijd bijkomt.';

  @override
  String get earnedTimeGateOpened =>
      'Oefenen geteld: de pc is vandaag vrijgegeven. Extra tijd vraagt meer oefenen.';

  @override
  String get earnedTimeNeedsPairing =>
      'Oefenen gelukt, maar er is geen pc-tijd bijgekomen — koppel dit apparaat opnieuw aan Nestwatch.';

  @override
  String get earnedTimeNotConfigured =>
      'Er is geoefend, maar er is geen pc-tijd bijgekomen — zet de StudyGo-koppeling aan in Nestwatch.';

  @override
  String get earnedTimeGrantedUnknown => 'Pc-tijd verdiend';

  @override
  String earnedTimeGrantedYesterday(int minutes) {
    return 'Het oefenen van gisteren leverde $minutes extra minuten op de pc op. Ze zijn bij vandaag opgeteld.';
  }

  @override
  String get earnedTimeGrantedYesterdayUnknown =>
      'Het oefenen van gisteren leverde extra tijd op de pc op. Die is bij vandaag opgeteld.';

  @override
  String earnedTimeGranted(int minutes) {
    return '$minutes minuten pc-tijd verdiend';
  }

  @override
  String get weeklyAim => 'Weekdoel';

  @override
  String earnedTimeProgressReward(int done, int needed, int minutes) {
    return '$done van $needed vragen voor $minutes minuten pc-tijd.';
  }

  @override
  String get nestwatchScopeSwitchedOff =>
      'Gekoppeld, maar de StudyGo-integratie staat uit op de pc. Er wordt niets toegevoegd totdat iemand die aanzet bij Integrations in Nestwatch.';

  @override
  String get nestwatchScopeNoIntegration =>
      'Gekoppeld, maar op die pc is geen StudyGo-integratie geïnstalleerd. Voeg StudyGo toe bij Integrations in Nestwatch — opnieuw koppelen installeert hem niet.';

  @override
  String syncDidNotFinish(String type) {
    return 'Het ophalen is niet afgerond ($type), dus er is niets nieuws binnengekomen.\n\nDiagnose, in het instellingenmenu, laat zien wat elke stap deed.';
  }

  @override
  String localCopyNotDeleted(String type) {
    return 'De lokale kopie kon niet verwijderd worden ($type).';
  }

  @override
  String earnedTimeProgress(int done, int needed) {
    return '$done van $needed vragen voor pc-tijd.';
  }

  @override
  String earnedTimeTooFast(int skipped) {
    return '$skipped gingen te snel om mee te tellen.';
  }

  @override
  String get earnedTimeReached => 'Genoeg geoefend voor pc-tijd vandaag.';

  @override
  String get pcNotReached => 'De pc is nog niet bereikt.';

  @override
  String get diagnostics => 'Diagnose';

  @override
  String get daysAWeekToAimFor => 'Dagen per week om naar te streven';

  @override
  String get noAim => 'Geen doel';

  @override
  String get openingDatabase => 'Bezig met openen van de lokale database…';

  @override
  String couldNotReadEvents(String type) {
    return 'De opgeslagen oefengegevens konden niet worden gelezen ($type).';
  }

  @override
  String get loading => 'Bezig met laden…';

  @override
  String get practiceReport => 'Oefenrapport';

  @override
  String get nothingToShowYet => 'Nog niets te tonen';

  @override
  String get firstRunIntro =>
      'Dit scherm toont oefenwerk zodra het is opgehaald. Er zijn twee stappen, en alleen de eerste keer moeten ze op volgorde.';

  @override
  String get stepSignIn => 'Inloggen';

  @override
  String get stepSignInDetail =>
      'Opent de eigen inlogpagina van StudyGo. De app ziet het wachtwoord nooit — hij leest daarna de login.';

  @override
  String get stepSync => 'Ophalen';

  @override
  String get stepSyncDetail =>
      'Haalt de oefengeschiedenis op en rekent de getallen op dit scherm uit. De eerste keer duurt een paar minuten en gaat met opzet rustig; daarna is het een kwestie van seconden.';

  @override
  String get openDebugShell => 'Open Diagnose';

  @override
  String fetchingFromStudyGo(String elapsed) {
    return 'Oefenwerk ophalen van StudyGo — $elapsed';
  }

  @override
  String get stopSync => 'Stoppen';

  @override
  String get stoppingSync => 'Stoppen na deze aanvraag—';

  @override
  String get syncStopped =>
      'Ophalen gestopt. Wat er al binnen was, is bewaard.';

  @override
  String get whyStreaksDiffer => 'Waarom de twee getallen verschillen';

  @override
  String get close => 'Sluiten';

  @override
  String weekShareHeading(String range) {
    return 'StudyGo-oefenwerk, $range';
  }

  @override
  String get weekSoFar => 'Deze week tot nu toe';

  @override
  String get weekWhole => 'Die week';

  @override
  String weekTotalMinutes(String minutes) {
    return '$minutes in totaal.';
  }

  @override
  String weekWorthSittingWith(String topic) {
    return 'De moeite waard om samen te bekijken: $topic.';
  }

  @override
  String get shareThisWeek => 'Delen';

  @override
  String get practiceOverTime => 'Oefenen door de tijd heen';

  @override
  String get practiceOverTimeSubtitle =>
      'Eén balk per week. Weken zonder oefenwerk staan er als gat in, niet overgeslagen.';

  @override
  String get volumeMinutes => 'Minuten';

  @override
  String get volumeQuestions => 'Vragen';

  @override
  String volumeSoFar(String value) {
    return '$value tot nu toe';
  }

  @override
  String get notEnoughWeeks => 'Nog niet genoeg weken.';

  @override
  String get notEnoughWeeksDetail =>
      'Twee weken met oefenwerk is het minste dat een verandering kan laten zien. Één balk is een getal, geen vorm.';

  @override
  String get notNow => 'Niet nu';

  @override
  String get backUp => 'Back-up maken';

  @override
  String backUpLast(String date) {
    return 'Laatst gemaakt op $date';
  }

  @override
  String backUpLastNotSaved(String date, String button) {
    return 'Laatst gemaakt op $date. Nog niet bewaard met “$button”.';
  }

  @override
  String backUpSavedOn(String date) {
    return 'Buiten de app bewaard op $date';
  }

  @override
  String get backUpNotYet => 'Nog niet gemaakt';

  @override
  String get backUpExplain =>
      'Maakt een kopie van alles wat deze app heeft vastgelegd, met een wachtwoordzin van jou op slot. De kopie kan op een ander apparaat geopend worden; dit apparaat kan hem zonder die zin ook niet openen.\n\nHandig voordat je van telefoon wisselt, opnieuw installeert of het toestel wist. Synchroniseren haalt daarna alleen terug wat StudyGo nog laat zien. Eerdere hoofdstuktoetsen en oefeningen die daar niet meer staan komen niet terug, en ook niet wanneer deze app gekeken heeft en niets veranderd vond.';

  @override
  String get passphrase => 'Wachtwoordzin';

  @override
  String get passphraseAgain => 'Nog een keer';

  @override
  String get showPassphrase => 'Toon de wachtwoordzin';

  @override
  String get hidePassphrase => 'Verberg de wachtwoordzin';

  @override
  String get passphraseMismatch => 'Deze twee zijn niet gelijk.';

  @override
  String get passphraseTooShort => 'Gebruik minstens acht tekens.';

  @override
  String get passphraseWarning =>
      'Deze wachtwoordzin kan hier door niets teruggehaald worden. Zonder die zin gaat de back-up voor niemand meer open.';

  @override
  String get backUpDone =>
      'Back-up gemaakt. Bewaar hem ergens waar je hem nog hebt als dit apparaat weg is.';

  @override
  String get backUpSaved =>
      'Back-up bewaard. Hij gaat alleen open met de wachtwoordzin die je hebt gekozen.';

  @override
  String backUpOnlyInside(String button) {
    return 'Deze back-up staat alleen in de app, en is weg als de app weg is. Maak er nog een en kies “$button” om er ergens anders een te bewaren.';
  }

  @override
  String backUpFailed(String type) {
    return 'De back-up kon niet gemaakt worden ($type).';
  }

  @override
  String get restore => 'Back-up terugzetten';

  @override
  String get restoreExplain =>
      'Opent een back-up die deze app heeft gemaakt, op dit of een ander apparaat. Je hebt de wachtwoordzin nodig waarmee hij op slot ging.\n\nDit vervangt alles wat deze app nu op dit apparaat heeft. Oefenwerk van na de back-up komt terug met de volgende synchronisatie, voor zover StudyGo het nog laat zien. Dit kan niet ongedaan gemaakt worden.';

  @override
  String get restoreWrongPassphrase =>
      'Met die wachtwoordzin gaat deze back-up niet open.';

  @override
  String get restoreDamaged =>
      'Deze back-up is beschadigd en kan niet teruggezet worden. Probeer een andere kopie ervan. Er is niets veranderd op dit apparaat.';

  @override
  String restoreFailed(String type) {
    return 'Dat bestand kon niet teruggezet worden ($type).';
  }

  @override
  String get restoreDone => 'Back-up teruggezet.';

  @override
  String get startAgainTitle => 'De lokale kopie opnieuw beginnen?';

  @override
  String get startAgainBody =>
      'Dit verwijdert de kopie op dit apparaat. Er verandert niets bij StudyGo.\n\nSynchroniseren haalt daarna terug wat StudyGo nog laat zien, en dat is het meeste oefenwerk. Eerdere hoofdstuktoetsen en oefeningen die daar niet meer staan komen niet terug, en ook niet wanneer deze app gekeken heeft en niets veranderd vond.\n\nDit kan niet ongedaan gemaakt worden.';

  @override
  String get keepIt => 'Behouden';

  @override
  String get deleteAndStartAgain => 'Verwijderen en opnieuw beginnen';

  @override
  String get cannotBeReadTitle => 'De lokale kopie kan niet gelezen worden';

  @override
  String get cannotBeReadBody =>
      'Er is niets gebeurd met het StudyGo-account. Deze app bewaart een eigen kopie van wat hij heeft opgehaald, en het is die kopie die niet gelezen kan worden.';

  @override
  String get deleteLocalCopy => 'Verwijder de lokale kopie en begin opnieuw';

  @override
  String databaseOpenFailed(String type) {
    return 'De lokale database kon niet geopend worden ($type).\n\nEr is niets verloren bij StudyGo — deze app bewaart een eigen kopie, en het is die kopie die niet gelezen kon worden. Hem verwijderen en opnieuw synchroniseren haalt terug wat StudyGo nog laat zien. Heb je een back-up, verwijder dan de kopie en zet de back-up terug: daar staan ook eerdere hoofdstuktoetsen in.';
  }

  @override
  String get databaseFromNewerVersion =>
      'Deze geschiedenis is opgeslagen door een nieuwere versie van deze app, dus deze versie kan hem niet openen.\n\nEr is niets mis mee. Installeer de nieuwste versie van de app, dan gaat hij weer open.';

  @override
  String get restoreFromNewerVersion =>
      'Die back-up is gemaakt door een nieuwere versie van deze app. Installeer eerst de nieuwste versie en zet hem dan terug.';

  @override
  String keystoreUnavailable(String type) {
    return 'De sleutel die de lokale kopie ontgrendelt kon niet gelezen worden ($type).\n\nDe kopie zelf is niet aangeraakt. Vaak is dit tijdelijk: probeer het opnieuw, of start het apparaat eerst opnieuw op. De lokale kopie verwijderen en opnieuw beginnen kan ook, maar dat kan niet ongedaan gemaakt worden en vraagt mogelijk opnieuw in te loggen.';
  }

  @override
  String get tryAgain => 'Opnieuw proberen';

  @override
  String finishedAtRight(
    String day,
    String time,
    String correct,
    String total,
  ) {
    return 'Klaar op $day om $time · $correct van $total goed';
  }

  @override
  String get answerSkipped => 'Overgeslagen';

  @override
  String get answerRight => 'Goed';

  @override
  String get answerWrong => 'Fout';

  @override
  String get theOptions => 'De keuzes:';

  @override
  String get correctAnswer => 'Juiste antwoord';

  @override
  String get givenAnswer => 'Gegeven antwoord';

  @override
  String chapterTest(String chapter) {
    return 'Hoofdstuktoets: $chapter';
  }

  @override
  String get testDates => 'Toetsdatums';

  @override
  String get testsComingUp => 'Toetsen die eraan komen';

  @override
  String get testsComingUpSubtitle => 'Op de datums die je hebt ingevuld.';

  @override
  String todayAt(String date) {
    return 'Vandaag, $date';
  }

  @override
  String get chapterTestNone => 'Geen hoofdstuktoets vastgelegd.';

  @override
  String chapterTestDoneOn(String date) {
    return 'Hoofdstuktoets gemaakt op $date.';
  }

  @override
  String get whichChapter => 'Over welk hoofdstuk gaat de toets?';

  @override
  String get changeTestDate => 'Toetsdatum wijzigen';

  @override
  String get pickAnotherDay => 'Een andere dag kiezen';

  @override
  String get removeTestDate => 'Toetsdatum verwijderen';

  @override
  String get seeQuestions => 'Bekijk de vragen';

  @override
  String get aboutTopic => 'Waar gaat dit onderwerp over?';

  @override
  String get topicTextSource => 'De uitleg van StudyGo zelf.';

  @override
  String get topicTextNone =>
      'StudyGo heeft bij dit onderwerp geen uitleg meegestuurd.';

  @override
  String get topicTextDrawing =>
      'StudyGo laat hier afbeeldingen bij zien, die de app niet ophaalt.';

  @override
  String allQuestionsOnTopic(String questions) {
    return 'Alle $questions over dit onderwerp';
  }

  @override
  String studyGoGraded(String grade) {
    return 'StudyGo beoordeelde het met $grade';
  }

  @override
  String studyGoGradedTarget(String grade, String target) {
    return 'StudyGo beoordeelde het met $grade, tegen een streefcijfer van $target';
  }

  @override
  String leftOpenCountedAs(String measured, String counted) {
    return '$measured open blijven staan, geteld als $counted';
  }

  @override
  String savedFile(String name) {
    return '$name opgeslagen';
  }

  @override
  String get savedFileReach =>
      'Het bestand blijft binnen deze app. Deel het om het ergens te zetten waar je erbij kunt — op een telefoon is dat de enige weg naar buiten.';

  @override
  String get savedFileSave =>
      'Deze kopie staat in de app, in een map die moeilijk te vinden is. Bewaar er een waar je hem terugvindt.';

  @override
  String exportReady(String name) {
    return '$name staat klaar';
  }

  @override
  String get exportReadyReach =>
      'Deel het om het te bewaren: de app bewaart exports niet lang. Je kunt altijd een nieuwe maken.';

  @override
  String get exportReadySave =>
      'Bewaar het bestand om het te houden: de app bewaart exports niet lang. Je kunt altijd een nieuwe maken.';

  @override
  String get saveTo => 'Bewaren in…';

  @override
  String saveFailed(String type) {
    return 'Daar kon het niet worden bewaard ($type). Probeer een andere plek.';
  }

  @override
  String get share => 'Delen';

  @override
  String get shareSubject => 'StudyGo-oefenwerk';

  @override
  String exportFailed(String error) {
    return 'Exporteren mislukt: $error';
  }

  @override
  String get export => 'Exporteren';

  @override
  String thisPeriodAsPdf(String period) {
    return 'Deze $period als pdf';
  }

  @override
  String thisPeriodAsSpreadsheet(String period) {
    return 'Deze $period als spreadsheet';
  }

  @override
  String get everyAttemptAsSpreadsheet => 'Elke poging als spreadsheet';

  @override
  String get reportNoPeriod =>
      'Voor deze export is geen periode gekozen, dus er valt hier niets te melden.';

  @override
  String generatedOn(String date) {
    return 'Opgesteld op $date.';
  }

  @override
  String pageNumber(int n) {
    return 'Pagina $n';
  }

  @override
  String get reportNothingSynced =>
      'Er is nog niets van StudyGo opgehaald, dus deze pagina meldt wat deze app gezien heeft, en dat is niets. Het is geen uitspraak over het oefenen.';

  @override
  String reportPeriodNotStarted(String period) {
    return 'Deze $period is nog niet begonnen. Elk getal hieronder is nul omdat er nog niets heeft kunnen gebeuren.';
  }

  @override
  String reportPeriodNotOver(String period, String date) {
    return 'Deze $period is nog niet voorbij. De getallen hieronder zijn een tussenstand op $date, geen eindstand.';
  }

  @override
  String reportRecordBeginsLater(String period, String date) {
    return 'Deze app heeft geen gegevens die teruggaan tot het begin van deze $period, dus de cijfers hieronder zijn een ondergrens en geen telling: de gegevens beginnen op $date.';
  }

  @override
  String acrossExercises(String figure, String exercises) {
    return '$figure, verdeeld over $exercises';
  }

  @override
  String get reportTrendMeasuredFrom =>
      'Gemeten vanaf de dag waarop dit rapport is opgesteld, niet vanaf de periode hierboven.';

  @override
  String get reportStreakNotSynced =>
      'De eigen telling van StudyGo is nog niet opgehaald.';

  @override
  String get reportStreakNone => 'StudyGo telt geen reeks.';

  @override
  String reportStreakWeeks(String weeks) {
    return 'StudyGo telt $weeks.';
  }

  @override
  String reportStreakSnapshot(String when) {
    return 'De telling van StudyGo, uit een momentopname van $when.';
  }

  @override
  String get sectionPractice => 'Oefenen';

  @override
  String get figureTimePractised => 'Tijd geoefend';

  @override
  String get figureExercisesFinished => 'Oefeningen afgerond';

  @override
  String get figureQuestionsAttempted => 'Vragen gemaakt';

  @override
  String get figureOfThose => 'Daarvan';

  @override
  String get figureAccuracy => 'Score';

  @override
  String get figureTopicsPractised => 'Onderwerpen geoefend';

  @override
  String get figureChaptersTouched => 'Hoofdstukken aangeraakt';

  @override
  String comparedWithRange(String range) {
    return 'Vergeleken met $range';
  }

  @override
  String get sectionStreak => 'Reeks';

  @override
  String lastPractisedOn(String date) {
    return 'Laatst geoefend op $date.';
  }

  @override
  String get sectionAccuracyBySubjectPeriod =>
      'Scores per vak, in deze periode';

  @override
  String get noSubjectInPeriod =>
      'Van geen enkel vak is in deze periode geoefend werk vastgelegd.';

  @override
  String get sectionAccuracyTrend => 'Scoreverloop';

  @override
  String get sectionWeakSpots => 'Zwakke plekken';

  @override
  String get nothingFlaggedFull =>
      'Niets gemarkeerd. Geen enkel onderwerp heeft een fout of overgeslagen antwoord dat niet al door een latere foutloze poging is rechtgezet.';

  @override
  String get sectionUpcomingLessons => 'Komende lessen';

  @override
  String get upcomingLessonsSubtitle =>
      'Wat StudyGo op de kalender had toen dit rapport is opgesteld.';

  @override
  String get noLessonsScheduled =>
      'Geen lessen ingepland. De laatste keer ophalen vond daarna niets ingepland of aanbevolen.';

  @override
  String get practisedOnThisDay => 'Op deze dag geoefend.';

  @override
  String get noPracticeOnThisDay => 'Op deze dag geen afgeronde oefening.';

  @override
  String get practisedInThisWeek => 'In deze week geoefend.';

  @override
  String get noPracticeInThisWeek => 'In deze week geen afgeronde oefening.';

  @override
  String get practisedInThisMonth => 'In deze maand geoefend.';

  @override
  String get noPracticeInThisMonth => 'In deze maand geen afgeronde oefening.';

  @override
  String get reportTitleDaily => 'Dagrapport';

  @override
  String get reportTitleWeekly => 'Weekrapport';

  @override
  String get reportTitleMonthly => 'Maandrapport';

  @override
  String get notMeasured => 'niet gemeten, geen vragen beantwoord';

  @override
  String theNextDay(String date) {
    return 'de volgende dag, $date';
  }

  @override
  String inDaysLower(int days, String date) {
    return 'over $days dagen, $date';
  }

  @override
  String get pdfDocumentTitle => 'StudyGo-oefenrapport';

  @override
  String get unitMinutes => 'minuten';

  @override
  String get unitQuestions => 'vragen';

  @override
  String trendWindow(int days, String end) {
    return '$days dagen tot $end, tegenover de $days daarvoor';
  }

  @override
  String get settings => 'Instellingen';

  @override
  String get nestwatchTitle => 'Pc-tijd';

  @override
  String get nestwatchExplain =>
      'Als er genoeg geoefend is, kan deze app pc-tijd toevoegen op de computer waar Nestwatch op let. Nestwatch bepaalt hoeveel minuten. Open in Nestwatch de kaart Integrations en druk op Pair bij de rij StudyGo. Een gewone koppelingslink is bedoeld voor de dashboard-app en zou deze app veel meer toegang geven dan nodig is.';

  @override
  String get nestwatchPasteLink => 'Plak de integratielink';

  @override
  String get nestwatchLink => 'Koppelen';

  @override
  String get nestwatchUnlink => 'Ontkoppelen';

  @override
  String nestwatchLinked(String authority) {
    return 'Gekoppeld aan $authority';
  }

  @override
  String get nestwatchNotLinked => 'Nog niet aan een Nestwatch gekoppeld';

  @override
  String get nestwatchBadLink =>
      'Dit lijkt geen Nestwatch-link. Kopieer de hele regel, ook het deel na de #.';

  @override
  String get nestwatchLinkRefused =>
      'Nestwatch heeft die link niet geaccepteerd. Links verlopen na 15 minuten en werken één keer — vraag om een nieuwe.';

  @override
  String get nestwatchLinkedNow =>
      'Gekoppeld. Er wordt pc-tijd toegevoegd zodra er genoeg geoefend is.';

  @override
  String get nestwatchLinkWrongScope =>
      'Die link is niet voor deze app gemaakt. Open in Nestwatch de kaart Integrations en druk op Pair bij de rij StudyGo — een dashboardlink zou deze app veel meer toegang geven dan nodig is om pc-tijd toe te voegen.';

  @override
  String get nestwatchScopeVerified =>
      'Gecontroleerd: deze link mag alleen pc-tijd toevoegen.';

  @override
  String get nestwatchScopeUnknown =>
      'Kon nu niet controleren wat deze link mag doen.';

  @override
  String get nestwatchScopeUnreached =>
      'Kon de pc nu niet bereiken. Staat hij aan, dan kan zijn adres veranderd zijn: ontkoppel en koppel opnieuw.';

  @override
  String get nestwatchScopeLapsed =>
      'De pc accepteert deze link niet meer. Ontkoppel en koppel opnieuw om pc-tijd te blijven verdienen.';

  @override
  String get nestwatchLinkKeyMissing =>
      'Dit apparaat heeft de sleutel van deze link niet meer, dus het kan geen pc-tijd toevoegen. Ontkoppel en koppel opnieuw.';

  @override
  String get nestwatchScopeWrong =>
      'Dit is het verkeerde soort link: hij geeft deze app meer toegang dan nodig is om pc-tijd toe te voegen. Ontkoppel en koppel opnieuw met de integratielink.';

  @override
  String get nestwatchQuestionsNeeded => 'Vragen die per dag nodig zijn';

  @override
  String nestwatchFewerQuestions(int count) {
    return '$count vragen minder';
  }

  @override
  String nestwatchMoreQuestions(int count) {
    return '$count vragen meer';
  }

  @override
  String get language => 'Taal';

  @override
  String get languageFollowDevice => 'Volg het apparaat';

  @override
  String get languageEnglish => 'Engels';

  @override
  String get languageDutch => 'Nederlands';

  @override
  String get noExercisesInPeriod => 'Geen oefeningen afgerond in deze periode.';

  @override
  String otherExercisesNotFetched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Van $count andere oefeningen bij dit onderwerp zijn de vragen niet opgehaald, dus die staan er niet bij.',
      one:
          'Van één andere oefening bij dit onderwerp zijn de vragen niet opgehaald, dus die staat er niet bij.',
    );
    return '$_temp0';
  }

  @override
  String get topicNotNamed => 'Onderwerp niet genoemd';

  @override
  String get answersAddUpDifferently =>
      'De telling is van StudyGo zelf. De antwoorden hieronder tellen anders op, en StudyGo zegt niet bij welke vraag.';

  @override
  String get questionsNotFetched =>
      'De vragen bij dit onderwerp zijn nog niet opgehaald. Haal opnieuw op, dan verschijnen ze hier.';

  @override
  String get hideHisAnswer => 'Verberg zijn antwoord';

  @override
  String get showHisAnswer => 'Toon zijn antwoord';

  @override
  String get questionTextNotKept =>
      'De vraag zelf is niet bewaard toen dit voor het laatst werd gelezen. Haal één keer op, dan wordt hij hersteld uit wat er al is opgeslagen.';

  @override
  String get answeredNothingSkipped => 'niets — deze is overgeslagen';

  @override
  String get answeredByDrawing =>
      'met een tekening, dus er is geen tekst om te tonen';

  @override
  String get givenSuffix => '· gegeven';

  @override
  String get signInToStudyGo => 'Inloggen bij StudyGo';

  @override
  String get loginStillExpired =>
      'Dat is de login die verlopen is. Log eerst in op deze pagina.';

  @override
  String get loginNothingYet =>
      'Nog niet ingelogd. Log eerst in op deze pagina.';

  @override
  String get iHaveSignedIn => 'Ik ben ingelogd';

  @override
  String get doneSigningIn => 'Klaar';

  @override
  String get sessionCaptured => 'Ingelogd. Je kunt deze pagina sluiten.';

  @override
  String get questionIncludedDrawing =>
      'Bij deze vraag hoorde een tekening, die de app niet ophaalt. StudyGo laat hem volledig zien.';

  @override
  String sessionCouldNotBeRead(String type) {
    return 'De opgeslagen login kon niet uit de beveiligde opslag van dit apparaat gelezen worden ($type).\n\nOpnieuw inloggen helpt mogelijk. Blijft het gebeuren, dan weigert de opslag zelf — er is niets verloren bij StudyGo.';
  }

  @override
  String sessionCouldNotBeSaved(String type) {
    return 'Ingelogd, maar de login kon niet in de beveiligde opslag van dit apparaat bewaard worden ($type).\n\nOphalen werkt tot de app sluit. Daarna wordt er telkens opnieuw om inloggen gevraagd, totdat de opslag het wel accepteert.';
  }
}
