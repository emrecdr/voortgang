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
  String goalNoDaysLeft(String counted) {
    return '$counted. No days left this week.';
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
  String countWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: '1 week',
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
  String againstYesterday(String before) {
    return 'against $before yesterday';
  }

  @override
  String againstLastWeek(String before) {
    return 'against $before in all of last week';
  }

  @override
  String againstLastMonth(String before) {
    return 'against $before in all of last month';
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
  String noBaselineNotChecked(String range) {
    return 'This app has not looked at all of $range yet, so there is nothing to compare with.';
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
  String get streaksExplained =>
      'StudyGo counts weeks with any practice, including kinds this app cannot see, such as word lists. This app counts days in a row with a finished exercise.';

  @override
  String get directionUp => 'up from';

  @override
  String get directionDown => 'down from';

  @override
  String headlinePractised(String when) {
    return 'Practised $when';
  }

  @override
  String answersRight(int count) {
    return '$count right';
  }

  @override
  String answersWrong(int count) {
    return '$count wrong';
  }

  @override
  String answersUnanswered(int count) {
    return '$count unanswered';
  }

  @override
  String answersSkipped(int count) {
    return '$count skipped';
  }

  @override
  String correctOfQuestions(int count, String questions) {
    return '$count of $questions right';
  }

  @override
  String wrongOfQuestions(int count, String questions) {
    return '$count of $questions wrong';
  }

  @override
  String skippedOfQuestions(int count, String questions) {
    return '$count of $questions skipped';
  }

  @override
  String noneWrongOrSkipped(String questions) {
    return '$questions on record, none wrong or skipped';
  }

  @override
  String exercisesAcrossTopics(String exercises, String topics) {
    return '$exercises across $topics';
  }

  @override
  String headlineShortSession(String when) {
    return 'A short session $when';
  }

  @override
  String headlineNoPractice(String when) {
    return 'No finished exercise $when';
  }

  @override
  String get headlineNothingOnRecord => 'Nothing on record yet';

  @override
  String get nothingSyncedYet => 'Nothing has been synced from StudyGo yet.';

  @override
  String get noCompletedExercises =>
      'No completed exercises in what has been synced so far.';

  @override
  String lastPractised(String day) {
    return 'Last practised $day.';
  }

  @override
  String get headlineNotChecked => 'Not checked today';

  @override
  String lastSyncedOn(String day) {
    return 'Last synced $day.';
  }

  @override
  String lastPracticeOnRecord(String day) {
    return 'Last practice on record: $day.';
  }

  @override
  String get weekNotChecked => 'Not checked yet this week.';

  @override
  String countedUpTo(String day) {
    return 'Counted up to $day.';
  }

  @override
  String get notSynced => 'Not synced';

  @override
  String get practiceUnseenThisWeek =>
      'StudyGo did count practice this week that this app cannot see, such as a word list.';

  @override
  String get noStreak => 'No streak';

  @override
  String studyGoCountAsOf(String age) {
    return 'StudyGo\'s count, as of $age.';
  }

  @override
  String get streakNotThisWeekYet =>
      'At that moment StudyGo had counted no practice for the week yet.';

  @override
  String get neverSynced => 'Never synced.';

  @override
  String syncedAgo(String age) {
    return 'Synced $age.';
  }

  @override
  String get staleWarning =>
      'Anything practised since then is not on this screen.';

  @override
  String get sessionExpired =>
      'The StudyGo sign-in has expired. Sign in again to sync.';

  @override
  String get notSignedIn => 'Not signed in to StudyGo. Sign in to sync.';

  @override
  String signInRunsOut(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days days',
      one: 'tomorrow',
      zero: 'today',
    );
    return 'The StudyGo sign-in runs out $_temp0. Sign in again now to keep syncing.';
  }

  @override
  String get studyGoUnreachable =>
      'Could not reach StudyGo. Check the internet connection, or try again later.';

  @override
  String get practiceUnread =>
      'StudyGo sent something this app could not read. Some practice may be missing.';

  @override
  String get syncIncomplete =>
      'The last sync did not get everything, so these numbers may be low.';

  @override
  String get periodDay => 'day';

  @override
  String get periodWeek => 'week';

  @override
  String get periodMonth => 'month';

  @override
  String get tabDay => 'Day';

  @override
  String get tabWeek => 'Week';

  @override
  String get tabMonth => 'Month';

  @override
  String previousPeriod(String period) {
    return 'Previous $period';
  }

  @override
  String nextPeriod(String period) {
    return 'Next $period';
  }

  @override
  String backToThisPeriod(String period) {
    return 'Back to this $period';
  }

  @override
  String periodNotStarted(String period) {
    return 'This $period has not started yet.';
  }

  @override
  String get nothingToReport =>
      'Nothing has been synced yet, so there is nothing to report.';

  @override
  String comparedWith(String range) {
    return 'Compared with $range.';
  }

  @override
  String periodNotOver(String period) {
    return 'So far — this $period is not over.';
  }

  @override
  String whatHePractised(String practised) {
    return 'What he practised — $practised';
  }

  @override
  String get accuracyBySubject => 'Accuracy by subject';

  @override
  String get noSubjectPractice => 'No subject has any practice on record yet.';

  @override
  String noSubjectPracticeLately(int days) {
    return 'No practice in the last $days days.';
  }

  @override
  String get weakSpots => 'Weak spots';

  @override
  String get weakSpotsSubtitle =>
      'Topics with wrong or skipped answers, most recent and most frequent first.';

  @override
  String get nothingFlagged => 'Nothing flagged.';

  @override
  String get nothingFlaggedDetail =>
      'No topic has a wrong or skipped answer on record that a later clean attempt has not already cleared.';

  @override
  String showingHighestRanked(int limit, int total) {
    return 'Showing the $limit highest-ranked of $total.';
  }

  @override
  String lastMissedOn(String day) {
    return 'Last missed a question on $day';
  }

  @override
  String lastMissedThenPractised(String missed, String day) {
    return '$missed, practised again on $day.';
  }

  @override
  String get flagDifficultAlso => 'StudyGo also marks this topic as difficult.';

  @override
  String get flagDifficult => 'StudyGo marks this topic as difficult.';

  @override
  String get worthGoingBackTo => 'Worth going back to';

  @override
  String get worthGoingBackToSubtitle =>
      'Topics he had, and has not practised since. Longest untouched relative to how much practice they had, first.';

  @override
  String get nothingDueRevisit => 'Nothing due a revisit.';

  @override
  String nothingDueRevisitDetail(int days) {
    return 'Every topic with three or more questions in the last $days days has either been practised recently enough, or is already listed as a weak spot above.';
  }

  @override
  String showingLongestUntouched(int limit, int total) {
    return 'Showing the $limit longest untouched of $total.';
  }

  @override
  String daysAgoAndDate(String days, String date) {
    return '$days ago · $date';
  }

  @override
  String get bookedLessons => 'Booked lessons';

  @override
  String get bookedLessonsSubtitle => 'Signed up for. These are commitments.';

  @override
  String get nothingBooked => 'Nothing booked.';

  @override
  String get nothingBookedDetail =>
      'The last sync found no lesson signed up for after now.';

  @override
  String showingSoonest(int limit, int total) {
    return 'Showing the $limit soonest of $total.';
  }

  @override
  String get recommendedNotBooked => 'Recommended, not booked';

  @override
  String get recommendedNotBookedSubtitle =>
      'StudyGo suggests these. Nobody has signed up.';

  @override
  String get nothingRecommended => 'Nothing suggested.';

  @override
  String get nothingRecommendedDetail =>
      'The last sync found no lesson StudyGo suggests after now. Suggestions disappear once their date passes.';

  @override
  String get recommendedByStudyGo => 'Recommended by StudyGo, not booked.';

  @override
  String get availableToBook => 'Available to book';

  @override
  String get availableToBookSubtitle =>
      'Also on offer for his year. Nobody has signed up and StudyGo has not suggested these.';

  @override
  String get nothingAvailable => 'Nothing else on offer.';

  @override
  String get nothingAvailableDetail =>
      'The last sync found no other lesson for his school year after now.';

  @override
  String lessonLength(int minutes) {
    return '$minutes min';
  }

  @override
  String upcomingInSeries(int count) {
    return 'StudyGo counts $count upcoming in this series; only this one has a time.';
  }

  @override
  String get suggestedPractice => 'Suggested practice';

  @override
  String get suggestedPracticeSubtitle =>
      'Topics StudyGo suggests with no attempt on record, the ones it marks difficult first. Then the chapters it suggests.';

  @override
  String get nothingWaiting => 'Nothing waiting.';

  @override
  String get nothingWaitingDetail =>
      'StudyGo suggests no chapter, and no topic without an attempt on record.';

  @override
  String topicsDone(int done, int total) {
    return 'Topics done: $done of $total';
  }

  @override
  String showingOf(int limit, int total) {
    return 'Showing $limit of $total.';
  }

  @override
  String startingNow(String date) {
    return 'Starting now, $date';
  }

  @override
  String startedAgo(String minutes, String date) {
    return 'Started $minutes ago, $date';
  }

  @override
  String inMinutes(String minutes, String date) {
    return 'In $minutes, $date';
  }

  @override
  String laterToday(String date) {
    return 'Later today, $date';
  }

  @override
  String tomorrowAt(String date) {
    return 'Tomorrow, $date';
  }

  @override
  String inDays(int days, String date) {
    return 'In $days days, $date';
  }

  @override
  String get now => 'Now';

  @override
  String minutesLeftOf(int remaining, int estimate) {
    return '$remaining of $estimate min left';
  }

  @override
  String aboutMinutes(int estimate) {
    return 'about $estimate min';
  }

  @override
  String aboutMinutesLeft(int remaining) {
    return 'about $remaining min left';
  }

  @override
  String get noTimeEstimate => 'no time estimate';

  @override
  String get appTitle => 'Progress';

  @override
  String get syncing => 'Syncing…';

  @override
  String get syncNow => 'Sync now';

  @override
  String get signInAnotherAccount => 'Sign in with another account';

  @override
  String get earnedTimeBelowThreshold =>
      'Practice counted, but the PC asks for more before it adds time.';

  @override
  String get earnedTimeGateOpened =>
      'Practice counted: the PC is unlocked for today. Extra time takes more practice.';

  @override
  String get earnedTimeNeedsPairing =>
      'Practice done, but PC time was not added — link this device to Nestwatch again.';

  @override
  String get earnedTimeNotConfigured =>
      'Practice done, but PC time was not added — switch the StudyGo integration on in Nestwatch.';

  @override
  String get earnedTimeGrantedUnknown => 'Earned PC time';

  @override
  String earnedTimeGrantedYesterday(int minutes) {
    return 'Yesterday\'s practice earned $minutes extra minutes on the PC. They have been added to today.';
  }

  @override
  String get earnedTimeGrantedYesterdayUnknown =>
      'Yesterday\'s practice earned extra time on the PC. It has been added to today.';

  @override
  String earnedTimeGranted(int minutes) {
    return 'Earned $minutes minutes of PC time';
  }

  @override
  String get weeklyAim => 'Weekly aim';

  @override
  String earnedTimeProgressReward(int done, int needed, int minutes) {
    return '$done of $needed questions towards $minutes minutes of PC time.';
  }

  @override
  String get nestwatchScopeSwitchedOff =>
      'Linked, but the StudyGo integration is switched off on the PC. Nothing will be added until somebody switches it on under Integrations in Nestwatch.';

  @override
  String get nestwatchScopeNoIntegration =>
      'Linked, but that PC has no StudyGo integration installed. Add StudyGo under Integrations in Nestwatch — pairing again will not install it.';

  @override
  String syncDidNotFinish(String type) {
    return 'The sync did not finish ($type), so nothing new came in.\n\nDiagnostics, in the settings menu, shows what each step did.';
  }

  @override
  String localCopyNotDeleted(String type) {
    return 'The local copy could not be deleted ($type).';
  }

  @override
  String earnedTimeProgress(int done, int needed) {
    return '$done of $needed questions towards PC time.';
  }

  @override
  String earnedTimeTooFast(int skipped) {
    return '$skipped went too fast to count.';
  }

  @override
  String get earnedTimeReached => 'Enough practice for PC time today.';

  @override
  String get pcNotReached => 'The PC has not been reached yet.';

  @override
  String get diagnostics => 'Diagnostics';

  @override
  String get daysAWeekToAimFor => 'Days a week to aim for';

  @override
  String get noAim => 'No aim';

  @override
  String get openingDatabase => 'Opening the local database…';

  @override
  String couldNotReadEvents(String type) {
    return 'The stored practice could not be read ($type).';
  }

  @override
  String get loading => 'Loading…';

  @override
  String get practiceReport => 'Practice report';

  @override
  String get nothingToShowYet => 'Nothing to show yet';

  @override
  String get firstRunIntro =>
      'This screen shows practice once it has been fetched. There are two steps, and they only need doing in order the first time:';

  @override
  String get stepSignIn => 'Sign in';

  @override
  String get stepSignInDetail =>
      'Opens StudyGo\'s own login page. The app never sees the password — it reads the sign-in afterwards.';

  @override
  String get stepSync => 'Sync';

  @override
  String get stepSyncDetail =>
      'Fetches the practice history and works out the numbers on this screen. The first run takes a few minutes and is paced deliberately; later runs are seconds.';

  @override
  String get openDebugShell => 'Open Diagnostics';

  @override
  String fetchingFromStudyGo(String elapsed) {
    return 'Fetching practice from StudyGo — $elapsed';
  }

  @override
  String get stopSync => 'Stop';

  @override
  String get stoppingSync => 'Stopping after this request—';

  @override
  String get syncStopped =>
      'Sync stopped. What had arrived by then has been kept.';

  @override
  String get whyStreaksDiffer => 'Why the two numbers differ';

  @override
  String get close => 'Close';

  @override
  String weekShareHeading(String range) {
    return 'StudyGo practice, $range';
  }

  @override
  String get weekSoFar => 'This week so far';

  @override
  String get weekWhole => 'That week';

  @override
  String weekTotalMinutes(String minutes) {
    return '$minutes in all.';
  }

  @override
  String weekWorthSittingWith(String topic) {
    return 'Worth sitting down with: $topic.';
  }

  @override
  String get shareThisWeek => 'Share';

  @override
  String get practiceOverTime => 'Practice over time';

  @override
  String get practiceOverTimeSubtitle =>
      'One bar per week. Weeks with nothing in them are shown as gaps rather than skipped.';

  @override
  String get volumeMinutes => 'Minutes';

  @override
  String get volumeQuestions => 'Questions';

  @override
  String volumeSoFar(String value) {
    return '$value so far';
  }

  @override
  String get notEnoughWeeks => 'Not enough weeks yet.';

  @override
  String get notEnoughWeeksDetail =>
      'Two weeks of practice on record is the least that can show a change. One bar is a number, not a shape.';

  @override
  String get notNow => 'Not now';

  @override
  String get backUp => 'Back up';

  @override
  String backUpLast(String date) {
    return 'Last made $date';
  }

  @override
  String backUpLastNotSaved(String date, String button) {
    return 'Last made $date. Not saved with “$button” yet.';
  }

  @override
  String backUpSavedOn(String date) {
    return 'Saved outside the app on $date';
  }

  @override
  String get backUpNotYet => 'Not made yet';

  @override
  String get backUpExplain =>
      'Makes a copy of everything this app has recorded, locked with a passphrase you choose. The copy can be opened on another device; this one cannot open it without the passphrase either.\n\nWorth doing before you change phones, reinstall, or reset. A sync afterwards fetches back only what StudyGo still shows. Earlier chapter tests and exercises it no longer shows do not come back, and nor does the record of when this app checked and found nothing had changed.';

  @override
  String get passphrase => 'Passphrase';

  @override
  String get passphraseAgain => 'Type it again';

  @override
  String get showPassphrase => 'Show the passphrase';

  @override
  String get hidePassphrase => 'Hide the passphrase';

  @override
  String get passphraseMismatch => 'Those two do not match.';

  @override
  String get passphraseTooShort => 'Use at least eight characters.';

  @override
  String get passphraseWarning =>
      'Nothing here can recover this passphrase. Without it the backup cannot be opened, by anyone.';

  @override
  String get backUpDone =>
      'Backup made. Keep it somewhere you will still have it if this device is gone.';

  @override
  String get backUpSaved =>
      'Backup saved. It opens only with the passphrase you chose.';

  @override
  String backUpOnlyInside(String button) {
    return 'This backup is only inside the app, and is lost if the app is. To keep one elsewhere, back up again and choose “$button”.';
  }

  @override
  String backUpFailed(String type) {
    return 'The backup could not be made ($type).';
  }

  @override
  String get restore => 'Restore a backup';

  @override
  String get restoreExplain =>
      'Opens a backup made by this app on this or another device. You will need the passphrase it was locked with.\n\nThis replaces everything this app has on this device now. Practice from after the backup comes back with the next sync, as far as StudyGo still shows it. There is no undo.';

  @override
  String get restoreWrongPassphrase =>
      'That passphrase does not open this backup.';

  @override
  String get restoreDamaged =>
      'This backup is damaged and cannot be restored. Try another copy of it. Nothing on this device has changed.';

  @override
  String restoreFailed(String type) {
    return 'That file could not be restored ($type).';
  }

  @override
  String get restoreDone => 'Backup restored.';

  @override
  String get startAgainTitle => 'Start the local copy again?';

  @override
  String get startAgainBody =>
      'This deletes the copy on this device. It does not touch anything on StudyGo.\n\nA sync afterwards fetches back what StudyGo still shows, which is most of the practice. Earlier chapter tests and exercises it no longer shows do not come back, and nor does the record of when this app checked and found nothing had changed.\n\nThere is no undo.';

  @override
  String get keepIt => 'Keep it';

  @override
  String get deleteAndStartAgain => 'Delete and start again';

  @override
  String get cannotBeReadTitle => 'The local copy cannot be read';

  @override
  String get cannotBeReadBody =>
      'Nothing has happened to the StudyGo account. This app keeps its own copy of what it has fetched, and it is that copy which cannot be read.';

  @override
  String get deleteLocalCopy => 'Delete the local copy and start again';

  @override
  String databaseOpenFailed(String type) {
    return 'The local database could not be opened ($type).\n\nNothing has been lost from StudyGo — this app keeps its own copy, and the copy is what could not be read. Deleting it and syncing again brings back what StudyGo still shows. If you made a backup, delete the copy and restore the backup instead: it has earlier chapter tests too.';
  }

  @override
  String get databaseFromNewerVersion =>
      'This history was saved by a newer version of this app, so this version cannot open it.\n\nNothing is wrong with it. Install the newest version of the app and it opens again.';

  @override
  String get restoreFromNewerVersion =>
      'That backup was made by a newer version of this app. Install the newest version, then restore it.';

  @override
  String keystoreUnavailable(String type) {
    return 'The key that unlocks the local copy could not be read ($type).\n\nThe copy itself has not been touched. This is often temporary: try again, or restart the device first. Deleting the local copy and starting again also works, but it cannot be undone and may ask you to sign in again.';
  }

  @override
  String get tryAgain => 'Try again';

  @override
  String finishedAtRight(
    String day,
    String time,
    String correct,
    String total,
  ) {
    return 'Finished $day at $time · $correct of $total right';
  }

  @override
  String get answerSkipped => 'Skipped';

  @override
  String get answerRight => 'Right';

  @override
  String get answerWrong => 'Wrong';

  @override
  String get theOptions => 'The options:';

  @override
  String get correctAnswer => 'Correct answer';

  @override
  String get givenAnswer => 'Given answer';

  @override
  String chapterTest(String chapter) {
    return 'Chapter test: $chapter';
  }

  @override
  String get testDates => 'Test dates';

  @override
  String get testsComingUp => 'Tests coming up';

  @override
  String get testsComingUpSubtitle => 'On the dates you entered.';

  @override
  String todayAt(String date) {
    return 'Today, $date';
  }

  @override
  String get chapterTestNone => 'No chapter test on record.';

  @override
  String chapterTestDoneOn(String date) {
    return 'Chapter test done on $date.';
  }

  @override
  String get whichChapter => 'Which chapter is the test about?';

  @override
  String get changeTestDate => 'Change the test date';

  @override
  String get pickAnotherDay => 'Pick another day';

  @override
  String get removeTestDate => 'Remove the test date';

  @override
  String get seeQuestions => 'See the questions';

  @override
  String get aboutTopic => 'What is this topic about?';

  @override
  String get topicTextSource => 'StudyGo\'s own explanation.';

  @override
  String get topicTextNone => 'StudyGo sent no explanation with this topic.';

  @override
  String get topicTextDrawing =>
      'StudyGo shows pictures with this, which the app does not fetch.';

  @override
  String allQuestionsOnTopic(String questions) {
    return 'All $questions on this topic';
  }

  @override
  String studyGoGraded(String grade) {
    return 'StudyGo graded it $grade';
  }

  @override
  String studyGoGradedTarget(String grade, String target) {
    return 'StudyGo graded it $grade, against a target of $target';
  }

  @override
  String leftOpenCountedAs(String measured, String counted) {
    return 'Left open for $measured, counted as $counted';
  }

  @override
  String savedFile(String name) {
    return 'Saved $name';
  }

  @override
  String get savedFileReach =>
      'It is kept inside this app. Share it to put it somewhere you can reach — on a phone that is the only way out.';

  @override
  String get savedFileSave =>
      'This copy is inside the app, in a folder that is hard to find. Save one where you can find it.';

  @override
  String exportReady(String name) {
    return '$name is ready';
  }

  @override
  String get exportReadyReach =>
      'Share it to keep it: the app does not keep exports for long. You can make another at any time.';

  @override
  String get exportReadySave =>
      'Save it to keep it: the app does not keep exports for long. You can make another at any time.';

  @override
  String get saveTo => 'Save to…';

  @override
  String saveFailed(String type) {
    return 'It could not be saved there ($type). Try another place.';
  }

  @override
  String get share => 'Share';

  @override
  String get shareSubject => 'StudyGo practice';

  @override
  String exportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get export => 'Export';

  @override
  String thisPeriodAsPdf(String period) {
    return 'This $period as a PDF';
  }

  @override
  String thisPeriodAsSpreadsheet(String period) {
    return 'This $period as a spreadsheet';
  }

  @override
  String get everyAttemptAsSpreadsheet => 'Every attempt as a spreadsheet';

  @override
  String get reportNoPeriod =>
      'No period was selected for this export, so there is nothing here to report.';

  @override
  String generatedOn(String date) {
    return 'Generated on $date.';
  }

  @override
  String pageNumber(int n) {
    return 'Page $n';
  }

  @override
  String get reportNothingSynced =>
      'Nothing has been synced from StudyGo yet, so this page reports what this app has seen, which is nothing. It is not a statement about practice.';

  @override
  String reportPeriodNotStarted(String period) {
    return 'This $period has not started yet. Every figure below is zero because nothing has had the chance to happen.';
  }

  @override
  String reportPeriodNotOver(String period, String date) {
    return 'This $period is not over. The figures below are a running count as at $date, not a final one.';
  }

  @override
  String reportRecordBeginsLater(String period, String date) {
    return 'This app has no record reaching back to the start of this $period, so the figures below are a floor rather than a count: the record begins on $date.';
  }

  @override
  String acrossExercises(String figure, String exercises) {
    return '$figure, over $exercises';
  }

  @override
  String get reportTrendMeasuredFrom =>
      'Measured from the day this report was taken, not from the period above.';

  @override
  String get reportStreakNotSynced =>
      'StudyGo\'s own count has not been synced.';

  @override
  String get reportStreakNone => 'StudyGo counts no streak.';

  @override
  String reportStreakWeeks(String weeks) {
    return 'StudyGo counts $weeks.';
  }

  @override
  String reportStreakSnapshot(String when) {
    return 'StudyGo\'s count, from a snapshot taken $when.';
  }

  @override
  String get sectionPractice => 'Practice';

  @override
  String get figureTimePractised => 'Time practised';

  @override
  String get figureExercisesFinished => 'Exercises finished';

  @override
  String get figureQuestionsAttempted => 'Questions attempted';

  @override
  String get figureOfThose => 'Of those';

  @override
  String get figureAccuracy => 'Accuracy';

  @override
  String get figureTopicsPractised => 'Topics practised';

  @override
  String get figureChaptersTouched => 'Chapters touched';

  @override
  String comparedWithRange(String range) {
    return 'Compared with $range';
  }

  @override
  String get sectionStreak => 'Streak';

  @override
  String lastPractisedOn(String date) {
    return 'Last practised on $date.';
  }

  @override
  String get sectionAccuracyBySubjectPeriod =>
      'Accuracy by subject, in this period';

  @override
  String get noSubjectInPeriod =>
      'No subject has practice on record in this period.';

  @override
  String get sectionAccuracyTrend => 'Accuracy trend';

  @override
  String get sectionWeakSpots => 'Weak spots';

  @override
  String get nothingFlaggedFull =>
      'Nothing flagged. No topic has a wrong or skipped answer on record that a later clean attempt has not already cleared.';

  @override
  String get sectionUpcomingLessons => 'Upcoming lessons';

  @override
  String get upcomingLessonsSubtitle =>
      'What StudyGo had on the calendar when this report was taken.';

  @override
  String get noLessonsScheduled =>
      'No lessons scheduled. The last sync found nothing booked or recommended after that point.';

  @override
  String get practisedOnThisDay => 'Practised on this day.';

  @override
  String get noPracticeOnThisDay => 'No finished exercise on this day.';

  @override
  String get practisedInThisWeek => 'Practised in this week.';

  @override
  String get noPracticeInThisWeek => 'No finished exercise in this week.';

  @override
  String get practisedInThisMonth => 'Practised in this month.';

  @override
  String get noPracticeInThisMonth => 'No finished exercise in this month.';

  @override
  String get reportTitleDaily => 'Daily report';

  @override
  String get reportTitleWeekly => 'Weekly report';

  @override
  String get reportTitleMonthly => 'Monthly report';

  @override
  String get notMeasured => 'not measured, no questions answered';

  @override
  String theNextDay(String date) {
    return 'the next day, $date';
  }

  @override
  String inDaysLower(int days, String date) {
    return 'in $days days, $date';
  }

  @override
  String get pdfDocumentTitle => 'StudyGo practice report';

  @override
  String get unitMinutes => 'minutes';

  @override
  String get unitQuestions => 'questions';

  @override
  String trendWindow(int days, String end) {
    return '$days days to $end, against the $days before';
  }

  @override
  String get settings => 'Settings';

  @override
  String get nestwatchTitle => 'PC time';

  @override
  String get nestwatchExplain =>
      'When enough practice is done, this app can add PC time on the computer Nestwatch is watching. Nestwatch decides how many minutes. In Nestwatch, open Integrations and press Pair on the StudyGo row. A plain pairing link is meant for the dashboard app and would give this app far more access than it needs.';

  @override
  String get nestwatchPasteLink => 'Paste the integration link';

  @override
  String get nestwatchLink => 'Link';

  @override
  String get nestwatchUnlink => 'Unlink';

  @override
  String nestwatchLinked(String authority) {
    return 'Linked to $authority';
  }

  @override
  String get nestwatchNotLinked => 'Not linked to a Nestwatch yet';

  @override
  String get nestwatchBadLink =>
      'That does not look like a Nestwatch link. Copy the whole line, including the part after the #.';

  @override
  String get nestwatchLinkRefused =>
      'Nestwatch did not accept that link. They expire after 15 minutes and work once — ask it for a new one.';

  @override
  String get nestwatchLinkedNow =>
      'Linked. PC time will be added after enough practice.';

  @override
  String get nestwatchLinkWrongScope =>
      'That link was not made for this app. In Nestwatch, open Integrations and press Pair on the StudyGo row — a dashboard link would give this app far more access than adding PC time needs.';

  @override
  String get nestwatchScopeVerified =>
      'Checked: this link may only add PC time.';

  @override
  String get nestwatchScopeUnknown =>
      'Could not check what this link may do just now.';

  @override
  String get nestwatchScopeUnreached =>
      'Could not reach the PC just now. If it is on, its address may have changed: unlink, then link again.';

  @override
  String get nestwatchScopeLapsed =>
      'The PC no longer accepts this link. Unlink, then link again to keep earning PC time.';

  @override
  String get nestwatchLinkKeyMissing =>
      'This device no longer holds the key for this link, so it cannot add PC time. Unlink, then link again.';

  @override
  String get nestwatchScopeWrong =>
      'This is the wrong kind of link: it gives this app more access than adding PC time needs. Unlink, then link again with the integration link.';

  @override
  String get nestwatchQuestionsNeeded => 'Questions needed each day';

  @override
  String nestwatchFewerQuestions(int count) {
    return '$count fewer questions';
  }

  @override
  String nestwatchMoreQuestions(int count) {
    return '$count more questions';
  }

  @override
  String get language => 'Language';

  @override
  String get languageFollowDevice => 'Follow the device';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageDutch => 'Dutch';

  @override
  String get noExercisesInPeriod => 'No exercises finished in this period.';

  @override
  String otherExercisesNotFetched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count other exercises on this topic have not had their questions fetched, so they are not listed.',
      one:
          'One other exercise on this topic has not had its questions fetched, so it is not listed.',
    );
    return '$_temp0';
  }

  @override
  String get topicNotNamed => 'Topic not named';

  @override
  String get answersAddUpDifferently =>
      'The count is StudyGo\'s own. The answers below add up differently, and StudyGo does not say at which question.';

  @override
  String get questionsNotFetched =>
      'The questions for this topic have not been fetched yet. Sync again and they will appear here.';

  @override
  String get hideHisAnswer => 'Hide his answer';

  @override
  String get showHisAnswer => 'Show his answer';

  @override
  String get questionTextNotKept =>
      'The question itself was not kept when this was last read. Sync once and it will be recovered from what is already stored.';

  @override
  String get answeredNothingSkipped => 'nothing — this one was skipped';

  @override
  String get answeredByDrawing => 'by drawing, so there is no text to show';

  @override
  String get givenSuffix => '· given';

  @override
  String get signInToStudyGo => 'Sign in to StudyGo';

  @override
  String get loginStillExpired =>
      'That is the sign-in that ran out. Sign in on this page first.';

  @override
  String get loginNothingYet =>
      'Not signed in yet. Sign in on this page first.';

  @override
  String get iHaveSignedIn => 'I\'ve signed in';

  @override
  String get doneSigningIn => 'Done';

  @override
  String get sessionCaptured => 'Signed in. You can close this page.';

  @override
  String get questionIncludedDrawing =>
      'This question included a drawing, which the app does not fetch. StudyGo shows it in full.';

  @override
  String sessionCouldNotBeRead(String type) {
    return 'The saved sign-in could not be read from this device\'s secure storage ($type).\n\nSigning in again may fix it. If it keeps happening, the storage itself is refusing — nothing has been lost from StudyGo.';
  }

  @override
  String sessionCouldNotBeSaved(String type) {
    return 'Signed in, but the sign-in could not be stored in this device\'s secure storage ($type).\n\nSyncing works until the app closes. After that it will ask you to sign in again, every time, until the storage accepts it.';
  }
}
