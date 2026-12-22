import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/services/export_service.dart';
import '../../../data/services/google_drive_service.dart';
import '../../../state/app_controller.dart';
import '../../../state/practical_controller.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/study_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../../state/vault_controller.dart';
import 'about_screen.dart';
import 'data_manager_screen.dart';
import 'recycle_bin_screen.dart';
import 'tag_manager_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _reloadAll(BuildContext context) async {
    await Future.wait([
      context.read<SyllabusController>().loadAll(),
      context.read<PyqController>().loadAll(),
      context.read<PracticalController>().loadAll(),
      context.read<VaultController>().loadAll(),
      context.read<StudyController>().loadSessions(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final vault = context.watch<VaultController>();
    final syllabus = context.watch<SyllabusController>();
    final drive = GoogleDriveService.instance;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
        children: [
          _Header('Appearance'),
          Card(
            child: ListTile(
              leading: Icon(
                app.themeMode == ThemeMode.dark
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
              ),
              title: const Text('Theme'),
              subtitle: Text(
                app.themeMode == ThemeMode.dark ? 'Dark (default)' : 'Light',
              ),
              trailing: Switch(
                value: app.themeMode == ThemeMode.dark,
                onChanged: (isDark) =>
                    app.setThemeMode(isDark ? ThemeMode.dark : ThemeMode.light),
              ),
            ),
          ),
          const SizedBox(height: 16),

          _Header('Study Preferences'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.repeat_rounded),
                  title: const Text('Revision Intervals'),
                  subtitle: Text(
                    app.revisionIntervals.map((d) => '${d}d').join(' · '),
                  ),
                  onTap: () => _editIntervals(context, app),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Daily Revision Digest'),
                  subtitle: Text(
                    app.dailyDigestEnabled
                        ? 'At ${app.dailyDigestHour.toString().padLeft(2, '0')}:${app.dailyDigestMinute.toString().padLeft(2, '0')}'
                        : 'Off',
                  ),
                  value: app.dailyDigestEnabled,
                  onChanged: (v) => app.setDailyDigest(
                    enabled: v,
                    dueCount:
                        syllabus.dueRevisions.length +
                        context.read<PyqController>().dueRevisions.length,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.label_outline_rounded),
                  title: const Text('Tag Manager'),
                  subtitle: Text(
                    '${syllabus.tags.length} tag(s) across topics, notes, files, PYQs',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TagManagerScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.import_export_rounded),
                  title: const Text('Import, Converter & Data Manager'),
                  subtitle: const Text(
                    'Strict JSON v1, Markdown outline converter, bulk delete',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DataManagerScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _Header('Google Drive Sync'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    drive.isSignedIn
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_outlined,
                  ),
                  title: Text(
                    drive.isSignedIn
                        ? (drive.currentAccount?.email ?? 'Connected')
                        : 'Connect Google Drive',
                  ),
                  subtitle: Text(
                    drive.isSignedIn
                        ? 'My Drive/${AppConstants.driveVaultFolderName}'
                        : 'Optional. Uses minimum drive.file permission.',
                  ),
                  trailing: TextButton(
                    onPressed: _busy ? null : () => _toggleDriveAuth(context),
                    child: Text(drive.isSignedIn ? 'Sign out' : 'Sign in'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sync_rounded),
                  title: const Text('Sync Queue Now'),
                  subtitle: Text(
                    'Pending: ${vault.pendingSyncCount} · Conflicts: ${vault.conflictCount} · Last: ${Formatters.relative(vault.lastSyncedAt)}',
                  ),
                  onTap: _busy || vault.syncing
                      ? null
                      : () => vault.runSyncNow(),
                ),
                if (vault.syncMessage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        vault.syncMessage!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _Header('Backup & Export'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.archive_outlined),
                  title: const Text('Create Full ZIP Backup'),
                  subtitle: const Text(
                    'Exports database snapshot + local vault attachments',
                  ),
                  onTap: _busy ? null : () => _createBackup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_page_outlined),
                  title: const Text('Restore from ZIP Backup'),
                  onTap: _busy ? null : () => _restoreBackup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Export Markdown Report'),
                  onTap: _busy ? null : () => _exportMd(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: const Text('Export PDF Progress Report'),
                  onTap: _busy ? null : () => _exportPdf(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          _Header('Data Integrity'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Recycle Bin'),
                  subtitle: Text(
                    '${syllabus.deletedNodes.length} syllabus item(s) trashed',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RecycleBinScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('Recover Original Source Syllabus'),
                  subtitle: const Text(
                    'Restores missing/deleted imported items without deleting your notes',
                  ),
                  onTap: _busy
                      ? null
                      : () => _recoverOriginals(context, syllabus),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('About FINX'),
              subtitle: const Text(AppConstants.attribution),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AboutScreen()),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'FINX v${AppConstants.appVersion} · ${AppConstants.attribution}',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontWeight: FontWeight.w400),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleDriveAuth(BuildContext context) async {
    final drive = GoogleDriveService.instance;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (drive.isSignedIn) {
        await drive.signOut();
      } else {
        await drive.signIn();
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Google Drive sign-in unavailable offline or OAuth not configured: $e',
            ),
          ),
        );
      }
    }
  }

  Future<void> _editIntervals(BuildContext context, AppController app) async {
    final ctrl = TextEditingController(text: app.revisionIntervals.join(', '));
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Revision Intervals (days)'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(hintText: 'e.g. 1, 3, 7, 14, 30'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (ok == true) {
        final list = ctrl.text
            .split(',')
            .map((e) => int.tryParse(e.trim()))
            .whereType<int>()
            .toList();
        await app.setRevisionIntervals(list);
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _createBackup(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final res = await ExportService.createFullZipBackup();
      await SharePlus.instance.share(
        ShareParams(files: [XFile(res.filePath)], text: 'FINX Full Backup'),
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Backup created (${res.recordCount} rows, ${Formatters.fileSize(res.sizeBytes)})',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (picked.isEmpty || picked.first.path == null || !mounted) return;
      setState(() => _busy = true);
      final count = await ExportService.restoreFromZipBackup(
        picked.first.path!,
      );
      if (!context.mounted) return;
      await _reloadAll(context);
      messenger.showSnackBar(
        SnackBar(content: Text('Restored $count records from backup')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportMd(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final file = await ExportService.exportMarkdownReport();
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'FINX Markdown Export'),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final file = await ExportService.exportPdfReport();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'FINX PDF Progress Report',
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('PDF export failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recoverOriginals(
    BuildContext context,
    SyllabusController syllabus,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final restored = await syllabus.restoreAllMissingOriginals();
    if (mounted) {
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            restored == 0
                ? 'All original imported syllabus items are already present.'
                : 'Restored $restored original syllabus item(s).',
          ),
        ),
      );
    }
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}
