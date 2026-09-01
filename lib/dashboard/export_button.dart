import 'package:flutter/material.dart';

import '../export/csv_export.dart';
import '../export/export_service.dart';
import '../export/pdf_export.dart';
import '../l10n/app_localizations.dart';
import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';

/// Offers the current period as a spreadsheet or a document.
///
/// Both formats, because they answer different questions. A PDF is what gets
/// shown to a teacher or kept at the end of a term; a CSV is what a parent
/// comparing two months actually pivots. Neither substitutes for the other,
/// and offering only one would push the user toward whichever the app
/// happened to find easier to produce.
class ExportButton extends StatefulWidget {
  const ExportButton({
    super.key,
    required this.report,
    required this.events,
    required this.childName,
    required this.now,
    required this.buckets,
    this.service,
  });

  /// The period currently on screen. Exporting something other than what the
  /// user is looking at would be a small betrayal.
  final PeriodReport<Object> report;

  /// Needed for the attempt-level CSV, which is finer-grained than any
  /// report: one row per exercise rather than one per period.
  final List<StudyGoEvent> events;

  final String childName;

  /// Passed in rather than read here, so the whole screen agrees on one
  /// instant. See `DashboardScreen`.
  final DateTime now;

  final TimeBuckets buckets;

  /// Injectable for tests, which must not touch a real filesystem or plugin.
  final ExportService? service;

  @override
  State<ExportButton> createState() => _ExportButtonState();
}

enum _Format { csvAttempts, csvPeriods, pdf }

class _ExportButtonState extends State<ExportButton> {
  bool _busy = false;

  Future<void> _export(_Format format) async {
    if (_busy) return;
    setState(() => _busy = true);
    final service = widget.service ?? ExportService();
    final messenger = ScaffoldMessenger.of(context);

    try {
      final (bytes, extension, label) = switch (format) {
        _Format.csvAttempts => (
            CsvExport(buckets: widget.buckets).attemptRows(widget.events),
            'csv',
            'attempts',
          ),
        _Format.csvPeriods => (
            CsvExport(buckets: widget.buckets).periodRows([widget.report]),
            'csv',
            widget.report.period.label,
          ),
        _Format.pdf => (
            await PdfReportExport(
              childName: widget.childName,
              // The local day, not the instant: a document dated by a UTC
              // timestamp would read as yesterday for anyone who exported
              // before 02:00 in summer.
              generatedOn: widget.buckets.dayOf(widget.now),
              strings: AppLocalizations.of(context)!,
            ).renderOne(widget.report),
            'pdf',
            widget.report.period.label,
          ),
      };

      final file = await service.write(
        ExportService.filenameFor(
          period: label,
          generatedAt: widget.now,
          extension: extension,
        ),
        bytes,
      );

      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        // The real path, not a sentence about Documents: under the Release
        // sandbox on macOS this is a container, and claiming otherwise would
        // send the user looking somewhere the file is not.
        content: Text('Saved ${file.uri.pathSegments.last}'),
        action: SnackBarAction(
          label: 'Share',
          onPressed: () => service.share(file, subject: 'StudyGo practice'),
        ),
        duration: const Duration(seconds: 8),
      ));
    } catch (error) {
      if (!mounted) return;
      // Named rather than swallowed. An export that silently does nothing is
      // indistinguishable from one that worked and hid the file.
      messenger.showSnackBar(
        SnackBar(content: Text('Export failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = widget.report.period.label;
    return PopupMenuButton<_Format>(
      enabled: !_busy,
      tooltip: 'Export',
      onSelected: _export,
      icon: _busy
          ? const SizedBox(
              width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.ios_share),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _Format.pdf,
          child: Text('This $period as a PDF'),
        ),
        PopupMenuItem(
          value: _Format.csvPeriods,
          child: Text('This $period as a spreadsheet'),
        ),
        const PopupMenuItem(
          value: _Format.csvAttempts,
          child: Text('Every attempt as a spreadsheet'),
        ),
      ],
    );
  }
}
