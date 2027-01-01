import 'dart:async';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

import '../application/services/processing_queue_service.dart';
import '../application/services/fingerprint_catalog_service.dart';
import '../application/services/reports_service.dart';
import '../application/services/storage_health_service.dart';
import '../application/services/media_library_service.dart';
import '../infrastructure/storage/storage_manager.dart';

/// Content ID maintenance screen for storage health, media cleanup and processing status.
class ManagementScreen extends StatefulWidget {
  const ManagementScreen({super.key});

  @override
  State<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends State<ManagementScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<_Diagnostics> _diagnostics;
  late Future<List<Map<String, Object?>>> _jobs;
  final _queue = ProcessingQueueService();
  final _queueSearchController = TextEditingController();
  bool _queueSearchOpen = false;
  String _queueSearchQuery = '';
  bool _batchRunning = false;
  bool _exportingReport = false;
  bool _cancelBatchRequested = false;
  String? _batchProgress;
  StorageHealthReport? _healthReport;
  bool _healthAuditRunning = false;
  String? _healthAuditError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _diagnostics = _loadDiagnostics();
    _jobs = _queue.jobs();
    unawaited(_recoverJobsInBackground());
  }

  void _onAppDataChanged() {
    if (!mounted) return;
    _refreshDiagnostics();
    _refreshJobs();
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _queueSearchController.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _recoverJobsInBackground() async {
    try {
      final recovered = await _queue.recoverInterruptedJobs();
      if (!mounted || recovered == 0) return;
      await Future.wait([
        _refreshJobs(),
        _refreshDiagnostics(),
      ]);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${appText(context, 'Could not resume processing jobs', 'Could not resume processing jobs')}: $error',
            ),
          ),
        );
      }
    }
  }

  Future<_Diagnostics> _loadDiagnostics() async {
    // The full integrity scan hashes every managed media/fingerprint file.
    // Keep page opening lightweight and run that maintenance check on demand.
    return _Diagnostics(await ReportsService().load());
  }

  Future<void> _runStorageHealthAudit() async {
    if (_healthAuditRunning) return;
    setState(() {
      _healthAuditRunning = true;
      _healthAuditError = null;
    });
    try {
      final mediaLibrary = MediaLibraryService();
      final report = await StorageHealthService(
        storageManager: StorageManager(),
        mediaLibrary: mediaLibrary,
        fingerprintCatalog: FingerprintCatalogService(
          mediaLibrary: mediaLibrary,
        ),
      ).inspect();
      if (!mounted) return;
      setState(() => _healthReport = report);
    } catch (error) {
      if (mounted) setState(() => _healthAuditError = error.toString());
    } finally {
      if (mounted) setState(() => _healthAuditRunning = false);
    }
  }

  Future<void> _runLibraryBatch() async {
    if (_batchRunning) return;
    setState(() {
      _batchRunning = true;
      _cancelBatchRequested = false;
      _batchProgress = 'Preparing media library scan…';
    });
    try {
      final result = await _queue.runLibraryBatch(
        shouldCancel: () => _cancelBatchRequested,
        onProgress: (completed, total) {
          if (!mounted) return;
          setState(() => _batchProgress = total == 0
              ? 'No media to process.'
              : 'Processed $completed of $total items…');
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(
          result.cancelled
              ? 'Library batch stopped after ${result.processed} of ${result.total} items: ${result.succeeded} fingerprinted, ${result.failed} failed.'
              : 'Library batch finished: ${result.succeeded} fingerprinted, ${result.alreadyFingerprinted} already ready, ${result.failed} failed (total ${result.total}).',
        )),
      );
      await _refreshJobs();
      await _refreshDiagnostics();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Library batch failed', 'لائبریری بیچ ناکام ہو گیا')}: $error')),
      );
    } finally {
      if (mounted) setState(() {
        _batchRunning = false;
        _cancelBatchRequested = false;
        _batchProgress = null;
      });
    }
  }

  Future<void> _exportReport(ReportSummary report) async {
    if (_exportingReport) return;
    setState(() => _exportingReport = true);
    try {
      final comparisons = await ReportsService().loadAllComparisons();
      final document = pw.Document();
      final generated = report.generatedAt.toLocal().toString().split('.').first;
      final rows = <List<String>>[
        ['MEDIA LIBRARY', 'Audio files', report.audio.toString()],
        ['MEDIA LIBRARY', 'Video files', report.video.toString()],
        ['IDENTIFICATION', 'Saved comparisons', report.comparisons.toString()],
      ];
      document.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          pw.Text(appText(context, 'Content ID Activity Report', 'Content ID سرگرمی کی رپورٹ'),
              style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 5),
          pw.Text('${appText(context, 'Generated', 'تیار کردہ')}: $generated',
              style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 18),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(1.15),
              1: const pw.FlexColumnWidth(2.5),
              2: const pw.FlexColumnWidth(0.8),
            },
            children: [
              _reportPdfRow(['SECTION', 'METRIC', 'COUNT'], header: true),
              ...rows.map((row) => _reportPdfRow(row)),
            ],
          ),
          if (comparisons.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Text(appText(context, 'CONTENT ID COMPARISONS — FULL HISTORY', 'CONTENT ID موازنہ — مکمل تاریخ'),
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              children: [
                _reportPdfRow(['QUERY', 'REFERENCE', 'CONFIDENCE', 'OFFSET'], header: true),
                ...comparisons.map((item) {
                  final score = (item['match_score'] as num?)?.toDouble();
                  return _reportPdfRow([
                    item['left_name']?.toString() ?? 'Unknown',
                    item['right_name']?.toString() ?? 'Unknown',
                    score == null ? 'N/A' : '${(score * 100).toStringAsFixed(1)}%',
                    item['offset_ms']?.toString() ?? 'N/A',
                  ]);
                }),
              ],
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Text(
            'This report contains local Content ID database totals. It does not verify ownership, legal status, or external platform claims.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ));
      await Printing.layoutPdf(
        onLayout: (_) async => document.save(),
        name: 'content-id-activity-report.pdf',
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'PDF export failed', 'PDF برآمد نہیں ہو سکی')}: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingReport = false);
    }
  }

  pw.TableRow _reportPdfRow(List<String> values, {bool header = false}) {
    return pw.TableRow(
      decoration: header ? const pw.BoxDecoration(color: PdfColors.grey300) : null,
      children: values.map((value) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: pw.Text(value, style: pw.TextStyle(
          fontSize: 8,
          fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
        )),
      )).toList(),
    );
  }

  Future<void> _refreshDiagnostics() async {
    final next = _loadDiagnostics();
    setState(() {
      _diagnostics = next;
      _healthReport = null;
      _healthAuditError = null;
    });
    await next;
  }

  Future<void> _refreshJobs() async {
    final next = _queue.jobs();
    setState(() => _jobs = next);
    await next;
  }

  Future<void> _runJobAction(
    Map<String, Object?> job, {
    required bool retry,
  }) async {
    final id = job['id'].toString();
    try {
      if (retry) {
        await _queue.retry(id);
      } else {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(appText(context, 'Cancel processing job?', 'پروسیسنگ کا کام منسوخ کریں؟')),
            content: const Text(
              'Processing stops at the next safe checkpoint. A native decode already in progress may finish first; no new fingerprint should be committed after cancellation.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(appText(context, 'Keep job', 'کام جاری رکھیں')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(appText(context, 'Cancel job', 'کام منسوخ کریں')),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await _queue.cancel(id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(retry
              ? 'Retry attempt finished. Check the updated job status.'
              : 'Job marked as cancelled.'),
        ),
      );
      await _refreshJobs();
      await _refreshDiagnostics();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Queue action failed', 'قطار کی کارروائی ناکام ہو گئی')}: $error')),
      );
    }
  }

  Color _statusColor(BuildContext context, String status) {
    final colors = Theme.of(context).colorScheme;
    switch (status) {
      case 'failed':
        return colors.error;
      case 'completed':
        return colors.tertiary;
      case 'running':
      case 'queued':
        return colors.primary;
      case 'cancelled':
        return colors.onSurfaceVariant;
      default:
        return colors.tertiary;
    }
  }

  Widget _metric(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: colors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SpaceAppBar(
        title: _queueSearchOpen
            ? TextField(
                controller: _queueSearchController,
                autofocus: true,
                onChanged: (value) => setState(() => _queueSearchQuery = value),
                decoration: InputDecoration(
                  hintText: appText(context, 'Search processing queue', 'پروسیسنگ قطار تلاش کریں'),
                  border: InputBorder.none,
                  suffixIcon: _queueSearchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: appText(context, 'Clear search', 'تلاش صاف کریں'),
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _queueSearchController.clear();
                            setState(() => _queueSearchQuery = '');
                          },
                        ),
                ),
              )
            : Text(appText(context, 'Content ID Manager', 'Content ID مینیجر')),
        actions: [
          IconButton(
            tooltip: _queueSearchOpen ? appText(context, 'Close queue search', 'قطار کی تلاش بند کریں') : appText(context, 'Search processing queue', 'پروسیسنگ قطار تلاش کریں'),
            icon: Icon(_queueSearchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _queueSearchOpen = !_queueSearchOpen;
                if (_queueSearchOpen) {
                  _tabs.animateTo(1);
                } else {
                  _queueSearchQuery = '';
                  _queueSearchController.clear();
                }
              });
            },
          ),
          IconButton(
            tooltip: appText(context, 'Fingerprint Library', 'فنگر پرنٹ لائبریری'),
            onPressed: _batchRunning ? null : _runLibraryBatch,
            icon: _batchRunning
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.library_add_check_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: false,
          tabs: [
            Tab(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(appText(context, 'System', 'سسٹم')),
              ),
            ),
            const Tab(text: 'Processing Queue'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_batchProgress != null)
            Material(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(children: [
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_batchProgress!)),
                  if (_batchRunning && !_cancelBatchRequested)
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _cancelBatchRequested = true;
                        _batchProgress = 'Stopping after current item…';
                      }),
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: Text(appText(context, 'Stop', 'روکیں')),
                    ),
                ]),
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _systemTab(),
                _queueTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _systemTab() {
    return FutureBuilder<_Diagnostics>(
      future: _diagnostics,
      builder: (context, snapshot) {
        // Keep the last diagnostics visible while a background refresh runs.
        // Replacing this tab with a loader made its contents flash on refresh.
        if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
          return Center(child: Text(appText(context, 'Loading system health…', 'Loading system health…')));
        }
        if (snapshot.hasError) {
          return _errorState('Diagnostics failed: ${snapshot.error}',
              onRetry: _refreshDiagnostics);
        }
        final data = snapshot.data!;
        final report = data.summary;
        final health = _healthReport;
        return RefreshIndicator(
          onRefresh: _refreshDiagnostics,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 16),
            children: [
              Text(appText(context, 'System health', 'سسٹم کی صحت'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 9),
              if (health == null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appText(
                            context,
                            'Storage integrity scan',
                            'Storage integrity scan',
                          ),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          appText(
                            context,
                            'The detailed check verifies media and fingerprint files. It is available when needed and does not run automatically every time this page opens.',
                            'The detailed check verifies media and fingerprint files. It is available when needed and does not run automatically every time this page opens.',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (_healthAuditError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _healthAuditError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: _healthAuditRunning
                              ? null
                              : _runStorageHealthAudit,
                          icon: _healthAuditRunning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.health_and_safety_outlined),
                          label: Text(_healthAuditRunning
                              ? appText(context, 'Checking storage…', 'Checking storage…')
                              : appText(context, 'Run integrity check', 'Run integrity check')),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                _metric(context, 'Media records',
                    health.registeredMediaCount.toString(),
                    Icons.perm_media_outlined),
                const SizedBox(height: 9),
                _metric(context, 'Healthy media',
                    health.healthyMediaCount.toString(),
                    Icons.verified_outlined),
                const SizedBox(height: 9),
                _metric(context, 'Missing media files',
                    health.missingMediaIds.length.toString(),
                    Icons.link_off_rounded),
                const SizedBox(height: 9),
                _metric(context, 'Corrupt media files',
                    health.corruptMediaIds.length.toString(),
                    Icons.gpp_bad_outlined),
                const SizedBox(height: 9),
                _metric(context, 'Fingerprint records',
                    health.registeredFingerprintCount.toString(),
                    Icons.fingerprint_rounded),
                const SizedBox(height: 9),
                _metric(context, 'Healthy fingerprint artifacts',
                    health.healthyFingerprintCount.toString(),
                    Icons.verified_user_outlined),
                const SizedBox(height: 9),
                _metric(context, 'Missing fingerprint artifacts',
                    health.missingFingerprintIds.length.toString(),
                    Icons.broken_image_outlined),
                const SizedBox(height: 9),
                _metric(context, 'Corrupt fingerprint artifacts',
                    health.corruptFingerprintIds.length.toString(),
                    Icons.warning_amber_rounded),
                const SizedBox(height: 9),
                _metric(context, 'Orphaned fingerprint artifacts',
                    health.orphanedFingerprintArtifactPaths.length.toString(),
                    Icons.delete_sweep_outlined),
                if (health.unavailableMediaIds.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _metric(context, 'Unavailable media records',
                      health.unavailableMediaIds.length.toString(),
                      Icons.warning_amber_rounded),
                ],
                if (health.unavailableFingerprintIds.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _metric(context, 'Unavailable fingerprint artifacts',
                      health.unavailableFingerprintIds.length.toString(),
                      Icons.pending_outlined),
                ],
                if (health.missingMediaIds.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _issueCard(context, 'Missing media IDs', health.missingMediaIds),
                ],
                if (health.corruptMediaIds.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _issueCard(context, 'Corrupt or unmanaged media IDs',
                      health.corruptMediaIds),
                ],
                if (health.missingFingerprintIds.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _issueCard(context, 'Missing fingerprint IDs',
                      health.missingFingerprintIds),
                ],
                if (health.corruptFingerprintIds.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _issueCard(context, 'Corrupt or unmanaged fingerprint IDs',
                      health.corruptFingerprintIds),
                ],
                if (health.orphanedFingerprintArtifactPaths.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _issueCard(context, 'Orphaned fingerprint files',
                      health.orphanedFingerprintArtifactPaths),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _healthAuditRunning
                        ? null
                        : _runStorageHealthAudit,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(appText(context, 'Run check again', 'Run check again')),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(appText(context, 'Content ID activity', 'Content ID سرگرمی'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 9),
              _metric(context, 'Active processing jobs',
                  report.pendingJobs.toString(),
                  Icons.pending_actions_rounded),
              const SizedBox(height: 9),
              _metric(context, 'Failed processing jobs',
                  report.failedJobs.toString(),
                  Icons.error_outline_rounded),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(appText(context, 'Media library', 'میڈیا لائبریری'),
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _exportingReport ? null : () => _exportReport(report),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: Theme.of(context).textTheme.labelSmall,
                    ),
                    icon: _exportingReport
                        ? const SizedBox(width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.picture_as_pdf_outlined, size: 16),
                    label: Text(_exportingReport ? appText(context, 'Preparing', 'تیاری جاری ہے') : appText(context, 'Export PDF', 'PDF برآمد کریں')),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              _metric(context, 'Audio', report.audio.toString(),
                  Icons.music_note_rounded),
              const SizedBox(height: 9),
              _metric(context, 'Video', report.video.toString(),
                  Icons.video_library_outlined),
              const SizedBox(height: 12),
              Text(appText(context, 'Identification', 'شناخت'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 9),
              _metric(context, 'Comparisons', report.comparisons.toString(),
                  Icons.compare_arrows_rounded),
              const SizedBox(height: 12),
              Text(appText(context, 'Recent Content ID comparisons', 'حالیہ Content ID موازنہ'),
                  style: Theme.of(context).textTheme.titleMedium),
              if (report.recentComparisons.isNotEmpty) ...[
                const SizedBox(height: 9),
                ...report.recentComparisons.map((item) {
                  final score = (item['match_score'] as num?)?.toDouble();
                  final scoreText = score == null
                      ? 'Score unavailable'
                      : '${(score * 100).toStringAsFixed(1)}% confidence';
                  final offset = item['offset_ms'] as int?;
                  final subtitle = '${item['algorithm_key'] ?? 'Unknown algorithm'} • $scoreText • ${item['matched_landmarks'] ?? 0} matched points${offset == null ? '' : ' • ${offset}ms offset'}';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 7),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.compare_arrows_rounded),
                      title: Text(
                        '${item['left_name']}  ↔  ${item['right_name']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [subtitle, if (item['created_at'] != null) item['created_at'].toString()].join('\\n'),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        );
      },
    );
  }


  Widget _issueCard(
    BuildContext context,
    String title,
    List<String> values,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(
              color: colors.onErrorContainer,
              fontWeight: FontWeight.w700,
            )),
            const SizedBox(height: 4),
            Text(
              '${values.take(10).join(', ')}${values.length > 10 ? '…' : ''}',
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }

  Widget _queueTab() {
    return FutureBuilder<List<Map<String, Object?>>>(
      future: _jobs,
      builder: (context, snapshot) {
        // Keep the last queue state visible while a background refresh runs.
        if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
          return Center(child: Text(appText(context, 'Loading processing queue…', 'Loading processing queue…')));
        }
        if (snapshot.hasError) {
          return _errorState('Queue could not be loaded: ${snapshot.error}',
              onRetry: _refreshJobs);
        }
        final jobs = snapshot.data ?? const <Map<String, Object?>>[];
        final query = _queueSearchQuery.trim().toLowerCase();
        final visibleJobs = query.isEmpty
            ? jobs
            : jobs.where((job) => job.values
                .map((value) => value?.toString() ?? '')
                .join(' ')
                .toLowerCase()
                .contains(query)).toList();
        if (jobs.isEmpty) {
          return LayoutBuilder(
            builder: (context, constraints) => RefreshIndicator(
              onRefresh: _refreshJobs,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  SizedBox(
                    height: constraints.maxHeight,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.task_alt_rounded, size: 48,
                                color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: 12),
                            Text(appText(context, 'No processing jobs yet', 'ابھی کوئی پروسیسنگ کام موجود نہیں'),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 6),
                            Text(
                              'Content ID processing activity will appear here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (visibleJobs.isEmpty) {
          return Center(child: Text(appText(context, 'No matching processing jobs.', 'کوئی مماثل پروسیسنگ کام نہیں ملا۔')));
        }
        return RefreshIndicator(
          onRefresh: _refreshJobs,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 24),
            itemCount: visibleJobs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 9),
            itemBuilder: (context, index) {
              final job = visibleJobs[index];
              final status = job['status'].toString();
              final progress = (job['progress'] as num?)?.toDouble() ?? 0;
              final canRetry = status == 'failed';
              final canCancel = {'pending', 'queued', 'running'}.contains(status);
              return Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              job['job_type'].toString().replaceAll('_', ' '),
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          PopupMenuButton<String>(
                            enabled: canRetry || canCancel,
                            onSelected: (value) => _runJobAction(job,
                                retry: value == 'retry'),
                            itemBuilder: (_) => [
                              if (canRetry)
                                PopupMenuItem(
                                  value: 'retry',
                                  child: Text(appText(context, 'Return to queue', 'قطار میں واپس جائیں')),
                                ),
                              if (canCancel)
                                PopupMenuItem(
                                  value: 'cancel',
                                  child: Text(appText(context, 'Mark cancelled', 'منسوخ نشان زد کریں')),
                                ),
                            ],
                          ),
                        ],
                      ),
                      Text(
                        '${job['target_type'] ?? 'Task'}: ${job['target_id'] ?? job['id']}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: _statusColor(context, status)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                color: _statusColor(context, status),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text('Attempt ${job['attempts'] ?? 0}',
                              style: Theme.of(context).textTheme.bodySmall),
                          const Spacer(),
                          if (status != 'running')
                            Text('${progress.toStringAsFixed(0)}%',
                                style: Theme.of(context).textTheme.labelMedium),
                        ],
                      ),
                      if (status == 'running' || progress > 0) ...[
                        const SizedBox(height: 8),
                        status == 'running'
                            ? const LinearProgressIndicator()
                            : LinearProgressIndicator(value: progress / 100),
                      ],
                      if ((job['error_message'] as String?)?.isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        Text(
                          job['error_message'].toString(),
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Text(
                        'Updated: ${job['updated_at']}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _errorState(String message, {required Future<void> Function() onRetry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 42),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(appText(context, 'Retry', 'دوبارہ کوشش کریں')),
            ),
          ],
        ),
      ),
    );
  }
}

class _Diagnostics {
  const _Diagnostics(this.summary);

  final ReportSummary summary;
}