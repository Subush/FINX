import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/db/app_database.dart';
import '../../../data/services/json_schema_service.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/searchable_node_picker.dart';

class DataManagerScreen extends StatefulWidget {
  final int initialTab;
  const DataManagerScreen({super.key, this.initialTab = 0});

  @override
  State<DataManagerScreen> createState() => _DataManagerScreenState();
}

class _DataManagerScreenState extends State<DataManagerScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _importCtrl = TextEditingController();
  final _convInputCtrl = TextEditingController();
  final _autoTagCtrl = TextEditingController();

  ImportValidationResult? _preview;
  SyllabusImportMode _importMode = SyllabusImportMode.addUnderParent;
  String? _targetParentId;
  bool _moveOldToTrash = true;
  bool _unlinkQuestionsOnClear = false;
  bool _clearQuestionsOnClear = false;
  bool _busy = false;

  String _convMode = 'markdown'; // markdown | legacy
  String? _convertedJson;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this, initialIndex: widget.initialTab.clamp(0, 3));
  }

  @override
  void dispose() {
    _tabs.dispose();
    _importCtrl.dispose();
    _convInputCtrl.dispose();
    _autoTagCtrl.dispose();
    super.dispose();
  }

  Future<void> _shareJsonFile(String fileName, String content) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(content, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: fileName));
  }

  Future<void> _pickImportFile() async {
    try {
      final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json', 'txt']);
      if (res.isEmpty || res.first.path == null) return;
      final content = await File(res.first.path!).readAsString();
      _importCtrl.text = content;
      _validateImport();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read file: $e')));
      }
    }
  }

  void _validateImport() {
    final raw = _importCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _preview = null);
      return;
    }
    setState(() {
      _preview = JsonSchemaService.validateJson(raw);
    });
  }

  Future<void> _commitImport() async {
    final preview = _preview;
    if (preview == null || !preview.isValid || _busy) return;

    if (preview.schema == JsonSchemaService.syllabusSchema &&
        _importMode == SyllabusImportMode.replaceSubtree &&
        _targetParentId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a parent node to replace its children.')),
      );
      return;
    }

    if (preview.schema == JsonSchemaService.syllabusSchema &&
        _importMode == SyllabusImportMode.replaceEntireSyllabus) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace entire syllabus?'),
          content: Text(
            _moveOldToTrash
                ? 'Existing syllabus items will be moved to Recycle Bin. Original source archive remains recoverable.'
                : 'Existing live syllabus items will be permanently removed. Original source archive remains untouched.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Replace')),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _busy = true);
    try {
      final db = await AppDatabase.instance.database;
      ImportSummary summary;
      if (preview.schema == JsonSchemaService.syllabusSchema) {
        summary = await JsonSchemaService.applySyllabusImport(
          db: db,
          parsed: preview,
          mode: _importMode,
          targetParentId: _targetParentId,
          moveOldToTrash: _moveOldToTrash,
          unlinkQuestionsOnClear: _unlinkQuestionsOnClear,
          clearQuestionsOnClear: _clearQuestionsOnClear,
        );
      } else if (preview.schema == JsonSchemaService.pyqSchema) {
        summary = await JsonSchemaService.applyPyqImport(db: db, parsed: preview);
      } else {
        summary = await JsonSchemaService.applyTagsImport(db: db, parsed: preview);
      }
      if (!mounted) return;
      await Future.wait([
        context.read<SyllabusController>().loadAll(),
        context.read<PyqController>().loadAll(),
      ]);
      if (!mounted) return;
      final parts = <String>[
        if (summary.nodesCreated > 0) '${summary.nodesCreated} nodes created',
        if (summary.nodesUpdated > 0) '${summary.nodesUpdated} nodes updated',
        if (summary.nodesRemoved > 0) '${summary.nodesRemoved} nodes removed',
        if (summary.questionsCreated > 0) '${summary.questionsCreated} PYQs created',
        if (summary.questionsUpdated > 0) '${summary.questionsUpdated} PYQs updated',
        if (summary.tagsCreated > 0) '${summary.tagsCreated} tags created',
        if (summary.matchedLinks > 0) '${summary.matchedLinks} links matched',
      ];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(parts.isEmpty ? 'Import complete.' : 'Imported: ${parts.join(' · ')}')),
      );
      setState(() {
        _preview = null;
        _importCtrl.clear();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickConverterFile() async {
    try {
      final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json', 'md', 'txt']);
      if (res.isEmpty || res.first.path == null) return;
      final path = res.first.path!;
      final text = await File(path).readAsString();
      setState(() {
        _convMode = path.toLowerCase().endsWith('.json') ? 'legacy' : 'markdown';
        _convInputCtrl.text = text;
        _convertedJson = null;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Read error: $e')));
      }
    }
  }

  void _runConversion() {
    final input = _convInputCtrl.text.trim();
    if (input.isEmpty) return;
    try {
      String out;
      if (_convMode == 'legacy') {
        out = JsonSchemaService.convertLegacyMasterSyllabus(input);
      } else {
        final tags = _autoTagCtrl.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        out = JsonSchemaService.convertMarkdownOutline(input, autoTags: tags);
      }
      setState(() => _convertedJson = out);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Conversion error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Import & Data Manager'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Import'),
            Tab(text: 'Converter'),
            Tab(text: 'Export & Spec'),
            Tab(text: 'Bulk Delete'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildImportTab(),
          _buildConverterTab(),
          _buildExportTab(),
          _buildBulkDeleteTab(),
        ],
      ),
    );
  }

  Widget _buildImportTab() {
    final syllabus = context.watch<SyllabusController>();
    final preview = _preview;
    final parentNode = syllabus.byId(_targetParentId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.upload_file_outlined, size: 18),
                label: const Text('Pick .json File'),
                onPressed: _pickImportFile,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Validate'),
                onPressed: _validateImport,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _importCtrl,
          maxLines: 7,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(
            labelText: 'Or paste strict FINX JSON',
            hintText: '{"schema": "finx.syllabus.v1", ...}',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 14),
        if (preview != null) ...[
          Card(
            color: preview.isValid
                ? Theme.of(context).colorScheme.surfaceContainerHigh
                : Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        preview.isValid ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        preview.isValid ? 'Valid: ${preview.schema}' : 'Validation Failed (${preview.errors.length})',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!preview.isValid)
                    for (final err in preview.errors.take(15))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $err', style: const TextStyle(fontSize: 12)),
                      )
                  else ...[
                    if (preview.schema == JsonSchemaService.syllabusSchema) ...[
                      Text('Total nodes: ${preview.totalNodes} · Tags: ${preview.tags.length}'),
                      const SizedBox(height: 4),
                      Text(
                        preview.nodeCountsByType.entries.map((e) => '${e.key}: ${e.value}').join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else if (preview.schema == JsonSchemaService.pyqSchema) ...[
                      Text('Questions: ${preview.questions.length} · Tags: ${preview.tags.length}'),
                    ] else ...[
                      Text('Tags to import: ${preview.tags.length}'),
                    ],
                  ],
                ],
              ),
            ),
          ),
          if (preview.isValid) ...[
            if (preview.schema == JsonSchemaService.syllabusSchema) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<SyllabusImportMode>(
                initialValue: _importMode,
                decoration: const InputDecoration(labelText: 'Import Mode'),
                items: SyllabusImportMode.values
                    .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                    .toList(),
                onChanged: (v) => setState(() => _importMode = v ?? _importMode),
              ),
              if (_importMode == SyllabusImportMode.addUnderParent ||
                  _importMode == SyllabusImportMode.replaceSubtree) ...[
                const SizedBox(height: 10),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  leading: const Icon(Icons.account_tree_outlined),
                  title: Text(parentNode?.title ?? 'Root (Top-level course)'),
                  subtitle: Text(_importMode == SyllabusImportMode.replaceSubtree
                      ? 'Required: children of this node will be replaced'
                      : 'Optional target parent'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final (picked, id) = await showSearchableNodePicker(
                      context: context,
                      title: 'Choose Parent Node',
                      currentNodeId: _targetParentId,
                      allowRootNone: _importMode == SyllabusImportMode.addUnderParent,
                    );
                    if (picked) setState(() => _targetParentId = id);
                  },
                ),
              ],
              if (_importMode == SyllabusImportMode.replaceSubtree ||
                  _importMode == SyllabusImportMode.replaceEntireSyllabus)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Move old items to Recycle Bin'),
                  subtitle: const Text('Off = permanent deletion'),
                  value: _moveOldToTrash,
                  onChanged: (v) => setState(() => _moveOldToTrash = v),
                ),
              if (_importMode == SyllabusImportMode.replaceEntireSyllabus) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Unlink questions from old syllabus'),
                  value: _unlinkQuestionsOnClear,
                  onChanged: (v) => setState(() => _unlinkQuestionsOnClear = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Also clear all PYQs'),
                  value: _clearQuestionsOnClear,
                  onChanged: (v) => setState(() => _clearQuestionsOnClear = v),
                ),
              ],
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.download_done_rounded),
              label: Text(_busy ? 'Importing...' : 'Commit Import'),
              onPressed: _busy ? null : _commitImport,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildConverterTab() {
    final conv = _convertedJson;
    final preview = conv != null ? JsonSchemaService.validateJson(conv) : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'markdown', label: Text('Markdown / Bullets')),
            ButtonSegment(value: 'legacy', label: Text('Legacy Flat JSON')),
          ],
          selected: {_convMode},
          onSelectionChanged: (s) => setState(() {
            _convMode = s.first;
            _convertedJson = null;
          }),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.upload_file_outlined, size: 18),
          label: const Text('Load .md / .txt / .json file'),
          onPressed: _pickConverterFile,
        ),
        const SizedBox(height: 10),
        if (_convMode == 'markdown') ...[
          TextField(
            controller: _autoTagCtrl,
            decoration: const InputDecoration(
              labelText: 'Auto-assign tags (optional, comma-separated)',
              hintText: 'e.g. Anatomy, High-yield',
            ),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _convInputCtrl,
          maxLines: 7,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: InputDecoration(
            labelText: _convMode == 'markdown' ? 'Paste Markdown / Bullet Outline' : 'Paste Legacy MASTER_SYLLABUS.json',
            hintText: _convMode == 'markdown'
                ? '# Anatomy\n- Upper Limb\n  - Brachial plexus'
                : '{"nodes": [{"id": "...", "parent_id": null, "title": "..."}]}',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.transform_rounded, size: 18),
          label: const Text('Convert to finx.syllabus.v1'),
          onPressed: _runConversion,
        ),
        if (conv != null && preview != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preview.isValid
                        ? 'Converted: ${preview.totalNodes} nodes ready'
                        : 'Conversion produced errors: ${preview.errors.length}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (preview.isValid)
                    Text(
                      preview.nodeCountsByType.entries.map((e) => '${e.key}: ${e.value}').join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.save_alt_rounded, size: 18),
                          label: const Text('Save .json'),
                          onPressed: () => _shareJsonFile('finx_converted_syllabus.json', conv),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                          label: const Text('Load in Import'),
                          onPressed: () {
                            _importCtrl.text = conv;
                            _validateImport();
                            _tabs.animateTo(0);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExportTab() {
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.watch<PyqController>();

    Map<String, List<String>> nodeTagNames() => {
          for (final n in syllabus.nodes)
            n.id: syllabus.tagsFor('node', n.id).map((t) => t.name).toList(),
        };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        Text('Export Live Data (.json)', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_tree_outlined),
                title: const Text('Export Full Syllabus'),
                subtitle: Text('${syllabus.nodes.length} nodes · finx.syllabus.v1'),
                onTap: () => _shareJsonFile(
                  'finx_syllabus_export.json',
                  JsonSchemaService.exportSyllabusToJson(
                    allNodes: syllabus.nodes,
                    nodeTagNamesById: nodeTagNames(),
                    tags: syllabus.tags,
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.call_split_rounded),
                title: const Text('Export Single Subtree'),
                subtitle: const Text('Choose any subject, unit, or topic'),
                onTap: () async {
                  final (picked, id) = await showSearchableNodePicker(
                    context: context,
                    title: 'Select Branch to Export',
                    allowRootNone: false,
                  );
                  if (!picked || id == null || !mounted) return;
                  final subtreeIds = <String>{};
                  void collect(String nid) {
                    if (!subtreeIds.add(nid)) return;
                    for (final c in syllabus.childrenOf(nid)) {
                      collect(c.id);
                    }
                  }
                  collect(id);
                  await _shareJsonFile(
                    'finx_subtree_export.json',
                    JsonSchemaService.exportSyllabusToJson(
                      allNodes: syllabus.nodes,
                      rootNodeId: id,
                      selectedNodeIds: subtreeIds,
                      nodeTagNamesById: nodeTagNames(),
                      tags: syllabus.tags,
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.quiz_outlined),
                title: const Text('Export All PYQs'),
                subtitle: Text('${pyq.questions.length} questions · finx.pyq.v1'),
                onTap: () {
                  final titles = {for (final n in syllabus.nodes) n.id: n.title};
                  final qTags = {
                    for (final q in pyq.questions)
                      q.id: syllabus.tagsFor('question', q.id).map((t) => t.name).toList(),
                  };
                  _shareJsonFile(
                    'finx_pyq_export.json',
                    JsonSchemaService.exportPyqToJson(
                      questions: pyq.questions,
                      nodeTitlesById: titles,
                      questionTagNamesById: qTags,
                      tags: syllabus.tags,
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.label_outline_rounded),
                title: const Text('Export Tags'),
                subtitle: Text('${syllabus.tags.length} tags · finx.tags.v1'),
                onTap: () => _shareJsonFile(
                  'finx_tags_export.json',
                  JsonSchemaService.exportTagsToJson(syllabus.tags),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('Blank Templates & Spec', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Download Blank Syllabus Template'),
                onTap: () => _shareJsonFile('template_syllabus_v1.json', JsonSchemaService.blankSyllabusTemplate()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Download Blank PYQ Template'),
                onTap: () => _shareJsonFile('template_pyq_v1.json', JsonSchemaService.blankPyqTemplate()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy Syllabus Schema Spec'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: JsonSchemaService.blankSyllabusTemplate()));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Schema copied')));
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBulkDeleteTab() {
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.watch<PyqController>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_tree_outlined),
                title: const Text('Delete Selected Branch'),
                subtitle: const Text('Moves chosen subject/unit/topic & children to Recycle Bin'),
                onTap: () async {
                  final (picked, id) = await showSearchableNodePicker(
                    context: context,
                    title: 'Select Branch to Delete',
                    allowRootNone: false,
                  );
                  if (!picked || id == null || !mounted) return;
                  final ok = await _confirm('Move "${syllabus.byId(id)?.title}" and its children to Recycle Bin?');
                  if (ok) await syllabus.softDeleteNode(id);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.subdirectory_arrow_right_rounded),
                title: const Text('Delete All Children of a Node'),
                subtitle: const Text('Keeps parent node intact'),
                onTap: () async {
                  final (picked, id) = await showSearchableNodePicker(
                    context: context,
                    title: 'Select Parent Node',
                    allowRootNone: false,
                  );
                  if (!picked || id == null || !mounted) return;
                  final ok = await _confirm('Move all children of "${syllabus.byId(id)?.title}" to Recycle Bin?');
                  if (ok) {
                    final count = await syllabus.deleteChildrenOf(id, permanent: false);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Moved $count child item(s) to Recycle Bin')),
                      );
                    }
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.cleaning_services_outlined, color: Theme.of(context).colorScheme.primary),
                title: const Text('Delete All Unused Tags'),
                onTap: () async {
                  final count = await syllabus.deleteUnusedTags();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Deleted $count unused tag(s).')),
                    );
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.delete_sweep_outlined, color: Theme.of(context).colorScheme.error),
                title: Text('Clear Entire Syllabus', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                subtitle: const Text('Source archive stays intact for recovery'),
                onTap: () async {
                  final ok = await _confirm('Move all ${syllabus.nodes.length} syllabus item(s) to Recycle Bin?');
                  if (ok) {
                    final count = await syllabus.clearEntireSyllabus(permanent: false);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Moved $count syllabus item(s) to Recycle Bin')),
                      );
                    }
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: Theme.of(context).colorScheme.error),
                title: Text('Clear All PYQs', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                subtitle: Text('Moves ${pyq.questions.length} question(s) to Recycle Bin'),
                onTap: () async {
                  final ok = await _confirm('Move all ${pyq.questions.length} PYQ(s) to Recycle Bin?');
                  if (ok) {
                    final count = await pyq.clearAllQuestions(permanent: false);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Moved $count question(s) to Recycle Bin')),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<bool> _confirm(String msg) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm'),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Proceed')),
        ],
      ),
    );
    return res == true;
  }
}
