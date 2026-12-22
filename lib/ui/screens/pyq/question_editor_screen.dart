import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/question_item.dart';
import '../../../data/services/notification_service.dart';
import '../../../state/pyq_controller.dart';
import '../../../state/syllabus_controller.dart';
import '../../widgets/searchable_node_picker.dart';
import '../../widgets/tag_widgets.dart';

/// Full-height PYQ / Question editor supporting all fields, multi-topic linking,
/// tags, and offline scheduled revision notifications.
class QuestionEditorScreen extends StatefulWidget {
  final QuestionItem? existing;
  final String? initialNodeId;

  const QuestionEditorScreen({
    super.key,
    this.existing,
    this.initialNodeId,
  });

  @override
  State<QuestionEditorScreen> createState() => _QuestionEditorScreenState();
}

class _QuestionEditorScreenState extends State<QuestionEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _textCtrl;
  late final TextEditingController _programmeCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _sectionCtrl;
  late final TextEditingController _yearsCtrl;
  late final TextEditingController _marksCtrl;
  late final TextEditingController _directionCtrl;
  late final TextEditingController _evidenceCtrl;
  late final TextEditingController _answerCtrl;

  late String _collection;
  late String _format;
  late String? _priority;
  late bool _yearUncertain;
  late List<String> _linkedNodeIds;
  late Set<String> _selectedTagIds;
  DateTime? _nextRevisionAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _textCtrl = TextEditingController(text: e?.questionText ?? '');
    _programmeCtrl = TextEditingController(text: e?.programme ?? '');
    _unitCtrl = TextEditingController(text: e?.systemOrUnit ?? '');
    _sectionCtrl = TextEditingController(text: e?.sectionHeading ?? '');
    _yearsCtrl = TextEditingController(text: e?.years.join(', ') ?? '');
    _marksCtrl = TextEditingController(text: e?.marks?.toString() ?? '');
    _directionCtrl = TextEditingController(text: e?.studyDirection ?? '');
    _evidenceCtrl = TextEditingController(text: e?.evidenceText ?? '');
    _answerCtrl = TextEditingController(text: e?.userAnswer ?? '');

    _collection = e?.collectionType ?? QuestionCollectionType.actualPyq.key;
    _format = e?.questionFormat ?? QuestionFormat.shortNote.key;
    _priority = e?.priority;
    _yearUncertain = e?.yearUncertain ?? false;
    _linkedNodeIds = e != null
        ? List<String>.from(e.linkedNodeIds)
        : (widget.initialNodeId != null ? [widget.initialNodeId!] : <String>[]);
    _nextRevisionAt = e?.nextRevisionAt != null ? DateTime.tryParse(e!.nextRevisionAt!)?.toLocal() : null;

    final syllabus = context.read<SyllabusController>();
    _selectedTagIds = e != null ? Set<String>.from(syllabus.tagIdsFor('question', e.id)) : <String>{};
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _programmeCtrl.dispose();
    _unitCtrl.dispose();
    _sectionCtrl.dispose();
    _yearsCtrl.dispose();
    _marksCtrl.dispose();
    _directionCtrl.dispose();
    _evidenceCtrl.dispose();
    _answerCtrl.dispose();
    super.dispose();
  }

  DateTime _presetAt(int daysAhead) {
    final base = DateTime.now().add(Duration(days: daysAhead));
    return DateTime(base.year, base.month, base.day, 9, 0);
  }

  Future<void> _pickCustomDateTime() async {
    final now = DateTime.now();
    final initial = _nextRevisionAt != null && _nextRevisionAt!.isAfter(now)
        ? _nextRevisionAt!
        : now.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _nextRevisionAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final pyq = context.read<PyqController>();
    final syllabus = context.read<SyllabusController>();
    final years = _yearsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final marksText = _marksCtrl.text.trim();
    final marks = marksText.isEmpty ? null : double.tryParse(marksText);
    final revIso = _nextRevisionAt?.toUtc().toIso8601String();

    String? blankToNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

    try {
      QuestionItem saved;
      if (widget.existing == null) {
        saved = await pyq.createQuestion(
          collectionType: _collection,
          questionFormat: _format,
          questionText: _textCtrl.text.trim(),
          programme: blankToNull(_programmeCtrl),
          systemOrUnit: blankToNull(_unitCtrl),
          sectionHeading: blankToNull(_sectionCtrl),
          evidenceText: blankToNull(_evidenceCtrl),
          years: years,
          yearUncertain: _yearUncertain,
          marks: marks, // null if blank — never fabricated
          priority: _priority,
          studyDirection: blankToNull(_directionCtrl),
          userAnswer: blankToNull(_answerCtrl),
          nextRevisionAt: revIso,
          linkedNodeIds: _linkedNodeIds,
        );
      } else {
        final updated = widget.existing!.copyWith(
          collectionType: _collection,
          questionFormat: _format,
          questionText: _textCtrl.text.trim(),
          programme: blankToNull(_programmeCtrl),
          clearProgramme: blankToNull(_programmeCtrl) == null,
          systemOrUnit: blankToNull(_unitCtrl),
          clearSystemOrUnit: blankToNull(_unitCtrl) == null,
          sectionHeading: blankToNull(_sectionCtrl),
          clearSectionHeading: blankToNull(_sectionCtrl) == null,
          evidenceText: blankToNull(_evidenceCtrl),
          clearEvidenceText: blankToNull(_evidenceCtrl) == null,
          years: years,
          yearUncertain: _yearUncertain,
          marks: marks,
          clearMarks: marks == null,
          priority: _priority,
          clearPriority: _priority == null,
          studyDirection: blankToNull(_directionCtrl),
          clearStudyDirection: blankToNull(_directionCtrl) == null,
          userAnswer: blankToNull(_answerCtrl),
          clearUserAnswer: blankToNull(_answerCtrl) == null,
          nextRevisionAt: revIso,
          clearNextRevisionAt: revIso == null,
          linkedNodeIds: _linkedNodeIds,
        );
        await pyq.updateQuestion(updated);
        saved = updated;
      }

      // Sync tag attachments
      final prevTagIds = syllabus.tagIdsFor('question', saved.id).toSet();
      for (final tid in _selectedTagIds) {
        if (!prevTagIds.contains(tid)) {
          await syllabus.toggleEntityTag(tid, 'question', saved.id, attach: true);
        }
      }
      for (final tid in prevTagIds) {
        if (!_selectedTagIds.contains(tid)) {
          await syllabus.toggleEntityTag(tid, 'question', saved.id, attach: false);
        }
      }

      // Schedule / cancel offline notification
      final notifId = NotificationService.stableIdForEntity(saved.id);
      if (_nextRevisionAt != null && _nextRevisionAt!.isAfter(DateTime.now())) {
        await NotificationService.instance.scheduleRevisionNotification(
          id: notifId,
          title: 'PYQ Revision Due',
          body: saved.questionText.length > 90
              ? '${saved.questionText.substring(0, 90)}…'
              : saved.questionText,
          scheduledAt: _nextRevisionAt!,
        );
      } else {
        await NotificationService.instance.cancelRevisionNotification(notifId);
      }

      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final syllabus = context.watch<SyllabusController>();
    final pyq = context.read<PyqController>();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add Question' : 'Edit Question'),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: 'Move to Recycle Bin',
              icon: Icon(Icons.delete_outline_rounded, color: Theme.of(context).colorScheme.error),
              onPressed: () async {
                await NotificationService.instance.cancelRevisionNotification(
                  NotificationService.stableIdForEntity(widget.existing!.id),
                );
                await pyq.softDelete(widget.existing!.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '...' : 'Save'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
          children: [
            TextFormField(
              controller: _textCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Question / Pattern *',
                alignLabelWithHint: true,
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Question text is required' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _collection,
                    decoration: const InputDecoration(labelText: 'Collection'),
                    items: QuestionCollectionType.values
                        .map((c) => DropdownMenuItem(value: c.key, child: Text(c.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _collection = v ?? _collection),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _format,
                    decoration: const InputDecoration(labelText: 'Format'),
                    items: QuestionFormat.values
                        .map((f) => DropdownMenuItem(value: f.key, child: Text(f.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _format = v ?? _format),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: _priority,
                    decoration: const InputDecoration(labelText: 'Priority'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('None')),
                      ...AppConstants.priorities.map((p) => DropdownMenuItem<String?>(value: p, child: Text(p))),
                    ],
                    onChanged: (v) => setState(() => _priority = v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _marksCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Marks (blank = unknown)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _yearsCtrl,
                    decoration: const InputDecoration(labelText: 'Years (e.g. 2076, 2079)'),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Uncertain'),
                  selected: _yearUncertain,
                  onSelected: (v) => setState(() => _yearUncertain = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _programmeCtrl,
                    decoration: const InputDecoration(labelText: 'Programme'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _unitCtrl,
                    decoration: const InputDecoration(labelText: 'System / Unit'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _sectionCtrl,
              decoration: const InputDecoration(labelText: 'Section heading (optional)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _directionCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Study direction (optional)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _evidenceCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Source evidence (optional)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _answerCtrl,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Your personal answer / outline',
                hintText: 'FINX never generates answers — write yours here.',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 18),

            // Multi-topic linker
            Row(
              children: [
                Text('Linked Topics (${_linkedNodeIds.length})', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.add_link_rounded, size: 18),
                  label: const Text('Select'),
                  onPressed: () async {
                    final picked = await showMultiNodePicker(
                      context: context,
                      title: 'Link Topics',
                      initialNodeIds: _linkedNodeIds,
                    );
                    if (picked != null) setState(() => _linkedNodeIds = picked);
                  },
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (_linkedNodeIds.isEmpty)
                  Text('Not linked to any syllabus topic yet', style: Theme.of(context).textTheme.bodySmall)
                else
                  for (final nid in _linkedNodeIds)
                    InputChip(
                      label: Text(syllabus.byId(nid)?.title ?? nid, overflow: TextOverflow.ellipsis),
                      onDeleted: () => setState(() => _linkedNodeIds.remove(nid)),
                    ),
              ],
            ),
            const SizedBox(height: 16),

            // Tags
            Row(
              children: [
                Text('Tags', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.label_outline_rounded, size: 16),
                  label: const Text('Manage'),
                  onPressed: () async {
                    final picked = await showMultiTagSelectSheet(
                      context: context,
                      initialSelectedIds: _selectedTagIds,
                      title: 'Question Tags',
                    );
                    if (picked != null) setState(() => _selectedTagIds = picked);
                  },
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (_selectedTagIds.isEmpty)
                  Text('No tags selected', style: Theme.of(context).textTheme.bodySmall)
                else
                  for (final tid in _selectedTagIds)
                    if (syllabus.tagById(tid) != null)
                      TagBadge(
                        tag: syllabus.tagById(tid)!,
                        compact: true,
                        onDeleted: () => setState(() => _selectedTagIds.remove(tid)),
                      ),
              ],
            ),
            const SizedBox(height: 18),

            // Revision Reminder
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.notifications_active_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text('Revision Reminder', style: Theme.of(context).textTheme.titleSmall),
                        const Spacer(),
                        if (_nextRevisionAt != null)
                          TextButton(
                            onPressed: () => setState(() => _nextRevisionAt = null),
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                    Text(
                      _nextRevisionAt == null
                          ? 'No reminder scheduled'
                          : 'Scheduled: ${Formatters.dateTime(_nextRevisionAt!.toUtc().toIso8601String())}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('Tomorrow 9 AM'),
                          onPressed: () => setState(() => _nextRevisionAt = _presetAt(1)),
                        ),
                        ActionChip(
                          label: const Text('+3 days'),
                          onPressed: () => setState(() => _nextRevisionAt = _presetAt(3)),
                        ),
                        ActionChip(
                          label: const Text('+7 days'),
                          onPressed: () => setState(() => _nextRevisionAt = _presetAt(7)),
                        ),
                        ActionChip(
                          label: const Text('Custom...'),
                          onPressed: _pickCustomDateTime,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
