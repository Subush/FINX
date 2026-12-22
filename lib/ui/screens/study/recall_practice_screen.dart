import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/question_item.dart';
import '../../../state/pyq_controller.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/priority_badge.dart';

/// Question-only active recall practice screen. Never generates or injects AI answers.
class RecallPracticeScreen extends StatefulWidget {
  const RecallPracticeScreen({super.key});

  @override
  State<RecallPracticeScreen> createState() => _RecallPracticeScreenState();
}

class _RecallPracticeScreenState extends State<RecallPracticeScreen> {
  String _selectedFormat = 'all';
  String _selectedPriority = 'all';
  List<QuestionItem> _deck = [];
  int _index = 0;
  bool _showMyAnswer = false;
  bool _started = false;

  void _buildDeck(List<QuestionItem> all) {
    final list = all.where((q) {
      if (_selectedFormat != 'all' && q.questionFormat != _selectedFormat) return false;
      if (_selectedPriority != 'all' && q.priority != _selectedPriority) return false;
      return true;
    }).toList();
    list.shuffle(Random());
    setState(() {
      _deck = list;
      _index = 0;
      _showMyAnswer = false;
      _started = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pyq = context.watch<PyqController>();
    final brightness = Theme.of(context).brightness;

    if (!_started) {
      return Scaffold(
        appBar: AppBar(title: const Text('Recall Practice')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Question-only session', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      'Prompts appear without prewritten explanations. Reveal only your own saved answer if you wrote one, then update your status.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedFormat,
                      decoration: const InputDecoration(labelText: 'Question format'),
                      items: [
                        const DropdownMenuItem(value: 'all', child: Text('All formats')),
                        ...QuestionFormat.values.map(
                          (f) => DropdownMenuItem(value: f.key, child: Text(f.label)),
                        ),
                      ],
                      onChanged: (v) => setState(() => _selectedFormat = v ?? 'all'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedPriority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: [
                        const DropdownMenuItem(value: 'all', child: Text('All priorities')),
                        ...AppConstants.priorities.map(
                          (p) => DropdownMenuItem(value: p, child: Text('Priority $p')),
                        ),
                      ],
                      onChanged: (v) => setState(() => _selectedPriority = v ?? 'all'),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _buildDeck(pyq.questions),
                        child: const Text('Start Recall Session'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_deck.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Recall Practice')),
        body: EmptyState(
          icon: Icons.filter_alt_off_outlined,
          title: 'No matching questions',
          subtitle: 'Adjust filters or add questions of this format in PYQ & Questions.',
          action: OutlinedButton(
            onPressed: () => setState(() => _started = false),
            child: const Text('Change filters'),
          ),
        ),
      );
    }

    if (_index >= _deck.length) {
      return Scaffold(
        appBar: AppBar(title: const Text('Recall Complete')),
        body: EmptyState(
          icon: Icons.check_circle_outline_rounded,
          title: 'Session complete',
          subtitle: 'You reviewed ${_deck.length} question${_deck.length == 1 ? '' : 's'}.',
          action: FilledButton(
            onPressed: () => setState(() => _started = false),
            child: const Text('New Session'),
          ),
        ),
      );
    }

    final q = _deck[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text('${_index + 1} / ${_deck.length}'),
        actions: [
          TextButton(
            onPressed: () => setState(() => _started = false),
            child: const Text('End'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (q.priority != null) ...[
                              PriorityBadge(priority: q.priority),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              QuestionFormat.fromKey(q.questionFormat).label,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const Spacer(),
                            if (q.years.isNotEmpty)
                              Text(q.years.join(', '), style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          q.questionText,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(height: 1.35),
                        ),
                        if (_showMyAnswer) ...[
                          const SizedBox(height: 20),
                          const Divider(),
                          const SizedBox(height: 14),
                          Text('Your saved answer', style: Theme.of(context).textTheme.labelMedium),
                          const SizedBox(height: 6),
                          Text(
                            (q.userAnswer != null && q.userAnswer!.isNotEmpty)
                                ? q.userAnswer!
                                : 'No personal answer saved yet.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (!_showMyAnswer)
              OutlinedButton(
                onPressed: () => setState(() => _showMyAnswer = true),
                child: const Text('Show My Saved Answer'),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final s in [
                  QuestionStatus.needsImprovement,
                  QuestionStatus.attempted,
                  QuestionStatus.revised,
                  QuestionStatus.completed,
                ])
                  ActionChip(
                    label: Text(
                      s.label,
                      style: TextStyle(
                        color: AppColors.questionStatusColor(s.key, brightness),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () async {
                      await pyq.updateStatus(q.id, s.key);
                      setState(() {
                        _index += 1;
                        _showMyAnswer = false;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}
