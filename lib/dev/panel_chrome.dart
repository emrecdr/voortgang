/// What both debug-shell panels need and neither owns.
///
/// `SyncPanel` and `ParsePanel` were one file until 2026-08-31 — they lived in
/// `main.dart`, where a shared private helper cost nothing because everything
/// was in one library. Splitting them into their own files made four of those
/// helpers homeless, and this is where they went, rather than being duplicated
/// or arbitrarily assigned to whichever panel happened to be extracted first.
///
/// The bar for adding to this file is that *both* panels use it. A helper only
/// one of them needs belongs in that one, where the reader looking at its only
/// call site can see it.
library;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';

import '../store/database.dart';
import '../store/store_job.dart';

/// A one-line coloured notice. Used for the two outcomes that are not counts
/// but instructions: sign in again, or press sync again.
class PanelBanner extends StatelessWidget {
  const PanelBanner(this.text,
      {super.key, required this.color, required this.textColor});

  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text, style: TextStyle(color: textColor)),
      );
}

/// Why a panel cannot start while [job] holds the store. Here for the reason
/// [countRowsIn] is: both panels say it, and should say it the same way.
String storeHeldBy(StoreJob job) =>
    'A ${job.name} is running — it holds the store. Wait for it.';

/// `select count(*) from <table>`, expressed through drift's builder rather
/// than as SQL text so that a table renamed in `database.dart` breaks this
/// screen at compile time instead of at the moment someone presses the button.
///
/// Top-level rather than a method on `_SyncPanelState` because [ParsePanel]
/// asks the same question — "how many snapshots am I about to reparse" — and
/// the answer should not depend on which panel is asking.
Future<int> countRowsIn(
  AppDatabase database,
  drift.TableInfo<drift.Table, dynamic> table,
) async {
  final rows = drift.countAll();
  final query = database.selectOnly(table)..addColumns([rows]);
  return (await query.getSingle()).read(rows) ?? 0;
}

/// Human-scaled durations. Milliseconds are what a steady-state sync takes,
/// minutes are what a first backfill takes, and one format cannot show both
/// without lying about precision at one end.
String formatDuration(Duration duration) {
  if (duration.inSeconds < 1) return '${duration.inMilliseconds} ms';
  if (duration.inMinutes < 1) {
    return '${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s';
  }
  return '${duration.inMinutes}m ${duration.inSeconds % 60}s';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
