import 'package:flutter/material.dart';

import '../format/copy.dart';
import '../export/csv_export.dart';
import '../export/export_service.dart';
import '../export/pdf_export.dart';
import '../l10n/app_localizations.dart';
import '../metrics/reports.dart';
import '../metrics/time_buckets.dart';
import '../parser/events.dart';
import 'file_ready_sheet.dart';
import 'theme.dart';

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
    // Read before the first await. Everything after one is guarded by
    // `mounted`, and a bundle read there would be a use of a context that may
    // no longer be in the tree.
    final l = AppLocalizations.of(context)!;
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
              // What the document calls the child, and deliberately not his
              // name. `ProfileSnapshot` carries `userId`, the streak and the
              // grade and no name at all — Phase 3 kept only what a metric
              // needs — and reaching around the parser to put one back would
              // undo that where it matters most, since an export is the one
              // artefact that leaves the device. The parent knows whose report
              // it is. From the bundle, read when pressed, so it follows a
              // language change without a cache to invalidate.
              childName: l.practiceReport,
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
      // A sheet rather than an eight-second snackbar, and the reason is
      // Android: this file is written to a directory nothing outside the app
      // can open, so Share is the only way it leaves the phone. A tap that
      // has to land inside eight seconds or the export must be run again is
      // the wrong shape for that. See `showFileReady`.
      await showFileReady(
        context,
        file: file,
        service: service,
        subject: l.shareSubject,
        temporary: true,
      );
    } catch (error) {
      if (!mounted) return;
      // Named rather than swallowed. An export that silently does nothing is
      // indistinguishable from one that worked and hid the file.
      //
      // The type, never the message, and this is the one place in this app
      // where that rule guards something other than sqlite: both exporters
      // deliberately take the whole event stream *including answers*, so that
      // a test can prove none comes out. A `FormatException` raised while
      // walking that stream quotes the source it choked on — which would put
      // an answer in a snackbar, past redaction the exporters themselves
      // enforce perfectly.
      messenger.showSnackBar(
        SnackBar(content: Text(l.exportFailed('${error.runtimeType}'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // The period as a word for a reader, not `ReportPeriod.label`, which
    // stays English because it also names the exported file.
    final period = periodName(l, widget.report.period);
    final icon = _busy
        ? const SizedBox(
            width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2))
        : const Icon(Icons.ios_share);
    final words = barHasWords(context);
    return PopupMenuButton<_Format>(
      enabled: !_busy,
      tooltip: l.export,
      onSelected: _export,
      icon: words ? null : icon,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _Format.pdf,
          child: Text(l.thisPeriodAsPdf(period)),
        ),
        PopupMenuItem(
          value: _Format.csvPeriods,
          child: Text(l.thisPeriodAsSpreadsheet(period)),
        ),
        PopupMenuItem(
          value: _Format.csvAttempts,
          child: Text(l.everyAttemptAsSpreadsheet),
        ),
      ],
      child: words ? BarButtonLabel(icon: icon, label: l.export) : null,
    );
  }
}
