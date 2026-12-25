import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../admin_nav.dart';
import '../kit/admin_format.dart';
import '../kit/admin_widgets.dart';
import 'email_deliveries_screen.dart' show FigureRow;
import 'operations_data.dart';

/// Whether uploads are checked for viruses, and what the checks found.
class AdminFileScansScreen extends StatefulWidget {
  const AdminFileScansScreen({super.key});

  @override
  State<AdminFileScansScreen> createState() => _AdminFileScansScreenState();
}

class _AdminFileScansScreenState extends State<AdminFileScansScreen> {
  FileScanReport? _report;
  Object? _error;
  bool _loading = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (adminMay(context, AdminRoles.fileScan)) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await FileScansAdmin(adminApi(context)).report();
      if (!mounted) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!adminMay(context, AdminRoles.fileScan)) {
      return const AdminPageFrame(
        title: 'Upload scanning',
        children: [
          RoleNoAccess(what: 'upload scanning', roles: AdminRoles.fileScan),
        ],
      );
    }
    final report = _report;
    return AdminPageFrame(
      title: 'Upload scanning',
      onRefresh: _load,
      children: [
        const AdminIntro(
          'Upload scanning',
          'Whether uploads are checked for viruses, and what the checks '
              'found. Images are refused on upload when unsafe; documents '
              'are checked just after upload and cannot be opened until they '
              'pass.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('scans-check-again'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            label: Text(
              _loading && report != null ? 'Checking…' : 'Check again',
            ),
          ),
        ),
        if (report != null) ...[
          const SizedBox(height: Space.x2),
          MetaText(
            'Figures as of ${formatWhen(report.fetchedAt.toIso8601String())}.',
          ),
        ],
        const SizedBox(height: Space.x4),
        if (_error != null)
          LoadError(_error!, onRetry: _load)
        else if (report == null)
          const LoadingBlock('Loading the scanning figures')
        else
          ..._body(context, report),
      ],
    );
  }

  List<Widget> _body(BuildContext context, FileScanReport r) {
    final c = context.colors;
    final uploader = r.showsUploader;
    final wait = r.oldestWait;
    return [
      if (!r.scanning)
        AdminSection(
          key: const Key('scans-off'),
          title: 'Scanning is off',
          children: [
            const Text(
              'This API server does not check uploads for viruses: its '
              'scanner is set to “none”. Photos, logos, signatures and '
              'documents are stored without a check, and documents show no '
              'scan status. Scanning is turned on in the server’s settings '
              '(MALWARE_SCANNER=clamav).',
            ),
            if (r.anyCount) ...[
              const SizedBox(height: Space.x2),
              const Text(
                'The figures below are from when it was on, or from the '
                'worker.',
              ),
            ],
          ],
        )
      else
        Padding(
          key: const Key('scans-on'),
          padding: const EdgeInsets.only(bottom: Space.x4),
          child: Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const ToneBadge('Scanning is on', tone: Tone.success),
              Text('Scanner: ${r.scannerName}'),
            ],
          ),
        ),
      AdminSection(
        title: 'Documents by result',
        children: [
          const Text(
            'Onboarding documents, application files, books attachments and '
            'uploaded agreement PDFs. Images are checked as they are uploaded '
            'and are not counted here.',
          ),
          const SizedBox(height: Space.x2),
          FigureRow('Being checked', r.count('PENDING'), emphasis: true),
          FigureRow('Clean', r.count('CLEAN')),
          FigureRow('Removed as unsafe', r.count('INFECTED'), emphasis: true),
          FigureRow('Uploaded before scanning', r.count('LEGACY_UNSCANNED')),
        ],
      ),
      AdminSection(
        key: const Key('scans-oldest'),
        title: 'Oldest file waiting',
        children: [
          if (wait == null)
            const Text('Nothing is waiting to be checked.')
          else if (wait.inMinutes < pendingAlertMinutes) ...[
            Text(
              waitText(wait),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('Waiting since ${formatWhen(r.oldestPendingAt)}.'),
          ] else
            Notice(
              'The oldest file has waited ${waitText(wait)}.',
              tone: Tone.warning,
              detail:
                  'Files are usually checked within seconds. After 15 '
                  'minutes the scanner may be down or unreachable: check the '
                  'worker’s logs and the ClamAV service. Files stay waiting '
                  'and are tried again until it answers.',
            ),
        ],
      ),
      AdminSection(
        title: 'Being checked',
        children: [
          const Text(
            'The latest 50, newest first. No file names or owners are shown.',
          ),
          const SizedBox(height: Space.x3),
          if (r.pending.isEmpty)
            const Text('No file is being checked right now.'),
          for (final i in r.pending)
            AdminRow(
              key: Key('pending-${i.id}'),
              title: i.kindLabel,
              lines: [
                Text(sizeText(i.sizeBytes)),
                if (uploader) Text('Uploaded by: ${i.uploader ?? '–'}'),
                MetaText('Uploaded ${_when(i.uploadedAt)}'),
                Text('Tries: ${i.attempts}'),
                Text('Last problem: ${i.lastError ?? 'None'}'),
                Text('Next try: ${_when(i.nextAttemptAt)}'),
              ],
            ),
        ],
      ),
      AdminSection(
        title: 'Removed as unsafe',
        children: [
          const Text(
            'The latest 50, most recent first. Each file was deleted when it '
            'failed the check, and its uploader was told to upload a clean '
            'copy.',
          ),
          const SizedBox(height: Space.x3),
          if (r.infected.isEmpty) const Text('No file has failed the check.'),
          for (final i in r.infected)
            AdminRow(
              key: Key('infected-${i.id}'),
              title: i.kindLabel,
              lines: [
                Text(sizeText(i.sizeBytes)),
                if (uploader) Text('Uploaded by: ${i.uploader ?? '–'}'),
                MetaText('Uploaded ${_when(i.uploadedAt)}'),
                Text('Found ${_when(i.scannedAt)}'),
                Text('Signature: ${i.signature ?? 'Not given'}'),
              ],
            ),
        ],
      ),
      AdminSection(
        title: 'Images checked by this API server',
        children: [
          const Text(
            'Since it last started. Documents are checked by the worker, '
            'whose figures are in its logs.',
          ),
          const SizedBox(height: Space.x2),
          if (r.processCounts.isEmpty)
            const Text(
              'No images have been checked since this server started.',
            ),
          for (final (key, files) in r.processCounts)
            Row(
              key: Key('process-$key'),
              children: [
                if (key.endsWith('.INFECTED') && files > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.x2),
                    child: Icon(
                      Icons.gpp_bad_outlined,
                      color: c.danger,
                      semanticLabel: 'Unsafe',
                    ),
                  ),
                Expanded(child: FigureRow(processLabel(key), files)),
              ],
            ),
        ],
      ),
    ];
  }

  static String _when(String? at) => at == null ? '–' : formatWhen(at);
}
