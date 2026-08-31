import '../api/endpoints.dart';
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
/// and this cannot know. Status, size, how many date-carrying fields, and the
/// top-level shape — the four things that decide whether an endpoint is worth
/// an afternoon — and then a human decides.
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
    required this.shape,
    required this.error,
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

  /// The top-level shape, or null when the body was not JSON.
  final String? shape;

  /// The transport failure, when there was one.
  final String? error;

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
      statusCode: statusCode,
      bytes: body.length,
      dateFieldCount: dates?.length,
      shape: body.isEmpty ? null : ResponseDigest.shapeOf(body),
      error: error,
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

  /// One line, aligned enough to scan a column at a time.
  @override
  String toString() {
    if (error != null) return '$endpoint  —  failed: $error';
    final dates = dateFieldCount == null
        ? 'not JSON'
        : '$dateFieldCount dated ${dateFieldCount == 1 ? 'field' : 'fields'}';
    return '$endpoint  ->  $statusCode  ${_size(bytes)}  $dates'
        '${shape == null ? '' : '\n    ${shape!}'}';
  }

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
}
