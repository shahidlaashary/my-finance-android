import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _diagnostics = _loadDiagnostics();
    _jobs = _recoverAndLoadJobs();
  }

  @override
  void dispose() {
    _queueSearchController.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<List<Map<String, Object?>>> _recoverAndLoadJobs() async {
    await _queue.recoverInterruptedJobs();
    return _queue.jobs();
  }

  Future<_Diagnostics> _loadDiagnostics() async {
    final summary = await ReportsService().load();
    final storage = StorageManager();
    final mediaLibrary = MediaLibraryService();
    final health = await StorageHealthService(
      storageManager: storage,
      mediaLibrary: mediaLibrary,
      fingerprintCatalog: FingerprintCatalogService(
        mediaLibrary: mediaLibrary,
      ),
    ).inspect();
    // Loading the report requires a successful database connection, so a
    // completed diagnostics snapshot confirms the database is connected.
    return _Diagnostics(summary, health);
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
        SnackBar(content: Text('Library batch failed: $error')),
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
          pw.Text('Content ID Activity Report',
              style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 5),
          pw.Text('Generated: $generated',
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
            pw.Text('CONTENT ID COMPARISONS — FULL HISTORY',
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
          SnackBar(content: Text('PDF export failed: $error')),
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
    setState(() => _diagnostics = next);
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
            title: const Text('Cancel processing job?'),
            content: const Text(
              'Processing stops at the next safe checkpoint. A native decode already in progress may finish first; no new fingerprint should be committed after cancellation.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep job'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Cancel job'),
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
        SnackBar(content: Text('Queue action failed: $error')),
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
    final tabLabelStyle = Theme.of(context).textTheme.labelLarge;
    final textScaler = MediaQuery.textScalerOf(context);
    final systemTabText = TextPainter(
      text: TextSpan(text: 'System', style: tabLabelStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
    )..layout();
    final queueTabText = TextPainter(
      text: TextSpan(text: 'Processing Queue', style: tabLabelStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
    )..layout();
    final systemTabShift = (queueTabText.width - systemTabText.width) / 2;

    return Scaffold(
      appBar: SpaceAppBar(
        title: _queueSearchOpen
            ? TextField(
                controller: _queueSearchController,
                autofocus: true,
                onChanged: (value) => setState(() => _queueSearchQuery = value),
                decoration: InputDecoration(
                  hintText: 'Search processing queue',
                  border: InputBorder.none,
                  suffixIcon: _queueSearchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _queueSearchController.clear();
                            setState(() => _queueSearchQuery = '');
                          },
                        ),
                ),
              )
            : const Text('Content ID Manager'),
        actions: [
          IconButton(
            tooltip: _queueSearchOpen ? 'Close queue search' : 'Search processing queue',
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
            tooltip: 'Fingerprint Library',
            onPressed: _batchRunning ? null : _runLibraryBatch,
            icon: _batchRunning
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.library_add_check_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(
              child: Padding(
                padding: EdgeInsets.only(left: (systemTabShift - 6).clamp(0.0, double.infinity)),
                child: const Text('System'),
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
                      label: const Text('Stop'),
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
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _errorState('Diagnostics failed: ${snapshot.error}',
              onRetry: _refreshDiagnostics);
        }
        final data = snapshot.data!;
        final report = data.summary;
        final health = data.health;
        return RefreshIndicator(
          onRefresh: _refreshDiagnostics,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            children: [
              Text('System health',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 9),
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
              const SizedBox(height: 12),
              Text('Content ID activity',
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
                    child: Text('Media library',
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
                    label: Text(_exportingReport ? 'Preparing' : 'Export PDF'),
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
              Text('Identification',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 9),
              _metric(context, 'Comparisons', report.comparisons.toString(),
                  Icons.compare_arrows_rounded),
              const SizedBox(height: 12),
              Text('Recent Content ID comparisons',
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
              const SizedBox(height: 14),
              Text('Content ID tools overview',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _managerSection(
                context,
                title: 'Media Library',
                icon: Icons.perm_media_outlined,
                subtitle: 'Imported source files and managed storage',
                children: [
                  _managerDetail('Total media records', report.media.toString()),
                  _managerDetail('Audio files', report.audio.toString()),
                  _managerDetail('Video files', report.video.toString()),
                  _managerDetail('Healthy media files', health.healthyMediaCount.toString()),
                  _managerDetail('Missing or corrupt media', (health.missingMediaIds.length + health.corruptMediaIds.length).toString()),
                  const Text('Import audio, video and image sources; search, preview, inspect file metadata and remove managed media with its Content ID fingerprints.'),
                ],
              ),
              _managerSection(
                context,
                title: 'Audio Match',
                icon: Icons.graphic_eq_rounded,
                subtitle: 'Audio fingerprinting and library matching',
                children: [
                  _managerDetail('Available audio sources', report.audio.toString()),
                  _managerDetail('Fingerprint records (all media types)', report.fingerprints.toString()),
                  const Text('Generate audio fingerprints, search the imported library for matching recordings, review match results and monitor or cancel processing jobs.'),
                ],
              ),
              _managerSection(
                context,
                title: 'Composition Match',
                icon: Icons.music_note_rounded,
                subtitle: 'Potential composition similarities',
                children: [
                  _managerDetail('Available audio sources', report.audio.toString()),
                  _managerDetail('Available video sources', report.video.toString()),
                  const Text('Analyze imported recordings and video sources for potential composition similarities. Candidate results are indicators for review, not proof of ownership or infringement.'),
                  const Text('Composition scan totals and history are not currently exposed by the reporting database, so no unsupported count is shown.'),
                ],
              ),
              _managerSection(
                context,
                title: 'Visual Match',
                icon: Icons.video_camera_back_outlined,
                subtitle: 'Persistent video fingerprints and frame matching',
                children: [
                  _managerDetail('Available video sources', report.video.toString()),
                  _managerDetail('Fingerprint records (all media types)', report.fingerprints.toString()),
                  const Text('Generate persistent video fingerprints, scan a selected video against the imported library, and inspect confidence, matching frames and time offsets.'),
                  const Text('Video-only fingerprint coverage and scan history are not separately reported yet.'),
                ],
              ),
              _managerSection(
                context,
                title: 'Media Comparison',
                icon: Icons.compare_arrows_rounded,
                subtitle: 'One-off audio, video and image comparisons',
                children: [
                  _managerDetail('Saved comparison records', report.comparisons.toString()),
                  _managerDetail('Recent results available', report.recentComparisons.length.toString()),
                  const Text('Compare two imported files and review similarity signals, estimated offsets or image-hash distance. Comparison history is saved; comparisons do not create permanent fingerprints or Reference Library entries.'),
                ],
              ),
              _managerSection(
                context,
                title: 'Reference Library',
                icon: Icons.inventory_2_outlined,
                subtitle: 'Generated fingerprint catalog and integrity',
                children: [
                  _managerDetail('Fingerprint records', health.registeredFingerprintCount.toString()),
                  _managerDetail('Healthy fingerprint artifacts', health.healthyFingerprintCount.toString()),
                  _managerDetail('Missing artifacts', health.missingFingerprintIds.length.toString()),
                  _managerDetail('Corrupt artifacts', health.corruptFingerprintIds.length.toString()),
                  _managerDetail('Orphaned artifact files', health.orphanedFingerprintArtifactPaths.length.toString()),
                  const Text('Browse and search generated audio/visual references, inspect their details, or remove a fingerprint while keeping its imported source media.'),
                ],
              ),
              _managerSection(
                context,
                title: 'System & Reports',
                icon: Icons.analytics_outlined,
                subtitle: 'Health checks, processing and activity reports',
                children: [
                  _managerDetail('Active processing jobs', report.pendingJobs.toString()),
                  _managerDetail('Failed processing jobs', report.failedJobs.toString()),
                  _managerDetail('Saved comparisons', report.comparisons.toString()),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: _batchRunning ? null : _runLibraryBatch,
                      icon: const Icon(Icons.library_add_check_rounded, size: 18),
                      label: const Text('Run library fingerprint batch'),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _exportingReport ? null : () => _exportReport(report),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(_exportingReport ? 'Preparing PDF' : 'Export activity PDF'),
                    ),
                  ),
                  const Text('Use the Processing Queue tab to search jobs, inspect progress and errors, retry failed jobs or cancel queued/running work.'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }


  Widget _managerSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required String subtitle,
    required List<Widget> children,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: colors.primary, size: 20),
        ),
        title: Text(title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                )),
        subtitle: Text(subtitle,
            style: Theme.of(context).textTheme.bodySmall),
        children: [
          const Divider(height: 8),
          ...children.expand((child) => [
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: child,
                ),
              ]),
        ],
      ),
    );
  }

  Widget _managerDetail(String label, String value) {
    return Row(
      children: [
        Expanded(child: Text(label,
            style: Theme.of(context).textTheme.bodyMedium)),
        Text(value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                )),
      ],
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
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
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
                            Text('No processing jobs yet',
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
          return const Center(child: Text('No matching processing jobs.'));
        }
        return RefreshIndicator(
          onRefresh: _refreshJobs,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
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
                                const PopupMenuItem(
                                  value: 'retry',
                                  child: Text('Return to queue'),
                                ),
                              if (canCancel)
                                const PopupMenuItem(
                                  value: 'cancel',
                                  child: Text('Mark cancelled'),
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
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Diagnostics {
  const _Diagnostics(this.summary, this.health);

  final ReportSummary summary;
  final StorageHealthReport health;
}