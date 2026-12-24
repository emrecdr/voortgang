import '../metrics/goal.dart';
import '../metrics/metrics.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';
import '../parser/parser_service.dart';
import '../store/database.dart';

/// Everything the dashboard needs out of the store, read once.
///
/// **One record rather than five fields set by five `setState` calls.** The
/// screen used to hold the events, the goal, the earn bar, the reward and the
/// linked flag as separate mutable fields, filled by one method that also
/// owned the loading flag and the error taxonomy. Every new thing the screen
/// needs — a sync history, a backup flag, a second child — was another field
/// on a widget that had already passed twelve hundred lines.
///
/// The split is the one Flutter's own architecture guide describes: the view
/// renders and holds view state, something beneath it talks to the store. No
/// package is needed for that and none is recommended; this is a plain Dart
/// class with one method.
///
/// It is also what makes the read testable without a widget. The queries, the
/// fact that there is exactly one of each, and the rule that an error is
/// reduced to a type before it can be rendered are all assertable here, where
/// before they could only be reached by pumping a screen with a database
/// under it.
class DashboardLoader {
  const DashboardLoader(this.database);

  final AppDatabase database;

  /// Reads the events and the settings in one pass.
  ///
  /// Never throws. The screen's job on failure is to say so, and a loader
  /// that threw would put the taxonomy back in the widget — which is where
  /// the leak described on [DashboardData.errorType] came from.
  Future<DashboardData> load() async {
    try {
      // With which standing facts are still current, so a booking StudyGo
      // has dropped is not still listed. See `MetricsEngine.standsNow`.
      final (:events, :current) = await ParsedEventStore(database)
          .allEventsWithCurrent(MetricsEngine.standsNow);
      // Read beside the events for the reason the goal is: one load answers
      // all of them, so the header cannot render a bar against a stale event
      // list and report a number nobody could reproduce.
      //
      // One query rather than four. These are four fields of the same
      // singleton row, and each accessor ran its own `where id = singleton`
      // select — four sequential round-trips to drift's background isolate,
      // on every load, every pull-to-refresh and after every sync.
      final settings = await PreferencesStore(database).dashboardSettings();
      // One column, no decoding. See `SnapshotStore.lastSuccessfulFetchAt`
      // for why the header cannot take this from the events.
      final lastAnswered = await SnapshotStore(database).lastSuccessfulFetchAt();
      return DashboardData(
        events: events,
        current: current,
        lastAnswered: lastAnswered,
        goal: settings.goal,
        earnBar: settings.earnQuestions,
        earnReward: settings.earnMinutes,
        nestwatchLinked: settings.nestwatchLinked,
        testDates: await PreferencesStore(database).testDates(),
        practiceUnread: lastAnswered != null &&
            await ParsedEventStore(database).practiceUnreadSince(
                lastAnswered.subtract(const Duration(days: 14))),
      );
    } catch (error) {
      // **A type, never the object**, and narrowed here rather than at the
      // render site. `EventCodec.decode` calls `jsonDecode` on a payload;
      // Dart's `FormatException` quotes the source it choked on; and that
      // source is the column holding the free text a child typed into an
      // exercise. One corrupt byte once printed a child's answer onto the
      // parent's dashboard. Narrowing at the point of capture is what makes
      // that unsayable, rather than leaving it to whoever next writes the
      // render line to remember.
      return DashboardData.failed(error.runtimeType.toString());
    }
  }
}

/// One store read, as the screen consumes it.
class DashboardData {
  const DashboardData({
    required this.events,
    required this.current,
    this.lastAnswered,
    this.goal,
    this.earnBar,
    this.earnReward,
    this.nestwatchLinked = false,
    this.testDates = const {},
    this.practiceUnread = false,
  }) : errorType = null;

  const DashboardData.failed(String this.errorType)
      : events = const [],
        current = const {},
        lastAnswered = null,
        goal = null,
        earnBar = null,
        earnReward = null,
        nestwatchLinked = false,
        testDates = const {},
        practiceUnread = false;

  final List<StudyGoEvent> events;

  /// The standing facts StudyGo's latest answers still carry, each with the
  /// time of that answer. See `MetricsEngine.standingAt`.
  final Map<StudyGoEvent, DateTime> current;

  /// When StudyGo last answered with a success, or null if it never has.
  final DateTime? lastAnswered;

  /// The weekly aim, or null when none is set.
  final PracticeGoal? goal;

  /// The daily question bar, and whether there is a PC to earn time on.
  ///
  /// Two fields rather than one nullable, because they answer different
  /// questions and the wrong conflation is tempting: a household that has
  /// linked a Nestwatch but never set a bar has [earnBar] null and still
  /// earns, on `EarnedProgress.defaultQuestions`. Only [nestwatchLinked]
  /// decides whether any of this is on screen.
  final int? earnBar;

  /// The PC's reward, as Nestwatch last reported it, or null when it has not
  /// said. Cached by the pairing screen; see `nestwatch_dialog.dart`.
  final int? earnReward;

  final bool nestwatchLinked;

  /// The day of each test at school a parent entered, by chapter id. Days that
  /// have passed are still in it.
  final Map<int, CalendarDay> testDates;

  /// Whether practice StudyGo sent lately could not be read. See
  /// [ParsedEventStore.practiceUnreadSince].
  final bool practiceUnread;

  /// The *type* of whatever stopped the read, or null.
  final String? errorType;

  bool get failed => errorType != null;
}
