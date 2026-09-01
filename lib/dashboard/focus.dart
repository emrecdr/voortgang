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

/// Weak spots, upcoming lessons and suggested practice, stacked.
///
/// Takes the whole of [StandingMetrics] rather than three lists because the
/// three belong to one instant — see the type's own doc for why they are not
/// attached to a period — and splitting them across three call sites is how a
/// caller ends up rendering yesterday's weak spots beside today's lessons.
///
/// The three sections are separately public so Task 5 can place them in two
/// columns on a laptop without this widget having to know about layout.
class FocusPanel extends StatelessWidget {
  const FocusPanel({
    super.key,
    required this.standing,
    this.weakSpotLimit = _defaultLimit,
    this.fadedLimit = _defaultLimit,
    this.lessonLimit = _defaultLimit,
    this.suggestionLimit = _defaultLimit,
  });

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
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeakSpotsSection(
          weakSpots: standing.weakSpots,
          referenceDay: standing.referenceDay,
          strings: l,
          limit: weakSpotLimit,
        ),
        const SizedBox(height: Gap.section),
        FadedTopicsSection(
          topics: standing.fading,
          referenceDay: standing.referenceDay,
          strings: l,
          limit: fadedLimit,
        ),
        const SizedBox(height: Gap.section),
        UpcomingLessonsSection(
          lessons: standing.upcoming,
          referenceDay: standing.referenceDay,
          strings: l,
          limit: lessonLimit,
        ),
        const SizedBox(height: Gap.section),
        SuggestedPracticeSection(
          topics: standing.notStarted,
          limit: suggestionLimit,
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
  });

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
      // Questions, which is what the ranking is built from. Not a warning
      // triangle: these are topics to look at, not faults to be alarmed by.
      icon: Icons.quiz_outlined,
      title: 'Weak spots',
      subtitle:
          'Topics with wrong or skipped answers, most recent and most '
          'frequent first.',
      // The empty case is the good one and should read like it, without
      // turning into congratulation: a flat statement of what was looked at
      // and what was found.
      emptyHeadline: weakSpots.isEmpty ? 'Nothing flagged.' : null,
      emptyDetail:
          'No topic has a wrong or skipped answer on record that a '
          'later clean attempt has not already cleared.',
      shownOf: weakSpots.length > limit
          ? 'Showing the $limit highest-ranked of '
                '${weakSpots.length}.'
          : null,
      children: [
        for (final spot in weakSpots.take(limit))
          WeakSpotTile(
            key: ValueKey('weak-spot-${spot.topicId}'),
            spot: spot,
            referenceDay: referenceDay,
            strings: strings,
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
  });

  /// The row. Carries counts and dates and — by the design of the type —
  /// nothing the child wrote.
  final TopicWeakSpot spot;

  final CalendarDay referenceDay;

  /// The words, threaded exactly as [referenceDay] is: supplied by the
  /// caller, never read from ambient state.
  final AppLocalizations strings;

  /// What was got wrong, in the units the child was actually asked in.
  ///
  /// Wrong and skipped are kept apart because they are different facts about
  /// a child: `TopicWeakSpot.skippedWeight` is a whole paragraph on why "did
  /// not try" is weaker evidence than "got it wrong", and a row that added
  /// them together would throw that distinction away at the last possible
  /// moment. The denominator is [TopicWeakSpot.questionsSeen] in both
  /// clauses, so the two numbers are comparable rather than two rates against
  /// different bases.
  ///
  /// The final branch cannot be reached through `MetricsEngine.weakSpots`,
  /// which drops any topic with no misses. It is written out anyway rather
  /// than left as a `!` or an empty string: this widget is one refactor away
  /// from being handed a hand-built list, and a row that silently rendered no
  /// evidence would be a row that looked like an accusation.
  String get evidence {
    final seen = spot.questionsSeen;
    if (spot.questionsWrong > 0 && spot.questionsSkipped > 0) {
      return '${spot.questionsWrong} of ${counted(strings, seen, CountedNoun.question)} wrong, '
          '${spot.questionsSkipped} skipped';
    }
    if (spot.questionsWrong > 0) {
      return '${spot.questionsWrong} of ${counted(strings, seen, CountedNoun.question)} wrong';
    }
    if (spot.questionsSkipped > 0) {
      return '${spot.questionsSkipped} of ${counted(strings, seen, CountedNoun.question)} skipped';
    }
    return '${counted(strings, seen, CountedNoun.question)} on record, none wrong or skipped';
  }

  /// When the misses were, and whether he has been back since.
  ///
  /// Two dates rather than one because they answer different questions.
  /// `lastStruggledOn` is what the ranking decayed and is the one a parent
  /// would quote; `lastPractisedOn` being later means he was asked again and
  /// the topic still did not clear — either the retry was not error-free or
  /// it was shorter than `TopicWeakSpot.recoveryQuestions`. Saying only the
  /// first would let a parent think he has not looked at it since.
  String get history {
    final missed =
        'Last missed a question on '
        '${dayLabel(strings, spot.lastStruggledOn, relativeTo: referenceDay)}';
    if (spot.lastPractisedOn.compareTo(spot.lastStruggledOn) <= 0) {
      return '$missed.';
    }
    return '$missed, practised again on '
        '${dayLabel(strings, spot.lastPractisedOn, relativeTo: referenceDay)}.';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Row(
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
          const _FlagNote('StudyGo also marks this topic as difficult.'),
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
  });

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
      // A clock rather than a fading or warning glyph: the fact on this card
      // is elapsed time, and nothing here is a fault.
      icon: Icons.history_outlined,
      title: 'Worth going back to',
      subtitle:
          'Topics he had, and has not practised since. Longest untouched '
          'relative to how much practice they had, first.',
      emptyHeadline: topics.isEmpty ? 'Nothing due a revisit.' : null,
      emptyDetail:
          'Every topic with three or more questions on record has either '
          'been practised recently enough, or is already listed as a weak '
          'spot above.',
      shownOf: topics.length > limit
          ? 'Showing the $limit longest untouched of ${topics.length}.'
          : null,
      children: [
        for (final topic in topics.take(limit))
          FadedTopicTile(
            key: ValueKey('faded-topic-${topic.topicId}'),
            topic: topic,
            referenceDay: referenceDay,
            strings: strings,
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
  });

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
      '${counted(strings, topic.daysSince, CountedNoun.day)} ago · '
      '${dayLabel(strings, topic.lastPractisedOn, relativeTo: referenceDay)}';

  /// What he had, and over how many sittings.
  ///
  /// The sitting count is on the row rather than buried in the ranking
  /// because it is the difference between "he did this once in July" and "he
  /// worked at it three times" — the same elapsed gap means something
  /// different in each case, and the row should let a reader see that without
  /// trusting the order.
  String get _evidence =>
      '${topic.questionsCorrect} of '
      '${counted(strings, topic.questionsAttempted, CountedNoun.question)} right · '
      '${counted(strings, topic.sessionDays, CountedNoun.session)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return _Row(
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
  });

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
          // A diary entry, because that is literally what these are.
          icon: Icons.event_available_outlined,
          title: 'Booked lessons',
          subtitle: 'Signed up for. These are commitments.',
          emptyHeadline: booked.isEmpty ? 'Nothing booked.' : null,
          // Names the reach of the claim rather than making a bare one: the
          // app only knows about lessons a sync fetched, so "nothing booked"
          // is a statement about the last sync and should read as one.
          emptyDetail: 'The last sync found no lesson signed up for after now.',
          shownOf: booked.length > limit
              ? 'Showing the $limit soonest of ${booked.length}.'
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
        // Recommendations are only worth a panel when there are some. An
        // empty "nothing recommended" says nothing a parent needs, where an
        // empty "nothing booked" is genuinely the answer to a question.
        if (suggested.isNotEmpty) ...[
          const SizedBox(height: Gap.inner),
          _SectionCard(
            icon: Icons.event_outlined,
            title: 'Recommended, not booked',
            subtitle: 'StudyGo suggests these. Nobody has signed up.',
            emptyHeadline: null,
            emptyDetail: '',
            shownOf: suggested.length > limit
                ? 'Showing the $limit soonest of ${suggested.length}.'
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
      if (ago < 1) return 'Starting now, $date';
      return 'Started $ago ${ago == 1 ? 'minute' : 'minutes'} ago, $date';
    }

    final days = lesson.daysUntil;
    if (days <= 0) {
      // Minutes while it is close enough to matter: "Later today" is no use
      // to someone deciding whether to interrupt.
      final until = lesson.minutesUntilStart;
      if (until <= 60) {
        return 'In $until ${until == 1 ? 'minute' : 'minutes'}, $date';
      }
      return 'Later today, $date';
    }
    if (days == 1) return 'Tomorrow, $date';
    return 'In $days days, $date';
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
                  'Now',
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
        Text('${lesson.subjectName} · $when', style: text.bodyMedium),
        // A recommendation with a time on it but no booking behind it. Worth
        // separating from a booked lesson, because only one of the two is
        // something the child has actually committed to.
        if (!lesson.isPlanned)
          Text('Recommended by StudyGo, not booked.', style: text.bodySmall),
        // A gap the app knows it has, named rather than hidden: StudyGo says
        // the series has more occurrences and does not say when they are.
        if (lesson.hasUnlistedOccurrences)
          Text(
            'StudyGo counts ${lesson.upcomingCount} upcoming in this series; '
            'only this one has a time.',
            style: text.bodySmall,
          ),
      ],
    );
  }
}

/// Topics StudyGo suggests that this app has never seen an attempt for.
class SuggestedPracticeSection extends StatelessWidget {
  const SuggestedPracticeSection({
    super.key,
    required this.topics,
    this.limit = FocusPanel._defaultLimit,
  });

  /// Sorted flagged-difficult first, then shortest-remaining first, by
  /// `MetricsEngine.notStartedTopics`. Not re-sorted here.
  final List<NotStartedTopic> topics;

  final int limit;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      // Material to work through. Not a lightbulb, which would make StudyGo's
      // suggestion sound like an insight of the app's own.
      icon: Icons.menu_book_outlined,
      title: 'Suggested practice',
      subtitle:
          'Topics StudyGo suggests with no attempt on record. The ones '
          'it marks difficult come first.',
      emptyHeadline: topics.isEmpty ? 'Nothing waiting.' : null,
      // "on record" twice on purpose. Sync only sees exercises a topic
      // snapshot lists, so an untouched suggestion is the strongest claim the
      // data supports — see NotStartedTopic's own doc on the same blind spot.
      emptyDetail:
          'Every topic StudyGo suggests has an attempt on record, or '
          'it has suggested none.',
      shownOf: topics.length > limit
          ? 'Showing $limit of ${topics.length}.'
          : null,
      children: [
        for (final topic in topics.take(limit))
          NotStartedTile(
            key: ValueKey('not-started-${topic.topicId}'),
            topic: topic,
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
  String get effort {
    final estimate = topic.estimateMinutes;
    final remaining = topic.remainingMinutes;
    if (topic.isPartlyDone) return '$remaining of $estimate min left';
    if (estimate != null) return 'about $estimate min';
    if (remaining != null) return 'about $remaining min left';
    return 'no time estimate';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Row(
      children: [
        Text(topic.title, style: text.titleSmall),
        const SizedBox(height: 2),
        Text('${topic.subjectName} · $effort', style: text.bodyMedium),
        // No "also" here, unlike the weak-spot tile. On a topic with no
        // attempt on record the flag is the whole of what is known about it,
        // and it is the most actionable line the report has.
        if (topic.flaggedDifficult)
          const _FlagNote('StudyGo marks this topic as difficult.'),
      ],
    );
  }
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
    required this.emptyHeadline,
    required this.emptyDetail,
    required this.shownOf,
    required this.children,
  });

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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(Gap.section),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: Gap.inner),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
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
        ),
      ),
    );
  }
}

/// The padding and alignment every tile shares.
class _Row extends StatelessWidget {
  const _Row({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.inner + Gap.tight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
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

