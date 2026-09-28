import '../api/endpoints.dart';
import '../api/studygo_client.dart';
import '../sync/sync_service.dart';
import 'response_digest.dart';

/// One line per endpoint, so the streak gap can be investigated in one tap
/// instead of five.
///
/// **What this exists for.** StudyGo counts thirteen consecutive days where
/// the exercise endpoints show three, and the difference has always been
/// "word lists, quizzes and live battles this app cannot see". Six endpoints
/// were observed during a browse session and catalogued in [Endpoints]
/// without being understood; several plausibly hold that missing practice,
/// and until one of them is read, every number the app produces is computed
/// over a fraction of what actually happened.
///
/// The debug shell could already probe each of them with one tap. What it
/// could not do is *compare* them: each probe replaces the last, and deciding
/// whether a response holds dated practice meant reading a wall of JSON six
/// times and remembering the first by the time you reached the sixth. This
/// renders all six as a table.
///
/// **It reports facts and refuses to judge.** There is no "looks like
/// practice" verdict, because that judgement depends on what the keys mean
/// and this cannot know. Status, size, how many date-carrying fields, **how
/// many distinct days those dates cover and over what span**, and the
/// top-level shape — then a human decides.
///
/// **The days were added because the field count could not carry the
/// question.** That count is of *paths*, and every element of a JSON array
/// shares one path, so an endpoint returning a year of dated practice and one
/// returning a single `generated_at` both printed `1 dated field`. Measured,
/// not supposed. Since the whole purpose here is telling those two apart, the
/// line said nothing useful about five of the six endpoints it was written
/// for.
///
/// Days rather than instants, and a span as well as a count, because they are
/// different halves of one question: forty timestamps inside one afternoon is
/// a busy log, and forty days across a term is the history the streak gap is
/// made of.
///
/// **It carries no content.** Everything here comes from
/// [ResponseDigest.dateFields] and [ResponseDigest.shapeOf], which report key
/// names and date values only; vocabulary, answers and personal fields never
/// enter a row. That is what makes a sweep safe to copy out of the shell and
/// paste into a plan, which is the whole point of producing it as text.
class SweepRow {
  const SweepRow({
    required this.endpoint,
    required this.statusCode,
    required this.bytes,
    required this.dateFieldCount,
    required this.days,
    required this.shape,
    required this.error,
    this.durationPaths = const [],
  });

  /// The path that was asked for.
  final String endpoint;

  /// Null when the request never got an answer — see [error].
  final int? statusCode;

  final int bytes;

  /// How many distinct paths in the body carry something that parses as a
  /// date. The single most informative number here: an endpoint with no dated
  /// fields cannot supply history however interesting its shape.
  ///
  /// Null when the body was not JSON.
  final int? dateFieldCount;

  /// The distinct calendar days the body's dated fields mention, sorted.
  ///
  /// **What [dateFieldCount] could not say.** That count is of *paths*, and
  /// every element of a JSON array shares one path — so an endpoint returning
  /// a year of dated practice and an endpoint returning a single
  /// `generated_at` both reported one dated field. Measured, not supposed:
  /// both printed `1 dated field` before this existed, and the question this
  /// whole class is for is which of them holds the missing practice.
  ///
  /// Empty when the body was not JSON or carried no dates.
  final List<String> days;

  /// The top-level shape, or null when the body was not JSON.
  final String? shape;

  /// The transport failure, when there was one.
  final String? error;

  /// The paths holding an amount of time, sorted — names only, like
  /// [dateFieldCount] is a count only. See [ResponseDigest.durationFields].
  ///
  /// Added 2026-09-27 to answer where StudyGo keeps the reading and lesson
  /// time it shows per chapter, which the date pass could not see.
  final List<String> durationPaths;

  /// Reads one response into a row.
  ///
  /// Takes the pieces rather than a `RawResponse` so this stays testable
  /// without constructing one, and so the transport-failure case — which has
  /// no response at all — goes through the same function as the rest.
  factory SweepRow.of(
    String endpoint, {
    int? statusCode,
    String body = '',
    String? error,
  }) {
    final dates = body.isEmpty ? null : ResponseDigest.dateFields(body);
    return SweepRow(
      endpoint: endpoint,
      days: body.isEmpty ? const [] : ResponseDigest.datedDays(body),
      statusCode: statusCode,
      bytes: body.length,
      dateFieldCount: dates?.length,
      shape: body.isEmpty ? null : ResponseDigest.shapeOf(body),
      error: error,
      durationPaths: body.isEmpty
          ? const []
          // Parenthesised: a cascade binds looser than `?:`, so without them
          // `..sort()` lands on the whole conditional — including the const
          // list above, which throws when sorted.
          : ([...?ResponseDigest.durationFields(body)?.keys]..sort()),
    );
  }

  /// Whether this endpoint is worth reading properly.
  ///
  /// Deliberately weak: a 2xx that parsed as JSON and carries at least one
  /// dated field. It does not claim the dates are practice — that is the
  /// judgement this class refuses to make — only that the endpoint cleared
  /// the bar below which no amount of reading would help.
  bool get carriesDates => (statusCode ?? 0) >= 200 &&
      (statusCode ?? 0) < 300 &&
      (dateFieldCount ?? 0) > 0;

  /// The time fields whose own names do not call them estimates.
  List<String> get spentPaths => durationPaths
      .where((path) => !ResponseDigest.isNamedAsEstimate(path))
      .toList();

  /// Whether a 2xx body holds an amount of time that is not named as a
  /// forecast — the candidate for "time he actually spent". Estimates alone
  /// do not count: they are the same for every student.
  bool get carriesTimeSpent =>
      (statusCode ?? 0) >= 200 &&
      (statusCode ?? 0) < 300 &&
      spentPaths.isNotEmpty;

  /// One line, aligned enough to scan a column at a time.
  @override
  String toString() {
    // redaction-ok: [error] is a `String?` that only ever holds a type. It is
    // filled at one site — `SweepRow.of(path, error: '${error.runtimeType}')`
    // below — so the redaction has already happened by the time this renders,
    // and the name is the only thing here that looks like an exception.
    if (error != null) return '$endpoint  —  failed: $error';
    // Three states, not two. An empty body and a body that failed to parse
    // are different findings — the first is an endpoint with nothing to say,
    // the second is a maintenance page or a shape nobody expected — and
    // calling both "not JSON" would send a reader looking for the wrong
    // problem.
    final dates = bytes == 0
        ? 'empty'
        : dateFieldCount == null
            ? 'not JSON'
            : '$dateFieldCount dated '
                '${dateFieldCount == 1 ? 'field' : 'fields'}';
    final time = durationPaths.isEmpty
        ? ''
        : ', ${durationPaths.length} time '
            '${durationPaths.length == 1 ? 'field' : 'fields'}';
    return '$endpoint  ->  $statusCode  ${_size(bytes)}  $dates$_coverage$time'
        '${shape == null ? '' : '\n    ${shape!}'}';
  }

  /// ", 47 days 2026-02-11…2026-09-01" — or nothing when there are no dates.
  ///
  /// The span as well as the count, because they answer different halves of
  /// the same question: a hundred days all inside one week is a busy log, and
  /// a hundred days spread over a term is the practice history this sweep is
  /// looking for. Absent rather than "0 days" when there is nothing dated —
  /// the field count already said that, and repeating it would push the shape
  /// off the line.
  String get _coverage {
    if (days.isEmpty) return '';
    final span = days.length == 1 ? days.first : '${days.first}…${days.last}';
    return ', ${days.length} ${days.length == 1 ? 'day' : 'days'} $span';
  }

  /// "  — 84 days" for the verdict list, or nothing when there are none.
  ///
  /// Shorter than [_coverage]: the verdict is a ranking and the span is
  /// already on the detail line below it.
  String get _verdictDays => days.isEmpty
      ? ''
      : '  — ${days.length} ${days.length == 1 ? 'day' : 'days'}';

  static String _size(int bytes) => bytes < 1024
      ? '${bytes}B'
      : '${(bytes / 1024).toStringAsFixed(1)}KB';
}

/// The endpoints a sweep covers.
///
/// **Derived from [Endpoints], not written out again.** The debug shell used
/// to carry its own copy of these paths as string literals beside the
/// constants that already defined them — two representations of one fact,
/// where the catalogue exists precisely so that "have we only ever called
/// what we observed?" is answerable by reading one file. A path added there
/// and forgotten here would be unprobeable; one removed there and left here
/// would be a call the catalogue does not sanction.
///
/// The ids are the shell's, not the catalogue's: 683160 and 28 are the quiz
/// and subject this account was observed opening, and a 404 on either means
/// that item expired rather than that the path is wrong.
abstract final class EndpointSweep {
  /// Observed being requested by StudyGo's own client, catalogued, and not
  /// yet understood. In the order most likely to hold the missing practice.
  static final List<String> unmapped = [
    // A quiz is practice, it is not an exercise, and it is exactly the kind
    // of thing the streak counts and this app does not. See Endpoints.
    Endpoints.userQuiz(683160),
    Endpoints.folders,
    Endpoints.addedItems,
    Endpoints.practiceableItemsCreated,
    Endpoints.suggestedSubjects,
    Endpoints.subject(28),
  ];

  /// The endpoints sync already understands, for the shell's other shortcuts.
  ///
  /// Here for the same reason as [unmapped]: so the shell names them once.
  static final List<String> mapped = [
    Endpoints.userData,
    Endpoints.itemsOverview,
    Endpoints.recentItems,
    Endpoints.scheduledLessons,
    // One topic and one exercise the account actually did, from the HAR.
    Endpoints.topic(1620),
    Endpoints.exerciseResults(409016402),
    Endpoints.exerciseQuestions(409016402),
  ];

  /// Probes every endpoint in [unmapped] and returns a row for each.
  ///
  /// **Here rather than in the composition root, which is where it was
  /// written.** `main.dart` had just been emptied of the debug shell, and
  /// putting eighty lines of it back the next day left the app's entry point
  /// owning a traversal again — and left [report], the most user-facing part
  /// of the feature, private and therefore untested.
  ///
  /// Paced at the interval `SyncService` chose, imported rather than repeated
  /// so the courtesy is one decision. Six requests issued as fast as the
  /// network allows is a burst no human browsing StudyGo could produce.
  ///
  /// [onProgress] is called after each row so a screen can fill in as it
  /// goes; a sweep takes a couple of seconds and one that renders at the end
  /// looks hung for all of them. [delay] exists to be replaced, for the
  /// reason `SyncService.delay` gives: a test that really waited would be a
  /// test nobody runs.
  static Future<List<SweepRow>> run(
    StudyGoClient client, {
    Duration interval = SyncService.defaultRequestInterval,
    Future<void> Function(Duration) delay = _sleep,
    void Function(List<SweepRow> rows)? onProgress,
  }) async {
    final rows = <SweepRow>[];
    for (final path in unmapped) {
      if (rows.isNotEmpty) await delay(interval);
      try {
        final response = await client.fetch(path);
        rows.add(SweepRow.of(path,
            statusCode: response.statusCode, body: response.body));
      } catch (error) {
        // The type and nothing else, for the reason every other catch in this
        // project gives: an exception's message can quote what produced it.
        rows.add(SweepRow.of(path, error: '${error.runtimeType}'));
      }
      onProgress?.call(List.unmodifiable(rows));
    }
    return rows;
  }

  /// The sweep as text, with the endpoints worth reading named at the top.
  ///
  /// The verdict first because it is the answer. After six probes the
  /// question is *which of these should I read*, and putting that under six
  /// paragraphs of shape would leave a reader to derive it themselves.
  ///
  /// The "none of them" line appears only once every endpoint has been tried,
  /// because a partial sweep has not established anything about the ones it
  /// has not reached yet.
  static String report(List<SweepRow> rows) {
    // **Ordered by coverage, and still not judged.** [carriesDates] is
    // deliberately weak — one dated field is enough — and it has to stay that
    // way, because deciding that a lone `expires_at` is not history is exactly
    // the judgement this class refuses to make. But most APIs stamp
    // *something*, so an unordered list can name all six and answer nothing.
    //
    // Sorting by how many days each covers, and printing that number, gives a
    // reader the one discriminating fact without the class drawing the
    // conclusion from it. Endpoint last in the comparison so the order is
    // total and a test can name the whole list.
    final worth = rows.where((row) => row.carriesDates).toList()
      ..sort((a, b) => b.days.length != a.days.length
          ? b.days.length.compareTo(a.days.length)
          : a.endpoint.compareTo(b.endpoint));
    final lines = <String>['Swept ${rows.length} of ${unmapped.length}.'];
    if (worth.isNotEmpty) {
      lines.add('Carries dated fields, so worth reading properly:');
      lines.addAll(worth.map((row) => '  ${row.endpoint}${row._verdictDays}'));
    } else if (rows.length == unmapped.length) {
      lines.add('None of them carries a dated field. '
          'The streak gap is not in these.');
    }
    // After the date verdict, and under a header that does not begin
    // "Carries": readers of the report — and its tests — find that verdict by
    // its first word and read addresses until the first line that is not one.
    final timed = rows.where((row) => row.carriesTimeSpent).toList();
    if (timed.isNotEmpty) {
      lines.add('Time amounts not named as estimates — possibly time spent:');
      lines.addAll(timed.map(
          (row) => '  ${row.endpoint}: ${row.spentPaths.join(', ')}'));
    } else if (rows.length == unmapped.length) {
      lines.add('None of them carries an amount of time except estimates.');
    }
    lines.add('');
    lines.addAll(rows.map((row) => row.toString()));
    return lines.join('\n');
  }
}

/// The real pause between probes, and the default for [EndpointSweep.run].
///
/// A top-level function because a default value must be a constant
/// expression and a tear-off is one — the same shape `sync_service.dart`
/// uses.
Future<void> _sleep(Duration duration) => Future<void>.delayed(duration);
