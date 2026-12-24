import 'package:flutter/material.dart';

import '../format/html.dart';
import '../l10n/app_localizations.dart';
import 'html_text.dart';
import 'theme.dart';

/// Asks what a topic is about.
typedef AboutTopic = void Function(int topicId, String title);

/// StudyGo's own explanation of a topic, for a parent who does not know what
/// "Passé composé met avoir" is and has to help with it.
///
/// It can be selected, so that a parent who does not read Dutch can put it
/// through a translator.
class TopicTextScreen extends StatelessWidget {
  const TopicTextScreen({super.key, required this.title, required this.html});

  final String title;

  /// Null when StudyGo sent none with the topic.
  final String? html;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final body = text.bodyLarge!;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SelectionArea(
        child: ListView(
          padding: scrollPadding(context, const EdgeInsets.all(Gap.section)),
          children: switch (html) {
            null => [Text(l.topicTextNone, style: body)],
            final html => [
                Text(l.topicTextSource, style: muted),
                const SizedBox(height: Gap.inner),
                Text.rich(TextSpan(children: spansOf(html, body)), style: body),
                if (hasDrawing(html)) ...[
                  const SizedBox(height: Gap.section),
                  Text(l.topicTextDrawing, style: muted),
                ],
              ],
          },
        ),
      ),
    );
  }
}
