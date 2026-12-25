/// The two panels a parent acts on: topics with recent errors, and the work
/// that is coming.
///
/// Layer 6, and the rule of layer 6 is that nothing here computes anything.
/// Every number on this screen was decided in `lib/metrics/`, where it could
/// be tested without a widget; this file chooses words for them and puts them
/// in an order somebody can read. Five decisions shaped it.
///
/// **The order is layer 5's and is never touched.** [StandingMetrics.weakSpots]
/// arrives ranked by a damped, recency-decayed error rate whose whole argument
/// is written on `TopicWeakSpot.score`, and [StandingMetrics.notStarted]
/// arrives flagged-difficult first and then shortest-remaining first. A
/// `sort` anywhere in this file would silently overrule six hundred lines of
/// reasoning next door, so there is not one. Truncation is the only thing
/// display is allowed to do to a list, and when it happens the panel says so.
///
/// **A row has to say why it is there.** A topic title on its own is not
/// actionable — a parent reading "Aanzichten" cannot tell whether to sit down
/// with him this evening or leave it alone. So every row carries its evidence:
/// how many questions went wrong, how many were skipped, when the last one
/// was, and whether StudyGo agrees. That is also the honesty check on the
/// ranking. A row whose evidence reads thinly is a row a parent can dismiss,
/// which is a property a score alone cannot give them.
///
/// **StudyGo's `difficult` flag is a corroboration, never a reason.**
/// `MetricsEngine.weakSpots` will not list a topic the child has got right,
/// however StudyGo has flagged it — the flag only adjusts the order of topics
/// this app already has errors for. The copy therefore reads "StudyGo also
/// marks this topic as difficult", and the "also" is load-bearing: writing it
/// as the reason for the listing would describe a ranking this app does not
/// have. On [NotStartedTopic] the same flag *is* the headline, because there
/// the topic is a suggestion rather than an observation and a hard topic
/// nobody has started is the most actionable line in the whole report.
///
/// **Nothing a child typed can reach this file.** `QuestionOutcome` holds
/// `givenAnswer` and `expectedAnswer` and redacts both from its `toString`;
/// the types in this file's imports have no field that could carry either, so
/// the guarantee here is structural rather than a matter of care. It is
/// nonetheless asserted in `test/dashboard/focus_test.dart` against a
/// `StandingMetrics` built by the real engine from events that do carry an
/// answer, because "cannot happen" is worth a test exactly when it is cheap.
///
/// **An empty panel is a failure, an empty state is an answer.** A parent
/// looking at a blank box cannot tell "nothing to report" from "the sync
/// broke". Every section here has two lines for its empty case: what the
/// answer is, and what was looked at to reach it.
///
/// **Tone.** This is the parent's view of a child who knows the app exists.
/// It reports; it does not diagnose. No "struggling", no "problem areas", no
/// "needs work" — and equally no softening, because a parent who has to guess
/// what a euphemism meant has been told nothing. Name the topic, count the
/// questions, give the date.
library;

import 'package:flutter/material.dart';

import '../format/copy.dart';
import '../l10n/app_localizations.dart';

import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../metrics/trend_types.dart';
import 'theme.dart';
import 'topic_text_screen.dart';

/// Weak spots, upcoming lessons and suggested practice, stacked.
///
/// Takes the whole of [StandingMetrics] rather than three lists because the
/// three belong to one instant — see the type's own doc for why they are not
/// attached to a period — and splitting them across three call sites is how a
/// caller ends up rendering yesterday's weak spots beside today's lessons.
///
/// The three sections are separately public so Task 5 can place them in two
/// columns on a laptop without this widget having to know about layout.
class FocusPanel extends StatefulWidget {
  const FocusPanel({
    super.key,
    required this.standing,
    this.weakSpotLimit = _defaultLimit,
    this.fadedLimit = _defaultLimit,
    this.lessonLimit = _defaultLimit,
    this.suggestionLimit = _defaultLimit,
    this.collapsible = false,
    this.onAboutTopic,
    this.onSeeQuestions,
    this.tests = const [],
    this.onTestDate,
  });

  /// Null where there is no store to read an explanation from.
  final AboutTopic? onAboutTopic;

  /// Opens the questions he was asked on a weak spot, by topic id and title.
  final void Function(int topicId, String title)? onSeeQuestions;

  /// Tests at school, soonest first. No card at all without one.
  final List<ChapterTestAhead> tests;

  /// Changes the date of a test, by chapter id and title.
  final void Function(int chapterId, String title)? onTestDate;

  /// Fold the sections behind their headers, one open at a time.
  ///
  /// **Narrow layouts only.** On a wide one just the two lists nobody has
  /// signed up for can fold, each on its own. Five sections of
  /// rows is a long scroll on a phone — the panel measured 992dp
  /// against an 811dp viewport before the empty case was gated out, and 528dp
  /// after, which is still most of a screen before the analysis starts. On a
  /// laptop there is a second column and no problem to solve.
  ///
  /// An accordion rather than the two-segment "Lessons / Topics" switch the
  /// audit offered as an alternative: a household that has never had a
  /// tutoring lesson renders no lesson sections at all, so that switch would
  /// have a dead segment on exactly the screens it was meant to tidy.
  final bool collapsible;

  /// How many rows a section shows before it says how many it is hiding.
  ///
  /// Five, which is about a phone screen's worth and is what the debug shell's
  /// readout already settled on. The real reason there is a limit at all is
  /// the backfill: `notStartedTopics` over ~105 suggested topics is a list
  /// nobody scrolls, and a panel that has to be scrolled past to reach the
  /// next one is a panel that hides the next one.
  static const int _defaultLimit = 5;

  /// Everything measured from the reference instant. Rendered as it arrives.
  final StandingMetrics standing;

  final int weakSpotLimit;
  final int fadedLimit;
  final int lessonLimit;
  final int suggestionLimit;

  @override
  State<FocusPanel> createState() => _FocusPanelState();
}

class _FocusPanelState extends State<FocusPanel> {
  /// Which section is open, by its position among the ones being rendered.
  ///
  /// Held here so it survives the dashboard rebuilding around it — a parent
  /// who opens *Weak spots*, pulls to refresh and finds it closed again would
  /// reasonably stop opening it. Not persisted: it is a reading position.
  ///
  /// Null until somebody opens one, and until then the default is the first
  /// section with rows in it rather than the first section. Lessons come
  /// first because they are perishable, but a household that has had tutoring
  /// and has nothing booked this week opened on "Nothing booked." with its
  /// weak spots folded underneath.
  int? _open;

  /// Whether the two lists nobody has signed up for are open on a wide layout.
  ///
  /// Null until a parent folds or opens one, and until then a list is open
  /// when it holds a lesson. Both used to start shut, to keep them from
  /// standing between the lesson he has to be at and the topics he gets
  /// wrong; but a new lesson is something to see before signing up for it,
  /// and a number beside a title did not show it. An empty one stays shut.
  bool? _suggestedOpen;
  bool? _offeredOpen;

  /// The sections this household actually has, in order.
  ///
  /// Built as a list rather than rendered inline because the accordion has to
  /// count them, and the count changes: a household that has never had a
  /// tutoring lesson gets three sections, not five, and "open the first one"
  /// has to mean the first one *it* has.
  List<({Widget Function(SectionCollapse?) build, bool hasRows})> _sections(
      AppLocalizations l) {
    final standing = widget.standing;
    final suggestedOpen =
        _suggestedOpen ?? standing.upcoming.any((l) => !l.isPlanned);
    final offeredOpen = _offeredOpen ?? standing.offered.isNotEmpty;
    return [
      // **Lessons first, analysis after.** They used to sit third, below the
      // weak spots and the fading topics, and the catalogue landed at the
      // bottom of a panel measured at 992dp against an 811dp phone viewport —
      // the thing a parent came to look up, two screens down.
      //
      // The two kinds of content answer different sorts of question. A lesson
      // is operational and perishable: it happens on Thursday at four whether
      // or not anybody looked, and a sign-up closes. Weak spots and fading
      // topics are analytical and stable — they were true last week and will
      // be true tomorrow, and nothing is lost by reading them second.
      //
      // Gated on [StandingMetrics.tutoringSeen] rather than on the lists
      // being non-empty: a household that uses tutoring and has nothing on
      // this week is asking "is anything booked?", and deserves the answer. A
      // household that has never had a lesson is not asking, and would
      // otherwise carry two permanent cards saying nothing at the top of its
      // screen — the same failure as hiding them, inverted.
      if (standing.tutoringSeen) ...[
        (
          hasRows: standing.upcoming.isNotEmpty,
          build: (collapse) => UpcomingLessonsSection(
              lessons: standing.upcoming,
              referenceDay: standing.referenceDay,
              strings: l,
              limit: widget.lessonLimit,
              collapse: collapse,
              suggestedCollapse: collapse ??
                  SectionCollapse(
                    expanded: suggestedOpen,
                    onToggle: () =>
                        setState(() => _suggestedOpen = !suggestedOpen),
                  ),
            ),
        ),
        (
          hasRows: standing.offered.isNotEmpty,
          build: (collapse) => OfferedLessonsSection(
              lessons: standing.offered,
              referenceDay: standing.referenceDay,
              strings: l,
              collapse: collapse ??
                  SectionCollapse(
                    expanded: offeredOpen,
                    onToggle: () =>
                        setState(() => _offeredOpen = !offeredOpen),
                  ),
            ),
        ),
      ],
      (
        hasRows: standing.weakSpots.isNotEmpty,
        build: (collapse) => WeakSpotsSection(
            weakSpots: standing.weakSpots,
            referenceDay: standing.referenceDay,
            strings: l,
            limit: widget.weakSpotLimit,
            collapse: collapse,
            onAboutTopic: widget.onAboutTopic,
            onSeeQuestions: widget.onSeeQuestions,
          ),
      ),
      (
        hasRows: standing.fading.isNotEmpty,
        build: (collapse) => FadedTopicsSection(
            topics: standing.fading,
            referenceDay: standing.referenceDay,
            strings: l,
            limit: widget.fadedLimit,
            collapse: collapse,
            onAboutTopic: widget.onAboutTopic,
          ),
      ),
      (
        hasRows: standing.notStarted.isNotEmpty ||
            standing.suggestedChapters.isNotEmpty,
        build: (collapse) => SuggestedPracticeSection(
            topics: standing.notStarted,
            chapters: standing.suggestedChapters,
            limit: widget.suggestionLimit,
            collapse: collapse,
          ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final sections = _sections(l);
    // **Clamped, because the number of sections can fall.**
    // `tutoringSeen` is "any lesson event ever", so it normally only goes
    // false to true — but the store can be replaced underneath this widget by
    // a restore or by starting again, and a household whose backup has no
    // tutoring in it drops from five sections to three while this State
    // survives. An `_open` of 4 would then match no section at all and leave
    // a screen of headers with nothing under it, which is the exact state the
    // toggle below refuses to let anybody reach by tapping.
    final chosen = _open;
    final firstWithRows = sections.indexWhere((section) => section.hasRows);
    final open = chosen != null && chosen < sections.length
        ? chosen
        : (firstWithRows < 0 ? 0 : firstWithRows);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Outside the folding: one or two rows, and the reason to look at
        // the rest.
        if (widget.tests.isNotEmpty) ...[
          TestsAheadSection(
            tests: widget.tests,
            referenceDay: widget.standing.referenceDay,
            onTestDate: widget.onTestDate,
          ),
          const SizedBox(height: Gap.section),
        ],
        for (var i = 0; i < sections.length; i++) ...[
          // `Gap.section` between sections, and `Gap.inner` in the one place
          // the old inline version used it: between the booked lessons and
          // the ones merely recommended, which are a pair and are spaced
          // tighter to read as one. Flattening this to a single gap moved the
          // laptop golden, which is how it was caught.
          if (i > 0)
            SizedBox(
              height: widget.standing.tutoringSeen && i == 1
                  ? Gap.inner
                  : Gap.section,
            ),
          sections[i].build(
            widget.collapsible
                ? SectionCollapse(
                    expanded: i == open,
                    // Tapping the open one closes nothing: an accordion where
                    // every section can be shut leaves a screen of headers
                    // and no content, which reads as the panel having failed
                    // to load.
                    onToggle: () => setState(() => _open = i),
                  )
                : null,
          ),
        ],
      ],
    );
  }

}

/// Tests at school a parent entered a date for, and how far he is.
class TestsAheadSection extends StatelessWidget {
  const TestsAheadSection({
    super.key,
    required this.tests,
    required this.referenceDay,
    this.onTestDate,
  });

  final List<ChapterTestAhead> tests;
  final CalendarDay referenceDay;
  final void Function(int chapterId, String title)? onTestDate;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    String date(CalendarDay day) => dayLabel(l, day, relativeTo: referenceDay);

    return _SectionCard(
      icon: Icons.assignment_outlined,
      title: l.testsComingUp,
      subtitle: l.testsComingUpSubtitle,
      children: [
        for (final test in tests)
          _Row(
            key: ValueKey('test-ahead-${test.chapterId}'),
            trailing: onTestDate == null
                ? null
                : IconButton(
                    tooltip: l.changeTestDate,
                    icon: const Icon(Icons.edit_calendar_outlined, size: 20),
                    onPressed: () => onTestDate!(test.chapterId, test.title),
                  ),
            children: [
              Text(test.title, style: text.titleSmall),
              const SizedBox(height: 2),
              Text(
                '${test.subjectName} · ${test.daysUntil == 0 ? l.todayAt(date(test.on)) : dayPhrase(l, test.daysUntil, date(test.on))}',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if ((test.finishedTopics, test.totalTopics)
                      case (final done?, final total?))
                    '${l.topicsDone(done, total)}.',
                  switch (test.testedOn) {
                    null => l.chapterTestNone,
                    final day => l.chapterTestDoneOn(date(day)),
                  },
                ].join(' '),
                style: text.bodySmall,
              ),
            ],
          ),
      ],
    );
  }
}

/// Topics with recent wrong or skipped answers, in layer 5's order.
///
/// [weakSpots] is rendered front-to-back exactly as given. The list is already
/// sorted by score, then by weight of evidence, then by topic id, so the order
/// is total and this widget has nothing to add to it.
class WeakSpotsSection extends StatelessWidget {
  const WeakSpotsSection({
    super.key,
    required this.weakSpots,
    required this.referenceDay,
    required this.strings,
    this.limit = FocusPanel._defaultLimit,
    this.collapse,
    this.onAboutTopic,
    this.onSeeQuestions,
  });

  final AboutTopic? onAboutTopic;

  /// See [FocusPanel.onSeeQuestions].
  final void Function(int topicId, String title)? onSeeQuestions;

  /// Null on a wide layout. See [SectionCollapse].
  final SectionCollapse? collapse;

  /// Ranked worst first by `MetricsEngine.weakSpots`. Not re-sorted here.
  final List<TopicWeakSpot> weakSpots;

  /// The day the report was taken on, used only to decide whether a date
  /// needs its year printed.
  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;

  final int limit;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      collapse: collapse,
      // Questions, which is what the ranking is built from. Not a warning
      // triangle: these are topics to look at, not faults to be alarmed by.
      icon: Icons.quiz_outlined,
      title: strings.weakSpots,
      subtitle: strings.weakSpotsSubtitle,
      // The empty case is the good one and should read like it, without
      // turning into congratulation: a flat statement of what was looked at
      // and what was found.
      emptyHeadline: weakSpots.isEmpty ? strings.nothingFlagged : null,
      emptyDetail: strings.nothingFlaggedDetail,
      shownOf: weakSpots.length > limit
          ? strings.showingHighestRanked(limit, weakSpots.length)
          : null,
      children: [
        for (final spot in weakSpots.take(limit))
          WeakSpotTile(
            key: ValueKey('weak-spot-${spot.topicId}'),
            spot: spot,
            referenceDay: referenceDay,
            strings: strings,
            onAboutTopic: onAboutTopic,
            onSeeQuestions: onSeeQuestions,
          ),
      ],
    );
  }
}

/// One topic, its subject, and the evidence that put it on the list.
class WeakSpotTile extends StatelessWidget {
  const WeakSpotTile({
    super.key,
    required this.spot,
    required this.referenceDay,
    required this.strings,
    this.onAboutTopic,
    this.onSeeQuestions,
  });

  final AboutTopic? onAboutTopic;

  /// See [FocusPanel.onSeeQuestions].
  final void Function(int topicId, String title)? onSeeQuestions;

  /// The row. Carries counts and dates and — by the design of the type —
  /// nothing the child wrote.
  final TopicWeakSpot spot;

  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;

  /// What was got wrong, in the units the child was actually asked in. See
  /// [weakSpotEvidence], which the PDF prints too.
  String get evidence => weakSpotEvidence(strings, spot);

  /// When the misses were, and whether he has been back since. See
  /// [weakSpotHistory], which the PDF prints too.
  String get history =>
      weakSpotHistory(strings, spot, relativeTo: referenceDay);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Row(
      trailing: _about(
          strings, onAboutTopic, spot.topicId, spot.topicTitle),
      children: [
        Text(spot.topicTitle, style: text.titleSmall),
        const SizedBox(height: 2),
        Text('${spot.subjectName} · $evidence', style: text.bodyMedium),
        const SizedBox(height: 2),
        Text(history, style: text.bodySmall),
        // "also", because layer 5 never lists a topic on this flag alone —
        // see the library doc. The flag broke a near-tie in StudyGo's favour;
        // it did not put the row here.
        if (spot.flaggedDifficult)
          _FlagNote(strings.flagDifficultAlso),
        if (onSeeQuestions case final see?)
          DrillDownRow(
            label: strings.seeQuestions,
            onTap: () => see(spot.topicId, spot.topicTitle),
          ),
      ],
    );
  }
}

/// Topics practised well and not returned to, in layer 5's order.
///
/// The panel that answers a question none of the others could. Weak spots
/// name what went wrong and suggestions name what has never been started;
/// between them sits everything he *did* learn, which no panel mentioned
/// until this one, and which is where most of a term's work ends up.
///
/// **Every number here is an observation.** The ranking behind the order is a
/// model with two chosen parameters — see [FadingTopic] — and none of its
/// output reaches the screen: no percentage, no "likely retention", no bar.
/// A row says when he last practised it, how much he got right, and over how
/// many sittings. A parent who thinks the ordering is wrong can still read
/// every row and decide for themselves, which is a property a predicted
/// number would take away.
///
/// The heading says "worth going back to" rather than "forgotten", because
/// this app cannot see whether he has forgotten anything. It can see that he
/// has not practised it, and that is the claim.
class FadedTopicsSection extends StatelessWidget {
  const FadedTopicsSection({
    super.key,
    required this.topics,
    required this.referenceDay,
    required this.strings,
    this.limit = FocusPanel._defaultLimit,
    this.collapse,
    this.onAboutTopic,
  });

  final AboutTopic? onAboutTopic;

  /// Null on a wide layout. See [SectionCollapse].
  final SectionCollapse? collapse;

  /// Ranked most-faded first by `MetricsEngine.fadingTopics`, and disjoint
  /// from the weak spots above it by construction. Not re-sorted here.
  final List<FadingTopic> topics;

  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;

  final int limit;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      collapse: collapse,
      // A clock rather than a fading or warning glyph: the fact on this card
      // is elapsed time, and nothing here is a fault.
      icon: Icons.history_outlined,
      title: strings.worthGoingBackTo,
      subtitle: strings.worthGoingBackToSubtitle,
      emptyHeadline: topics.isEmpty ? strings.nothingDueRevisit : null,
      emptyDetail: strings
          .nothingDueRevisitDetail(FadingTopic.maximumAgeDays),
      shownOf: topics.length > limit
          ? strings.showingLongestUntouched(limit, topics.length)
          : null,
      children: [
        for (final topic in topics.take(limit))
          FadedTopicTile(
            key: ValueKey('faded-topic-${topic.topicId}'),
            topic: topic,
            referenceDay: referenceDay,
            strings: strings,
            onAboutTopic: onAboutTopic,
          ),
      ],
    );
  }
}

/// One topic and the three facts that put it on the list.
class FadedTopicTile extends StatelessWidget {
  const FadedTopicTile({
    super.key,
    required this.topic,
    required this.referenceDay,
    required this.strings,
    this.onAboutTopic,
  });

  final AboutTopic? onAboutTopic;

  /// The row. Dates and counts; by the design of the type, nothing the child
  /// wrote and nothing the model computed.
  final FadingTopic topic;

  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;

  /// How long it has been, and when.
  ///
  /// Both, because they answer different questions. "29 days ago" is the one
  /// that decides whether to act; "6 July" is the one a parent checks against
  /// their own memory of the term. Printing only the elapsed count would make
  /// the row unverifiable against anything else on the screen.
  String get _when =>
      strings.daysAgoAndDate(
        counted(strings, topic.daysSince, CountedNoun.day),
        dayLabel(strings, topic.lastPractisedOn, relativeTo: referenceDay),
      );

  /// What he had, and over how many sittings.
  ///
  /// The sitting count is on the row rather than buried in the ranking
  /// because it is the difference between "he did this once in July" and "he
  /// worked at it three times" — the same elapsed gap means something
  /// different in each case, and the row should let a reader see that without
  /// trusting the order.
  String get _evidence =>
      '${strings.correctOfQuestions(topic.questionsCorrect, counted(strings, topic.questionsAttempted, CountedNoun.question))} · '
      '${counted(strings, topic.sessionDays, CountedNoun.session)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return _Row(
      trailing: _about(
          strings, onAboutTopic, topic.topicId, topic.topicTitle),
      children: [
        Text(topic.topicTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: Gap.tight),
        Text(topic.subjectName, style: muted),
        const SizedBox(height: Gap.tight),
        Text(_when, style: theme.textTheme.bodyMedium),
        Text(_evidence, style: muted),
      ],
    );
  }
}

/// Lessons after the reference instant, soonest first.
class UpcomingLessonsSection extends StatelessWidget {
  const UpcomingLessonsSection({
    super.key,
    required this.lessons,
    required this.referenceDay,
    required this.strings,
    this.limit = FocusPanel._defaultLimit,
    this.collapse,
    this.suggestedCollapse,
  });

  /// Null on a wide layout. See [SectionCollapse].
  final SectionCollapse? collapse;

  /// The same for the recommended lessons, which fold on a wide layout too.
  final SectionCollapse? suggestedCollapse;

  /// Sorted soonest-first by `MetricsEngine.upcomingLessons`. Not re-sorted.
  final List<UpcomingLesson> lessons;

  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;
  final int limit;

  @override
  Widget build(BuildContext context) {
    // Booked and recommended are different facts and were sharing a list,
    // with the difference carried by a line of small print under the
    // recommendations. A parent scanning for "where does he have to be on
    // Thursday" was reading past lessons nobody has signed up for.
    //
    // `isPlanned` already told the two apart — it comes from StudyGo's own
    // `planned_lessons` versus `recommended_lessons` — so this is a
    // presentation fix, not new data. Booked first, because it is the half
    // with an obligation attached.
    final booked = lessons.where((l) => l.isPlanned).toList();
    final suggested = lessons.where((l) => !l.isPlanned).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionCard(
          collapse: collapse,
          // A diary entry, because that is literally what these are.
          icon: Icons.event_available_outlined,
          title: strings.bookedLessons,
          subtitle: strings.bookedLessonsSubtitle,
          emptyHeadline: booked.isEmpty ? strings.nothingBooked : null,
          // Names the reach of the claim rather than making a bare one: the
          // app only knows about lessons a sync fetched, so "nothing booked"
          // is a statement about the last sync and should read as one.
          emptyDetail: strings.nothingBookedDetail,
          shownOf: booked.length > limit
              ? strings.showingSoonest(limit, booked.length)
              : null,
          children: [
            for (final lesson in booked.take(limit))
              UpcomingLessonTile(
                key: ValueKey(
                  'booked-${lesson.lessonId}-${lesson.scheduledLessonId}',
                ),
                lesson: lesson,
                referenceDay: referenceDay,
                strings: strings,
              ),
          ],
        ),
        // **This card used to hide itself when empty, and that was wrong.**
        // The argument was that an empty "nothing recommended" says nothing a
        // parent needs, where an empty "nothing booked" answers a question.
        // It reads well and it fails in use: a household that had suggestions
        // and then stopped having them sees the panel vanish, with no way to
        // tell "StudyGo is suggesting nothing" from "this app does not show
        // suggestions" from "the last sync failed".
        //
        // The store makes the case concretely. On 2026-08-30 this account
        // held two suggested series — "Planten en dieren" (also booked, so
        // correctly folded into the booking) and "Leren leren", next on
        // 3 September. One survivor. Once 3 September passed, the survivor
        // aged out of `upcomingLessons` and the whole panel disappeared,
        // taking with it the only evidence that suggestions are a thing this
        // screen knows about.
        //
        // So the empty state carries the cause, which the booked card does
        // not need to: a booking does not quietly expire out of a list a
        // parent was reading.
        const SizedBox(height: Gap.inner),
        _SectionCard(
          // On a phone the same handle as the card above: these two are one
          // question asked twice — committed to, and merely suggested — and
          // one row of the accordion.
          collapse: suggestedCollapse,
          icon: Icons.event_outlined,
          title: strings.recommendedNotBooked,
          subtitle: strings.recommendedNotBookedSubtitle,
          emptyHeadline: suggested.isEmpty ? strings.nothingRecommended : null,
          emptyDetail: strings.nothingRecommendedDetail,
          shownOf: suggested.length > limit
              ? strings.showingSoonest(limit, suggested.length)
              : null,
          children: [
            for (final lesson in suggested.take(limit))
              UpcomingLessonTile(
                key: ValueKey(
                  'suggested-${lesson.lessonId}-${lesson.scheduledLessonId}',
                ),
                lesson: lesson,
                referenceDay: referenceDay,
                strings: strings,
              ),
          ],
        ),
      ],
    );
  }
}

/// One lesson, with how many days away it is.
class UpcomingLessonTile extends StatelessWidget {
  const UpcomingLessonTile({
    super.key,
    required this.lesson,
    required this.referenceDay,
    required this.strings,
  });

  final UpcomingLesson lesson;
  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;

  /// "Tomorrow, 26 August" — the relative phrase and the date together.
  ///
  /// Both, not either. The relative phrase is what a parent plans around and
  /// the date is what they check against a calendar; "in 9 days" alone is a
  /// number nobody can act on without counting on their fingers, and a bare
  /// date alone buries the fact that it is tomorrow.
  ///
  /// [UpcomingLesson.daysUntil] is layer 5's count of whole local days and is
  /// read, not recomputed. Zero means later today, which is why the filter
  /// that built this row compared instants; the `<= 0` guard covers a stale
  /// report whose reference has been overtaken, where "later today" is the
  /// least misleading thing to say.
  String get when {
    final date = dayLabel(strings, lesson.startsOn, relativeTo: referenceDay);

    // Layer 5 keeps a lesson for `MetricsEngine.inProgressGrace` — 45
    // minutes, the length of a StudyGo lesson — after it begins, so a row can
    // arrive already under way. That is the case a parent most wants a
    // straight answer about, and the one this list used to drop.
    if (lesson.isInProgress) {
      final ago = -lesson.minutesUntilStart;
      if (ago < 1) return strings.startingNow(date);
      return strings.startedAgo(
          counted(strings, ago, CountedNoun.minute), date);
    }

    final days = lesson.daysUntil;
    if (days <= 0) {
      // Minutes while it is close enough to matter: "Later today" is no use
      // to someone deciding whether to interrupt. This is the branch the
      // catalogue tile cannot have, which is why only the tail below is
      // shared.
      final until = lesson.minutesUntilStart;
      if (until <= 60) {
        return strings.inMinutes(
            counted(strings, until, CountedNoun.minute), date);
      }
    }
    return dayPhrase(strings, days, date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return _Row(
      children: [
        Row(
          children: [
            // The one place on this screen where colour marks state rather
            // than identity, and it earns it: a lesson happening right now is
            // the most actionable line the dashboard can show, and it looked
            // identical to one three days away. Paired with the word
            // "Now" — never colour alone.
            if (lesson.isInProgress) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  strings.now,
                  style: text.labelSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(child: Text(lesson.title, style: text.titleSmall)),
          ],
        ),
        const SizedBox(height: 2),
        // The clock time, which this line did not carry until 2026-09-08.
        // "Biologie · Tomorrow, 26 Aug" tells a parent the day and leaves out
        // the one fact they need to have a child in front of a screen for it.
        // StudyGo's own card has always shown it.
        Text(
          lessonHeadline(
            subjectName: lesson.subjectName,
            when: when,
            hour: lesson.startsAtClock.hour,
            minute: lesson.startsAtClock.minute,
          ),
          style: text.bodyMedium,
        ),
        // A recommendation with a time on it but no booking behind it. Worth
        // separating from a booked lesson, because only one of the two is
        // something the child has actually committed to.
        if (!lesson.isPlanned)
          Text(strings.recommendedByStudyGo, style: text.bodySmall),
        // A gap the app knows it has, named rather than hidden: StudyGo says
        // the series has more occurrences and does not say when they are.
        if (lesson.hasUnlistedOccurrences)
          Text(
            strings.upcomingInSeries(lesson.upcomingCount),
            style: text.bodySmall,
          ),
      ],
    );
  }
}

/// The catalogue: lessons on offer that nobody has booked and StudyGo has
/// not suggested.
///
/// Its own section rather than a third state inside [UpcomingLessonsSection],
/// because it answers a different question. The two lists above are about
/// *this child*: what he is committed to, and what StudyGo thinks he should
/// do. This one is about what exists — every lesson offered to his school
/// year, minus the ones already spoken for.
///
/// All of them, where the other lists stop at a limit: a school year has few,
/// and a cut-off list has no way to the rest.
class OfferedLessonsSection extends StatelessWidget {
  const OfferedLessonsSection({
    super.key,
    required this.lessons,
    required this.referenceDay,
    required this.strings,
    this.collapse,
  });

  /// See [SectionCollapse].
  final SectionCollapse? collapse;

  /// Sorted soonest-first by `MetricsEngine.offeredLessons`. Not re-sorted.
  final List<OfferedLesson> lessons;
  final CalendarDay referenceDay;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) => _SectionCard(
        collapse: collapse,
        // An open calendar rather than the ticked one bookings get: nothing
        // here is an appointment yet.
        icon: Icons.event_note_outlined,
        title: strings.availableToBook,
        subtitle: strings.availableToBookSubtitle,
        // Always says something, for the reason the recommendations panel
        // learned on 2026-09-08: a section that deletes itself when empty
        // cannot be told from a section that does not exist.
        emptyHeadline: lessons.isEmpty ? strings.nothingAvailable : null,
        emptyDetail: strings.nothingAvailableDetail,
        children: [
          for (final lesson in lessons)
            OfferedLessonTile(
              key: ValueKey('offered-${lesson.lessonId}'),
              lesson: lesson,
              referenceDay: referenceDay,
              strings: strings,
            ),
        ],
      );
}

/// One lesson a parent could sign up for.
///
/// Deliberately not [UpcomingLessonTile] with a flag. That tile carries an
/// in-progress badge, a "Now" state and a recommended-not-booked line, none
/// of which can apply here — a lesson nobody has booked is not one the child
/// is sitting in. Sharing it would mean threading three dead branches through
/// a widget to reach two live ones.
class OfferedLessonTile extends StatelessWidget {
  const OfferedLessonTile({
    super.key,
    required this.lesson,
    required this.referenceDay,
    required this.strings,
  });

  final OfferedLesson lesson;
  final CalendarDay referenceDay;
  final AppLocalizations strings;

  /// "Tomorrow, 9 Sep" — the relative phrase and the date together, the same
  /// pairing [UpcomingLessonTile.when] argues for: the phrase is what a
  /// parent plans around, the date is what they check against a calendar.
  ///
  /// A day-level subset of that getter, deliberately. It has three more
  /// branches — "Now", "in 20 minutes", "started 9 minutes ago" — that all
  /// rest on `minutesUntilStart`, and [OfferedLesson] does not carry one
  /// because they cannot apply: nobody is sitting in a lesson they have not
  /// booked. Anything finer than a day is a question about attendance, and
  /// this list is about whether to sign up.
  String get when => dayPhrase(
        strings,
        lesson.daysUntil,
        dayLabel(strings, lesson.startsOn, relativeTo: referenceDay),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(lesson.title, style: text.titleSmall),
          const SizedBox(height: 2),
          // Length belongs on this line and only this line: the catalogue is
          // the one payload that reports `duration_in_minutes`, so a booked
          // lesson's length is genuinely unknown to the app.
          Text(
            lessonHeadline(
              subjectName: lesson.subjectName,
              when: when,
              hour: lesson.startsAtClock.hour,
              minute: lesson.startsAtClock.minute,
            ),
            style: text.bodyMedium,
          ),
          // Length on its own line rather than a fourth segment: four
          // separated facts wrap on a 390dp phone, and the length is the
          // least urgent of them.
          Text(
            strings.lessonLength(lesson.durationMinutes),
            style: text.bodySmall,
          ),
          if (lesson.hasUnlistedOccurrences)
            Text(
              strings.upcomingInSeries(lesson.upcomingCount),
              style: text.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// Topics StudyGo suggests that this app has never seen an attempt for.
class SuggestedPracticeSection extends StatelessWidget {
  const SuggestedPracticeSection({
    super.key,
    required this.topics,
    required this.chapters,
    this.limit = FocusPanel._defaultLimit,
    this.collapse,
  });

  /// Null on a wide layout. See [SectionCollapse].
  final SectionCollapse? collapse;

  /// Sorted flagged-difficult first, then shortest-remaining first, by
  /// `MetricsEngine.notStartedTopics`. Not re-sorted here.
  final List<NotStartedTopic> topics;

  /// In StudyGo's own order. Shown after [topics], which are the smaller ask
  /// and can say how long they take.
  final List<SuggestedChapter> chapters;

  final int limit;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final rows = <Widget>[
      for (final topic in topics)
        NotStartedTile(
          key: ValueKey('not-started-${topic.topicId}'),
          topic: topic,
        ),
      for (final chapter in chapters)
        SuggestedChapterTile(
          key: ValueKey('suggested-chapter-${chapter.chapterId}'),
          chapter: chapter,
        ),
    ];
    return _SectionCard(
      collapse: collapse,
      // Material to work through. Not a lightbulb, which would make StudyGo's
      // suggestion sound like an insight of the app's own.
      icon: Icons.menu_book_outlined,
      title: strings.suggestedPractice,
      subtitle: strings.suggestedPracticeSubtitle,
      emptyHeadline: rows.isEmpty ? strings.nothingWaiting : null,
      // "on record" twice on purpose. Sync only sees exercises a topic
      // snapshot lists, so an untouched suggestion is the strongest claim the
      // data supports — see NotStartedTopic's own doc on the same blind spot.
      emptyDetail: strings.nothingWaitingDetail,
      shownOf: rows.length > limit
          ? strings.showingOf(limit, rows.length)
          : null,
      children: rows.take(limit).toList(),
    );
  }
}

/// One suggested chapter and how far StudyGo says the child is in it.
class SuggestedChapterTile extends StatelessWidget {
  const SuggestedChapterTile({super.key, required this.chapter});

  final SuggestedChapter chapter;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final strings = AppLocalizations.of(context)!;
    final done = chapter.finishedTopics;
    final total = chapter.totalTopics;
    return _Row(
      children: [
        Text(chapter.title, style: text.titleSmall),
        const SizedBox(height: 2),
        Text(
          done == null || total == null
              ? chapter.subjectName
              : '${chapter.subjectName} · ${strings.topicsDone(done, total)}',
          style: text.bodyMedium,
        ),
      ],
    );
  }
}

/// One suggested topic and what StudyGo thinks it costs.
class NotStartedTile extends StatelessWidget {
  const NotStartedTile({super.key, required this.topic});

  final NotStartedTopic topic;

  /// StudyGo's own estimate, in the minutes the type carries.
  ///
  /// Four branches because both fields are nullable and the combinations mean
  /// different things. A remaining figure below the estimate is the one worth
  /// calling out: the child has answered something without finishing an
  /// exercise, so this app has no attempt for it and StudyGo's clock has
  /// still moved. "Half done" and "never opened" are different asks.
  ///
  /// Nothing is derived here — [NotStartedTopic.isPartlyDone] is the type's
  /// own comparison, and the two figures are printed as given.
  String effort(AppLocalizations strings) {
    final estimate = topic.estimateMinutes;
    final remaining = topic.remainingMinutes;
    if (topic.isPartlyDone) {
      return strings.minutesLeftOf(remaining!, estimate!);
    }
    if (estimate != null) return strings.aboutMinutes(estimate);
    if (remaining != null) return strings.aboutMinutesLeft(remaining);
    return strings.noTimeEstimate;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final strings = AppLocalizations.of(context)!;
    return _Row(
      children: [
        Text(topic.title, style: text.titleSmall),
        const SizedBox(height: 2),
        Text('${topic.subjectName} · ${effort(strings)}',
            style: text.bodyMedium),
        // No "also" here, unlike the weak-spot tile. On a topic with no
        // attempt on record the flag is the whole of what is known about it,
        // and it is the most actionable line the report has.
        if (topic.flaggedDifficult)
          _FlagNote(strings.flagDifficult),
      ],
    );
  }
}

/// Whether a section is open, and how to ask for the other thing.
///
/// One object rather than three parameters threaded through five section
/// widgets, none of which has an opinion about collapsing — they only pass it
/// down. Null means "not collapsible", as most sections are on a wide layout.
class SectionCollapse {
  const SectionCollapse({required this.expanded, required this.onToggle});

  final bool expanded;
  final VoidCallback onToggle;
}

/// A titled card that renders its rows, or says why it has none.
///
/// One widget rather than three near-copies, because the empty state is the
/// part most likely to be got wrong and it should be got wrong in one place
/// at most. [emptyHeadline] non-null is what puts the card in its empty
/// state; the caller decides, since only it knows which list it was looking
/// at.
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
    this.emptyHeadline,
    this.emptyDetail = '',
    this.shownOf,
    this.collapse,
  });

  /// Null for a section that is always open, as most are on a wide layout,
  /// where there is room for them.
  final SectionCollapse? collapse;

  /// A navigational anchor, not a mood.
  ///
  /// Icons carry tone as readily as copy does and slip past review more
  /// easily, because they do not read as a sentence. These are chosen to be
  /// neutral: nothing that congratulates, nothing that alarms. A flame beside
  /// a streak or a warning triangle beside weak spots would undo in one glyph
  /// the restraint the wording is holding.
  final IconData icon;

  final String title;
  final String subtitle;

  /// Null when there are rows to show.
  final String? emptyHeadline;

  /// What was looked at to reach [emptyHeadline]. Shown only when it is.
  final String emptyDetail;

  /// "Showing the 5 highest-ranked of 12", or null when nothing is hidden.
  final String? shownOf;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headline = emptyHeadline;
    final folding = collapse;
    final open = folding == null || folding.expanded;

    final heading = PanelTitle(
      icon: icon,
      title: title,
      trailing: [
        if (folding != null) ...[
          // The number of rows behind the header, so a closed section still
          // says whether opening it is worth the tap. Not the total — when a
          // list is truncated the total is stated inside, by `shownOf`, and
          // repeating a different number out here would read as a
          // disagreement. Zero is said too: a header without a number does not
          // say that nothing is behind it.
          if (!open)
            Text(
              '${children.length}',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          Icon(
            open ? Icons.expand_less : Icons.expand_more,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ],
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(Gap.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (folding == null)
              heading
            else
              // The whole heading is the target, not the chevron: a 20px
              // glyph is under the 48dp minimum and a header that looks
              // tappable should be.
              InkWell(
                onTap: folding.onToggle,
                child: Semantics(
                  button: true,
                  expanded: open,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(minHeight: minimumTapTarget),
                    child: heading,
                  ),
                ),
              ),
            if (open) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Gap.inner + Gap.tight),
              if (headline != null) ...[
                Text(headline, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  emptyDetail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else
                ...children,
              if (shownOf != null) ...[
                const SizedBox(height: Gap.inner),
                Text(
                  shownOf!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// The way from a topic to what it is about, or null when nobody is listening.
///
/// Beside the row's lines rather than under them: a line of its own on every
/// topic would lengthen the panel by a third.
Widget? _about(
  AppLocalizations l,
  AboutTopic? onAboutTopic,
  int topicId,
  String title,
) =>
    onAboutTopic == null
        ? null
        : IconButton(
            tooltip: l.aboutTopic,
            icon: const Icon(Icons.info_outline, size: 20),
            onPressed: () => onAboutTopic(topicId, title),
          );

/// The padding and alignment every tile shares.
class _Row extends StatelessWidget {
  const _Row({super.key, required this.children, this.trailing});

  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final lines = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner + Gap.tight),
      child: switch (trailing) {
        null => lines,
        final trailing => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Expanded(child: lines), trailing],
          ),
      },
    );
  }
}

/// StudyGo's second opinion, marked as coming from StudyGo.
///
/// Visually distinct from the counts above it because it is a different kind
/// of claim: the counts are this app's own observations of what the child
/// answered, and the flag is a number StudyGo will not explain. Attributing it
/// in the copy is not politeness — a parent who disagrees with it needs to
/// know whose opinion they are disagreeing with.
class _FlagNote extends StatelessWidget {
  const _FlagNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: Gap.tight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.flag_outlined,
            size: 14,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: Gap.tight),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

