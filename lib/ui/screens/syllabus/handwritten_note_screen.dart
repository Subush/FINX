import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../data/models/study_note.dart';
import '../../../state/vault_controller.dart';

class _Stroke {
  final int colorValue;
  final double width;
  final List<Offset> points;

  _Stroke({required this.colorValue, required this.width, required this.points});

  Map<String, dynamic> toJson() => {
        'c': colorValue,
        'w': width,
        'p': points.map((e) => [double.parse(e.dx.toStringAsFixed(1)), double.parse(e.dy.toStringAsFixed(1))]).toList(),
      };

  factory _Stroke.fromJson(Map<String, dynamic> map) => _Stroke(
        colorValue: (map['c'] as num).toInt(),
        width: (map['w'] as num).toDouble(),
        points: (map['p'] as List<dynamic>)
            .map((e) => Offset((e[0] as num).toDouble(), (e[1] as num).toDouble()))
            .toList(),
      );
}

/// Offline handwritten note / sketch canvas stored directly as compact JSON strokes in SQLite.
class HandwrittenNoteScreen extends StatefulWidget {
  final String? nodeId;
  final StudyNote? existing;

  const HandwrittenNoteScreen({super.key, this.nodeId, this.existing});

  @override
  State<HandwrittenNoteScreen> createState() => _HandwrittenNoteScreenState();
}

class _HandwrittenNoteScreenState extends State<HandwrittenNoteScreen> {
  final _titleCtrl = TextEditingController();
  final List<_Stroke> _strokes = [];
  Color _penColor = const Color(0xFFF2F4F7);
  double _penWidth = 2.6;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl.text = widget.existing?.title ?? 'Handwritten note';
    if (widget.existing?.strokesJson != null && widget.existing!.strokesJson!.isNotEmpty) {
      try {
        final raw = jsonDecode(widget.existing!.strokesJson!) as List<dynamic>;
        _strokes.addAll(raw.map((e) => _Stroke.fromJson(Map<String, dynamic>.from(e as Map))));
      } catch (_) {}
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Theme.of(context).brightness == Brightness.light && widget.existing == null) {
        setState(() => _penColor = const Color(0xFF101828));
      }
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final vault = context.read<VaultController>();
    final strokesJson = jsonEncode(_strokes.map((s) => s.toJson()).toList());
    final title = _titleCtrl.text.trim().isEmpty ? 'Handwritten note' : _titleCtrl.text.trim();

    if (widget.existing == null) {
      await vault.createNote(
        nodeId: widget.nodeId,
        title: title,
        noteType: 'handwritten',
        strokesJson: strokesJson,
      );
    } else {
      await vault.updateNote(widget.existing!.copyWith(
        title: title,
        strokesJson: strokesJson,
      ));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = [
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF2F4F7) : const Color(0xFF101828),
      const Color(0xFF64A6AB),
      const Color(0xFFD6A25E),
      const Color(0xFFD47676),
    ];

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            hintText: 'Title',
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Undo stroke',
            icon: const Icon(Icons.undo_rounded),
            onPressed: _strokes.isEmpty ? null : () => setState(() => _strokes.removeLast()),
          ),
          IconButton(
            tooltip: 'Clear canvas',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _strokes.isEmpty ? null : () => setState(() => _strokes.clear()),
          ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '...' : 'Save'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: GestureDetector(
                  onPanStart: (details) {
                    setState(() {
                      _strokes.add(_Stroke(
                        colorValue: _penColor.toARGB32(),
                        width: _penWidth,
                        points: [details.localPosition],
                      ));
                    });
                  },
                  onPanUpdate: (details) {
                    setState(() {
                      _strokes.last.points.add(details.localPosition);
                    });
                  },
                  child: CustomPaint(
                    painter: _CanvasPainter(_strokes),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  for (final c in palette)
                    GestureDetector(
                      onTap: () => setState(() => _penColor = c),
                      child: Container(
                        width: 28,
                        height: 28,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _penColor.toARGB32() == c.toARGB32()
                                ? scheme.primary
                                : scheme.outlineVariant,
                            width: _penColor.toARGB32() == c.toARGB32() ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  SizedBox(
                    width: 120,
                    child: Slider(
                      min: 1.5,
                      max: 7.0,
                      value: _penWidth,
                      onChanged: (v) => setState(() => _penWidth = v),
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
}

class _CanvasPainter extends CustomPainter {
  final List<_Stroke> strokes;
  _CanvasPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = Color(s.colorValue)
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(s.points.first, s.width / 2, paint..style = PaintingStyle.fill);
      } else {
        final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
        for (var i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx, s.points[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}
