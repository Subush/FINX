import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../models/hierarchy_node.dart';
import '../models/question_item.dart';
import '../models/tag_item.dart';

enum SyllabusImportMode {
  addUnderParent('add_under_parent', 'Add under selected parent'),
  mergeUpdate('merge_update', 'Merge / Update by ID (preserves progress & notes)'),
  replaceSubtree('replace_subtree', 'Replace children of selected node'),
  replaceEntireSyllabus('replace_entire_syllabus', 'Replace entire syllabus');

  const SyllabusImportMode(this.key, this.label);
  final String key;
  final String label;
}

class ParsedTagDef {
  final String name;
  final String colorHex;
  const ParsedTagDef({required this.name, required this.colorHex});
}

class ParsedSyllabusNode {
  final String? id;
  final String? parentId; // only for flat mode / legacy
  final String nodeType;
  final String title;
  final String? description;
  final String? priority;
  final int orderIndex;
  final List<String> tags;
  final List<String> checklists;
  final List<String> flags;
  final Map<String, dynamic> meta;
  final List<ParsedSyllabusNode> children;

  const ParsedSyllabusNode({
    this.id,
    this.parentId,
    required this.nodeType,
    required this.title,
    this.description,
    this.priority,
    this.orderIndex = 0,
    this.tags = const [],
    this.checklists = const [],
    this.flags = const [],
    this.meta = const {},
    this.children = const [],
  });

  int get totalCount => 1 + children.fold<int>(0, (s, c) => s + c.totalCount);

  void collectTypeCounts(Map<String, int> out) {
    out[nodeType] = (out[nodeType] ?? 0) + 1;
    for (final c in children) {
      c.collectTypeCounts(out);
    }
  }
}

class ParsedQuestionDef {
  final String? id;
  final String collectionType;
  final String questionFormat;
  final String? programme;
  final String? systemOrUnit;
  final String? sectionHeading;
  final String questionText;
  final String? evidenceText;
  final List<String> years;
  final bool yearUncertain;
  final double? marks; // never fabricated
  final String? priority;
  final String? studyDirection;
  final List<String> tags;
  final List<String> linkedNodeIds;
  final List<String> linkedNodeTitles;
  final List<String> flags;

  const ParsedQuestionDef({
    this.id,
    required this.collectionType,
    required this.questionFormat,
    this.programme,
    this.systemOrUnit,
    this.sectionHeading,
    required this.questionText,
    this.evidenceText,
    this.years = const [],
    this.yearUncertain = false,
    this.marks,
    this.priority,
    this.studyDirection,
    this.tags = const [],
    this.linkedNodeIds = const [],
    this.linkedNodeTitles = const [],
    this.flags = const [],
  });
}

class ImportValidationResult {
  final String? schema; // finx.syllabus.v1 | finx.pyq.v1 | finx.tags.v1
  final List<String> errors;
  final List<String> warnings;
  final List<ParsedTagDef> tags;
  final List<ParsedSyllabusNode> syllabusRoots;
  final List<ParsedQuestionDef> questions;

  const ImportValidationResult({
    this.schema,
    this.errors = const [],
    this.warnings = const [],
    this.tags = const [],
    this.syllabusRoots = const [],
    this.questions = const [],
  });

  bool get isValid => errors.isEmpty && schema != null;

  int get totalNodes => syllabusRoots.fold<int>(0, (s, n) => s + n.totalCount);

  Map<String, int> get nodeCountsByType {
    final map = <String, int>{};
    for (final n in syllabusRoots) {
      n.collectTypeCounts(map);
    }
    return map;
  }
}

class ImportSummary {
  final int nodesCreated;
  final int nodesUpdated;
  final int nodesRemoved;
  final int questionsCreated;
  final int questionsUpdated;
  final int tagsCreated;
  final int matchedLinks;
  final int unmatchedLinks;

  const ImportSummary({
    this.nodesCreated = 0,
    this.nodesUpdated = 0,
    this.nodesRemoved = 0,
    this.questionsCreated = 0,
    this.questionsUpdated = 0,
    this.tagsCreated = 0,
    this.matchedLinks = 0,
    this.unmatchedLinks = 0,
  });
}

/// Strict versioned JSON validator, parser, converter, exporter, and importer for FINX v3.0.
class JsonSchemaService {
  static const String syllabusSchema = 'finx.syllabus.v1';
  static const String pyqSchema = 'finx.pyq.v1';
  static const String tagsSchema = 'finx.tags.v1';

  static final RegExp _hexColorRe = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
  static const Set<String> _validPriorities = {'A+', 'A', 'B', 'C'};
  static final Set<String> _validCollections = QuestionCollectionType.values.map((e) => e.key).toSet();
  static final Set<String> _validFormats = QuestionFormat.values.map((e) => e.key).toSet();

  // ---- Blank Structural Templates (zero fake answers or progress) ----

  static String blankSyllabusTemplate() => const JsonEncoder.withIndent('  ').convert({
        'schema': syllabusSchema,
        'mode': 'tree',
        'tags': [
          {'name': 'High-yield', 'color_hex': '#D47676'},
        ],
        'nodes': [
          {
            'id': 'optional_stable_id',
            'node_type': 'subject',
            'title': 'Subject Title',
            'description': null,
            'priority': 'A+',
            'order_index': 0,
            'tags': ['High-yield'],
            'checklists': ['Read chapter', 'Draw diagram'],
            'flags': [],
            'meta': {'source_book': null, 'source_page': null},
            'children': [
              {
                'node_type': 'topic',
                'title': 'Topic Title',
                'children': [
                  {
                    'node_type': 'subtopic',
                    'title': 'Exact objective text',
                    'tags': ['High-yield'],
                  },
                ],
              },
            ],
          },
        ],
      });

  static String blankPyqTemplate() => const JsonEncoder.withIndent('  ').convert({
        'schema': pyqSchema,
        'tags': [],
        'questions': [
          {
            'id': 'optional_stable_id',
            'collection_type': 'actual_pyq',
            'question_format': 'short_note',
            'programme': 'IBMS',
            'system_or_unit': 'General Pathology',
            'section_heading': null,
            'question_text': 'Question prompt here',
            'evidence_text': null,
            'years': ['2079'],
            'year_uncertain': false,
            'marks': null,
            'priority': 'A',
            'study_direction': null,
            'tags': [],
            'linked_node_ids': [],
            'linked_node_titles': ['Topic Title'],
            'flags': [],
          },
        ],
      });

  static String blankTagsTemplate() => const JsonEncoder.withIndent('  ').convert({
        'schema': tagsSchema,
        'tags': [
          {'name': 'High-yield', 'color_hex': '#D47676'},
          {'name': 'Diagram', 'color_hex': '#64A6AB'},
        ],
      });

  // ---- Strict Parser & Validator ----

  static ImportValidationResult validateJson(String rawJson) {
    final errors = <String>[];
    final warnings = <String>[];

    Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (e) {
      return ImportValidationResult(errors: ['Invalid JSON syntax: $e']);
    }

    if (decoded is! Map<String, dynamic>) {
      return const ImportValidationResult(errors: ['Root must be a JSON object { ... }.']);
    }

    final schema = decoded['schema'];
    if (schema is! String || schema.isEmpty) {
      return const ImportValidationResult(
        errors: ['schema: required string ("finx.syllabus.v1", "finx.pyq.v1", or "finx.tags.v1").'],
      );
    }

    final tags = _parseTags(decoded['tags'], 'tags', errors);

    switch (schema) {
      case syllabusSchema:
        final roots = _parseSyllabus(decoded, errors, warnings);
        return ImportValidationResult(
          schema: schema,
          errors: errors,
          warnings: warnings,
          tags: tags,
          syllabusRoots: roots,
        );
      case pyqSchema:
        final questions = _parseQuestions(decoded['questions'], errors);
        return ImportValidationResult(
          schema: schema,
          errors: errors,
          warnings: warnings,
          tags: tags,
          questions: questions,
        );
      case tagsSchema:
        if (decoded['tags'] is! List) {
          errors.add('tags: required array of { "name", "color_hex" }.');
        }
        return ImportValidationResult(
          schema: schema,
          errors: errors,
          warnings: warnings,
          tags: tags,
        );
      default:
        return ImportValidationResult(
          errors: ['schema: unsupported value "$schema". Expected finx.syllabus.v1, finx.pyq.v1, or finx.tags.v1.'],
        );
    }
  }

  static List<ParsedTagDef> _parseTags(Object? raw, String path, List<String> errors) {
    if (raw == null) return const [];
    if (raw is! List) {
      errors.add('$path: must be an array.');
      return const [];
    }
    final result = <ParsedTagDef>[];
    final seenNames = <String>{};
    for (var i = 0; i < raw.length; i++) {
      final entry = raw[i];
      final itemPath = '$path[$i]';
      if (entry is! Map) {
        errors.add('$itemPath: must be an object.');
        continue;
      }
      final name = entry['name'];
      if (name is! String || name.trim().isEmpty) {
        errors.add('$itemPath.name: required non-empty string.');
        continue;
      }
      final lower = name.trim().toLowerCase();
      if (!seenNames.add(lower)) {
        errors.add('$itemPath.name: duplicate tag "${name.trim()}".');
        continue;
      }
      final colorRaw = entry['color_hex'];
      String colorHex = '#64A6AB';
      if (colorRaw != null) {
        if (colorRaw is! String || !_hexColorRe.hasMatch(colorRaw.trim())) {
          errors.add('$itemPath.color_hex: must be valid hex color (e.g. #D47676).');
          continue;
        }
        colorHex = colorRaw.trim().toUpperCase();
      }
      result.add(ParsedTagDef(name: name.trim(), colorHex: colorHex));
    }
    return result;
  }

  static List<ParsedSyllabusNode> _parseSyllabus(
    Map<String, dynamic> root,
    List<String> errors,
    List<String> warnings,
  ) {
    final mode = (root['mode'] ?? 'tree').toString();
    if (mode != 'tree' && mode != 'flat') {
      errors.add('mode: must be "tree" or "flat".');
      return const [];
    }
    final rawNodes = root['nodes'];
    if (rawNodes is! List) {
      errors.add('nodes: required array.');
      return const [];
    }
    final seenIds = <String>{};
    if (mode == 'tree') {
      final roots = <ParsedSyllabusNode>[];
      for (var i = 0; i < rawNodes.length; i++) {
        final node = _parseTreeNode(rawNodes[i], 'nodes[$i]', i, seenIds, errors);
        if (node != null) roots.add(node);
      }
      return roots;
    } else {
      // Flat mode: validate each node and check circular parent chains.
      final flat = <ParsedSyllabusNode>[];
      for (var i = 0; i < rawNodes.length; i++) {
        final node = _parseTreeNode(rawNodes[i], 'nodes[$i]', i, seenIds, errors, isFlat: true);
        if (node != null) flat.add(node);
      }
      final byId = {for (final n in flat) if (n.id != null) n.id!: n};
      // Check cycles
      for (final n in flat) {
        if (n.id == null) continue;
        final visited = <String>{n.id!};
        var cur = n.parentId;
        while (cur != null && byId.containsKey(cur)) {
          if (!visited.add(cur)) {
            errors.add('nodes: circular parent reference detected involving id "$cur".');
            break;
          }
          cur = byId[cur]!.parentId;
        }
      }
      if (errors.isNotEmpty) return const [];
      // Build tree from flat list
      final childMap = <String, List<ParsedSyllabusNode>>{};
      final top = <ParsedSyllabusNode>[];
      for (final n in flat) {
        if (n.parentId != null && byId.containsKey(n.parentId!)) {
          childMap.putIfAbsent(n.parentId!, () => []).add(n);
        } else {
          top.add(n);
        }
      }
      ParsedSyllabusNode attach(ParsedSyllabusNode n) {
        final kids = (childMap[n.id] ?? const []).map(attach).toList();
        return ParsedSyllabusNode(
          id: n.id,
          parentId: n.parentId,
          nodeType: n.nodeType,
          title: n.title,
          description: n.description,
          priority: n.priority,
          orderIndex: n.orderIndex,
          tags: n.tags,
          checklists: n.checklists,
          flags: n.flags,
          meta: n.meta,
          children: kids,
        );
      }
      return top.map(attach).toList();
    }
  }

  static ParsedSyllabusNode? _parseTreeNode(
    Object? raw,
    String path,
    int defaultOrder,
    Set<String> seenIds,
    List<String> errors, {
    bool isFlat = false,
  }) {
    if (raw is! Map) {
      errors.add('$path: must be an object.');
      return null;
    }

    String? id;
    if (raw['id'] != null) {
      if (raw['id'] is! String || (raw['id'] as String).trim().isEmpty) {
        errors.add('$path.id: must be a non-empty string or null.');
      } else {
        id = (raw['id'] as String).trim();
        if (!seenIds.add(id)) {
          errors.add('$path.id: duplicate ID "$id".');
        }
      }
    }

    final titleRaw = raw['title'];
    if (titleRaw is! String || titleRaw.trim().isEmpty) {
      errors.add('$path.title: required non-empty string.');
    }

    final typeRaw = raw['node_type'];
    String nodeType = 'topic';
    if (typeRaw != null) {
      if (typeRaw is! String || typeRaw.trim().isEmpty) {
        errors.add('$path.node_type: must be a non-empty string.');
      } else {
        nodeType = typeRaw.trim().toLowerCase();
      }
    }

    String? priority;
    if (raw['priority'] != null) {
      final pStr = raw['priority'].toString().trim();
      if (!_validPriorities.contains(pStr)) {
        errors.add('$path.priority: must be A+, A, B, C, or null.');
      } else {
        priority = pStr;
      }
    }

    final orderRaw = raw['order_index'];
    int orderIndex = defaultOrder;
    if (orderRaw != null) {
      if (orderRaw is int) {
        orderIndex = orderRaw;
      } else {
        errors.add('$path.order_index: must be an integer.');
      }
    }

    final descRaw = raw['description'];
    String? desc;
    if (descRaw != null) {
      if (descRaw is! String) {
        errors.add('$path.description: must be a string or null.');
      } else {
        desc = descRaw.trim().isEmpty ? null : descRaw.trim();
      }
    }

    final tags = _parseStringArray(raw['tags'], '$path.tags', errors);
    final checklists = _parseStringArray(raw['checklists'], '$path.checklists', errors);
    final flags = _parseStringArray(raw['flags'], '$path.flags', errors);

    final meta = <String, dynamic>{};
    if (raw['meta'] != null) {
      if (raw['meta'] is Map) {
        meta.addAll(Map<String, dynamic>.from(raw['meta'] as Map));
      } else {
        errors.add('$path.meta: must be an object.');
      }
    }

    final children = <ParsedSyllabusNode>[];
    if (!isFlat && raw['children'] != null) {
      if (raw['children'] is! List) {
        errors.add('$path.children: must be an array.');
      } else {
        final rawKids = raw['children'] as List;
        for (var i = 0; i < rawKids.length; i++) {
          final kid = _parseTreeNode(rawKids[i], '$path.children[$i]', i, seenIds, errors);
          if (kid != null) children.add(kid);
        }
      }
    }

    if (titleRaw is! String || titleRaw.trim().isEmpty) return null;

    return ParsedSyllabusNode(
      id: id,
      parentId: raw['parent_id']?.toString(),
      nodeType: nodeType,
      title: titleRaw.trim(),
      description: desc,
      priority: priority,
      orderIndex: orderIndex,
      tags: tags,
      checklists: checklists,
      flags: flags,
      meta: meta,
      children: children,
    );
  }

  static List<ParsedQuestionDef> _parseQuestions(Object? raw, List<String> errors) {
    if (raw is! List) {
      errors.add('questions: required array.');
      return const [];
    }
    final seenIds = <String>{};
    final result = <ParsedQuestionDef>[];
    for (var i = 0; i < raw.length; i++) {
      final entry = raw[i];
      final path = 'questions[$i]';
      if (entry is! Map) {
        errors.add('$path: must be an object.');
        continue;
      }

      String? id;
      if (entry['id'] != null) {
        if (entry['id'] is! String || (entry['id'] as String).trim().isEmpty) {
          errors.add('$path.id: must be a non-empty string or null.');
        } else {
          id = (entry['id'] as String).trim();
          if (!seenIds.add(id)) {
            errors.add('$path.id: duplicate ID "$id".');
          }
        }
      }

      final textRaw = entry['question_text'];
      if (textRaw is! String || textRaw.trim().isEmpty) {
        errors.add('$path.question_text: required non-empty string.');
        continue;
      }

      final col = (entry['collection_type'] ?? 'actual_pyq').toString().trim();
      if (!_validCollections.contains(col)) {
        errors.add('$path.collection_type: invalid value "$col".');
      }

      final fmt = (entry['question_format'] ?? 'short_note').toString().trim();
      if (!_validFormats.contains(fmt)) {
        errors.add('$path.question_format: invalid value "$fmt".');
      }

      String? priority;
      if (entry['priority'] != null) {
        final pStr = entry['priority'].toString().trim();
        if (!_validPriorities.contains(pStr)) {
          errors.add('$path.priority: must be A+, A, B, C, or null.');
        } else {
          priority = pStr;
        }
      }

      double? marks;
      if (entry['marks'] != null) {
        if (entry['marks'] is num) {
          final m = (entry['marks'] as num).toDouble();
          if (m < 0) errors.add('$path.marks: must be >= 0 or null.');
          marks = m;
        } else {
          errors.add('$path.marks: must be a number or null.');
        }
      }

      final years = _parseStringArray(entry['years'], '$path.years', errors);
      final tags = _parseStringArray(entry['tags'], '$path.tags', errors);
      final linkedIds = _parseStringArray(entry['linked_node_ids'], '$path.linked_node_ids', errors);
      final linkedTitles = _parseStringArray(entry['linked_node_titles'], '$path.linked_node_titles', errors);
      final flags = _parseStringArray(entry['flags'], '$path.flags', errors);

      result.add(ParsedQuestionDef(
        id: id,
        collectionType: _validCollections.contains(col) ? col : 'actual_pyq',
        questionFormat: _validFormats.contains(fmt) ? fmt : 'short_note',
        programme: entry['programme']?.toString(),
        systemOrUnit: entry['system_or_unit']?.toString(),
        sectionHeading: entry['section_heading']?.toString(),
        questionText: textRaw.trim(),
        evidenceText: entry['evidence_text']?.toString(),
        years: years,
        yearUncertain: entry['year_uncertain'] == true,
        marks: marks,
        priority: priority,
        studyDirection: entry['study_direction']?.toString(),
        tags: tags,
        linkedNodeIds: linkedIds,
        linkedNodeTitles: linkedTitles,
        flags: flags,
      ));
    }
    return result;
  }

  static List<String> _parseStringArray(Object? raw, String path, List<String> errors) {
    if (raw == null) return const [];
    if (raw is! List) {
      errors.add('$path: must be an array of strings.');
      return const [];
    }
    final out = <String>[];
    for (var i = 0; i < raw.length; i++) {
      final v = raw[i];
      if (v is! String) {
        errors.add('$path[$i]: must be a string.');
      } else if (v.trim().isNotEmpty) {
        out.add(v.trim());
      }
    }
    return out;
  }

  // ---- Converters ----

  /// Converts the legacy flat `MASTER_SYLLABUS.json` (`nodes[]` with `parent_id`)
  /// into strict `finx.syllabus.v1` tree JSON.
  static String convertLegacyMasterSyllabus(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic> || decoded['nodes'] is! List) {
      throw const FormatException('Expected legacy JSON object containing a "nodes" array.');
    }
    final rawNodes = decoded['nodes'] as List;
    final mapById = <String, Map<String, dynamic>>{};
    final childrenByParent = <String, List<Map<String, dynamic>>>{};
    final roots = <Map<String, dynamic>>[];

    for (final item in rawNodes) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final id = m['id']?.toString();
      if (id == null || id.isEmpty) continue;
      mapById[id] = m;
    }

    for (final m in mapById.values) {
      final pid = m['parent_id']?.toString();
      if (pid != null && pid.isNotEmpty && mapById.containsKey(pid)) {
        childrenByParent.putIfAbsent(pid, () => []).add(m);
      } else {
        roots.add(m);
      }
    }

    Map<String, dynamic> toV1(Map<String, dynamic> src) {
      final id = src['id']!.toString();
      final kids = List<Map<String, dynamic>>.from(childrenByParent[id] ?? const []);
      kids.sort((a, b) => ((a['order_index'] as num?)?.toInt() ?? 0).compareTo((b['order_index'] as num?)?.toInt() ?? 0));
      final p = src['priority']?.toString();
      final validP = _validPriorities.contains(p) ? p : null;
      return {
        'id': id,
        'node_type': (src['node_type']?.toString() ?? 'topic').toLowerCase(),
        'title': src['title']?.toString().trim() ?? 'Untitled',
        'description': src['description'],
        'priority': validP,
        'order_index': (src['order_index'] as num?)?.toInt() ?? 0,
        'tags': <String>[],
        'checklists': <String>[],
        'flags': src['flags'] is List ? (src['flags'] as List).map((e) => e.toString()).toList() : <String>[],
        'meta': src['meta'] is Map ? Map<String, dynamic>.from(src['meta'] as Map) : <String, dynamic>{},
        'children': kids.map(toV1).toList(),
      };
    }

    return const JsonEncoder.withIndent('  ').convert({
      'schema': syllabusSchema,
      'mode': 'tree',
      'tags': [],
      'nodes': roots.map(toV1).toList(),
    });
  }

  /// Converts Markdown headings (`#`, `##`, `###`) and indented bullets (`-`, `*`, tabs/spaces)
  /// into strict `finx.syllabus.v1` tree JSON.
  static String convertMarkdownOutline(
    String markdown, {
    List<String> autoTags = const [],
  }) {
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final roots = <Map<String, dynamic>>[];
    final stack = <(int depth, Map<String, dynamic> node)>[];
    final cleanTags = autoTags.map((t) => t.trim()).where((t) => t.isNotEmpty).toSet().toList();

    int headingBase = 0;

    String inferType(int depth) {
      switch (depth) {
        case 0:
          return 'subject';
        case 1:
          return 'unit';
        case 2:
          return 'topic';
        default:
          return 'subtopic';
      }
    }

    for (final rawLine in lines) {
      if (rawLine.trim().isEmpty) continue;
      final headingMatch = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(rawLine.trim());
      if (headingMatch != null) {
        final depth = headingMatch.group(1)!.length - 1;
        final title = headingMatch.group(2)!.trim();
        headingBase = depth + 1;
        final node = <String, dynamic>{
          'node_type': inferType(depth),
          'title': title,
          'tags': List<String>.from(cleanTags),
          'children': <Map<String, dynamic>>[],
        };
        while (stack.isNotEmpty && stack.last.$1 >= depth) {
          stack.removeLast();
        }
        if (stack.isEmpty) {
          roots.add(node);
        } else {
          (stack.last.$2['children'] as List).add(node);
        }
        stack.add((depth, node));
        continue;
      }

      final bulletMatch = RegExp(r'^([ \t]*)(?:[-*+]|\d+[.)])\s+(.+)$').firstMatch(rawLine);
      if (bulletMatch != null) {
        final indentStr = bulletMatch.group(1)!.replaceAll('\t', '  ');
        final indentLevel = indentStr.length ~/ 2;
        final depth = headingBase + indentLevel;
        final title = bulletMatch.group(2)!.trim();
        final node = <String, dynamic>{
          'node_type': inferType(depth),
          'title': title,
          'tags': List<String>.from(cleanTags),
          'children': <Map<String, dynamic>>[],
        };
        while (stack.isNotEmpty && stack.last.$1 >= depth) {
          stack.removeLast();
        }
        if (stack.isEmpty) {
          roots.add(node);
        } else {
          (stack.last.$2['children'] as List).add(node);
        }
        stack.add((depth, node));
        continue;
      }

      // Plain line fallback: attach as topic/subtopic at current heading level.
      final depth = headingBase;
      final node = <String, dynamic>{
        'node_type': inferType(depth),
        'title': rawLine.trim(),
        'tags': List<String>.from(cleanTags),
        'children': <Map<String, dynamic>>[],
      };
      while (stack.isNotEmpty && stack.last.$1 >= depth) {
        stack.removeLast();
      }
      if (stack.isEmpty) {
        roots.add(node);
      } else {
        (stack.last.$2['children'] as List).add(node);
      }
      stack.add((depth, node));
    }

    return const JsonEncoder.withIndent('  ').convert({
      'schema': syllabusSchema,
      'mode': 'tree',
      'tags': cleanTags.map((name) => {'name': name, 'color_hex': '#64A6AB'}).toList(),
      'nodes': roots,
    });
  }

  // ---- Exporters (round-trip safe) ----

  static String exportSyllabusToJson({
    required List<HierarchyNode> allNodes,
    String? rootNodeId,
    Set<String>? selectedNodeIds,
    Map<String, List<String>> nodeTagNamesById = const {},
    List<TagItem> tags = const [],
  }) {
    final activeIds = selectedNodeIds;
    final filtered = activeIds != null
        ? allNodes.where((n) => activeIds.contains(n.id)).toList()
        : allNodes;
    final idSet = {for (final n in filtered) n.id};
    final childrenMap = <String, List<HierarchyNode>>{};
    for (final n in filtered) {
      if (n.parentId != null && idSet.contains(n.parentId!)) {
        childrenMap.putIfAbsent(n.parentId!, () => []).add(n);
      }
    }
    for (final lst in childrenMap.values) {
      lst.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    }

    final usedTagNames = <String>{};
    Map<String, dynamic> nodeToJson(HierarchyNode n) {
      final tNames = nodeTagNamesById[n.id] ?? const <String>[];
      usedTagNames.addAll(tNames);
      final kids = childrenMap[n.id] ?? const <HierarchyNode>[];
      return {
        'id': n.id,
        'node_type': n.nodeType,
        'title': n.title,
        'description': n.description,
        'priority': n.priority,
        'order_index': n.orderIndex,
        'tags': tNames,
        'checklists': <String>[],
        'flags': n.flags,
        'meta': n.meta,
        'children': kids.map(nodeToJson).toList(),
      };
    }

    List<HierarchyNode> roots;
    if (rootNodeId != null) {
      final r = filtered.where((n) => n.id == rootNodeId).toList();
      roots = r;
    } else {
      roots = filtered.where((n) => n.parentId == null || !idSet.contains(n.parentId!)).toList();
    }
    final exportedNodes = roots.map(nodeToJson).toList();
    final exportedTags = tags
        .where((t) => usedTagNames.contains(t.name))
        .map((t) => {'name': t.name, 'color_hex': t.colorHex})
        .toList();

    return const JsonEncoder.withIndent('  ').convert({
      'schema': syllabusSchema,
      'mode': 'tree',
      'tags': exportedTags,
      'nodes': exportedNodes,
    });
  }

  static String exportPyqToJson({
    required List<QuestionItem> questions,
    Map<String, String> nodeTitlesById = const {},
    Map<String, List<String>> questionTagNamesById = const {},
    List<TagItem> tags = const [],
  }) {
    final usedTagNames = <String>{};
    final qList = questions.map((q) {
      final tNames = questionTagNamesById[q.id] ?? const <String>[];
      usedTagNames.addAll(tNames);
      final titles = q.linkedNodeIds
          .map((id) => nodeTitlesById[id])
          .whereType<String>()
          .toList();
      return {
        'id': q.id,
        'collection_type': q.collectionType,
        'question_format': q.questionFormat,
        'programme': q.programme,
        'system_or_unit': q.systemOrUnit,
        'section_heading': q.sectionHeading,
        'question_text': q.questionText,
        'evidence_text': q.evidenceText,
        'years': q.years,
        'year_uncertain': q.yearUncertain,
        'marks': q.marks,
        'priority': q.priority,
        'study_direction': q.studyDirection,
        'tags': tNames,
        'linked_node_ids': q.linkedNodeIds,
        'linked_node_titles': titles,
        'flags': q.flags,
      };
    }).toList();

    final exportedTags = tags
        .where((t) => usedTagNames.contains(t.name))
        .map((t) => {'name': t.name, 'color_hex': t.colorHex})
        .toList();

    return const JsonEncoder.withIndent('  ').convert({
      'schema': pyqSchema,
      'tags': exportedTags,
      'questions': qList,
    });
  }

  static String exportTagsToJson(List<TagItem> tags) =>
      const JsonEncoder.withIndent('  ').convert({
        'schema': tagsSchema,
        'tags': tags.map((t) => {'name': t.name, 'color_hex': t.colorHex}).toList(),
      });

  // ---- Apply Imports to SQLite (Transactional & Safe) ----

  static Future<ImportSummary> applySyllabusImport({
    required Database db,
    required ImportValidationResult parsed,
    required SyllabusImportMode mode,
    String? targetParentId,
    bool moveOldToTrash = true,
    bool unlinkQuestionsOnClear = false,
    bool clearQuestionsOnClear = false,
  }) async {
    if (!parsed.isValid || parsed.schema != syllabusSchema) {
      throw ArgumentError('Cannot import invalid syllabus payload.');
    }

    final now = Formatters.nowIso();
    var nodesCreated = 0;
    var nodesUpdated = 0;
    var nodesRemoved = 0;
    var tagsCreated = 0;

    await db.transaction((txn) async {
      // 1. Ensure declared tags exist
      final tagRows = await txn.query('tags');
      final tagIdByLowerName = {
        for (final r in tagRows) (r['name'] as String).toLowerCase(): r['id'] as String,
      };

      Future<String> ensureTag(String name, {String colorHex = '#64A6AB'}) async {
        final key = name.trim().toLowerCase();
        final existing = tagIdByLowerName[key];
        if (existing != null) return existing;
        final id = IdGen.next('tag');
        await txn.insert('tags', {
          'id': id,
          'name': name.trim(),
          'color_hex': colorHex,
          'created_at': now,
        });
        tagIdByLowerName[key] = id;
        tagsCreated++;
        return id;
      }

      for (final t in parsed.tags) {
        await ensureTag(t.name, colorHex: t.colorHex);
      }

      // 2. Mode cleanup before insert
      if (mode == SyllabusImportMode.replaceSubtree && targetParentId != null) {
        final allRows = await txn.query('hierarchy_nodes', where: 'deleted_at IS NULL');
        final cmap = <String, List<String>>{};
        for (final r in allRows) {
          final pid = r['parent_id'] as String?;
          if (pid != null) cmap.putIfAbsent(pid, () => []).add(r['id'] as String);
        }
        final toRemove = <String>{};
        void collect(String id) {
          if (!toRemove.add(id)) return;
          for (final cid in cmap[id] ?? const <String>[]) {
            collect(cid);
          }
        }
        for (final cid in cmap[targetParentId] ?? const <String>[]) {
          collect(cid);
        }
        for (final id in toRemove) {
          if (moveOldToTrash) {
            await txn.update('hierarchy_nodes', {'deleted_at': now, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
          } else {
            await txn.delete('hierarchy_nodes', where: 'id = ?', whereArgs: [id]);
            await txn.delete('question_node_links', where: 'node_id = ?', whereArgs: [id]);
            await txn.delete('entity_tags', where: 'entity_type = ? AND entity_id = ?', whereArgs: ['node', id]);
          }
        }
        nodesRemoved = toRemove.length;
      } else if (mode == SyllabusImportMode.replaceEntireSyllabus) {
        final liveCount = (await txn.rawQuery('SELECT COUNT(*) AS c FROM hierarchy_nodes WHERE deleted_at IS NULL')).first['c'] as int;
        if (moveOldToTrash) {
          await txn.update('hierarchy_nodes', {'deleted_at': now, 'updated_at': now}, where: 'deleted_at IS NULL');
        } else {
          await txn.delete('hierarchy_nodes');
          await txn.delete('entity_tags', where: 'entity_type = ?', whereArgs: ['node']);
        }
        if (clearQuestionsOnClear) {
          await txn.delete('questions');
          await txn.delete('question_node_links');
          await txn.delete('entity_tags', where: 'entity_type = ?', whereArgs: ['question']);
        } else if (unlinkQuestionsOnClear) {
          await txn.delete('question_node_links');
        }
        nodesRemoved = liveCount;
      }

      // Track existing IDs for merge/collision safety
      final existingRows = await txn.query('hierarchy_nodes', columns: ['id']);
      final existingIds = {for (final r in existingRows) r['id'] as String};

      Future<void> attachTagsAndChecklists(String nodeId, ParsedSyllabusNode pNode) async {
        for (final tagName in pNode.tags) {
          final tid = await ensureTag(tagName);
          await txn.insert(
            'entity_tags',
            {'tag_id': tid, 'entity_type': 'node', 'entity_id': nodeId},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        if (pNode.checklists.isNotEmpty) {
          final chkRows = await txn.query('checklists', where: 'node_id = ?', whereArgs: [nodeId]);
          final existingTexts = {for (final r in chkRows) (r['text'] as String).toLowerCase()};
          var idx = chkRows.length;
          for (final text in pNode.checklists) {
            if (existingTexts.add(text.toLowerCase())) {
              await txn.insert('checklists', {
                'id': IdGen.next('chk'),
                'node_id': nodeId,
                'text': text,
                'is_checked': 0,
                'order_index': idx++,
                'created_at': now,
                'updated_at': now,
              });
            }
          }
        }
      }

      Future<void> insertNode(ParsedSyllabusNode pNode, String? parentId, int orderFallback) async {
        String id;
        if (mode == SyllabusImportMode.mergeUpdate && pNode.id != null && existingIds.contains(pNode.id!)) {
          // Update ONLY structural fields — preserve status, progress, notes, attachments, study time!
          id = pNode.id!;
          await txn.update(
            'hierarchy_nodes',
            {
              'node_type': pNode.nodeType,
              'title': pNode.title,
              'description': pNode.description,
              'priority': pNode.priority,
              'flags_json': jsonEncode(pNode.flags),
              'meta_json': jsonEncode(pNode.meta),
              'deleted_at': null,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: [id],
          );
          nodesUpdated++;
        } else {
          if (pNode.id != null && !existingIds.contains(pNode.id!)) {
            id = pNode.id!;
          } else {
            id = IdGen.next('node');
          }
          existingIds.add(id);
          await txn.insert('hierarchy_nodes', {
            'id': id,
            'parent_id': parentId,
            'node_type': pNode.nodeType,
            'title': pNode.title,
            'description': pNode.description,
            'order_index': pNode.orderIndex >= 0 ? pNode.orderIndex : orderFallback,
            'priority': pNode.priority,
            'status': 'not_started', // ALWAYS starts at 0% progress
            'is_original_source': 0,
            'is_bookmarked': 0,
            'is_archived': 0,
            'flags_json': jsonEncode(pNode.flags),
            'meta_json': jsonEncode(pNode.meta),
            'custom_fields_json': '{}',
            'created_at': now,
            'updated_at': now,
          });
          nodesCreated++;
        }

        await attachTagsAndChecklists(id, pNode);

        for (var i = 0; i < pNode.children.length; i++) {
          await insertNode(pNode.children[i], id, i);
        }
      }

      final rootParent = mode == SyllabusImportMode.replaceEntireSyllabus ? null : targetParentId;
      for (var i = 0; i < parsed.syllabusRoots.length; i++) {
        await insertNode(parsed.syllabusRoots[i], rootParent, i);
      }
    });

    return ImportSummary(
      nodesCreated: nodesCreated,
      nodesUpdated: nodesUpdated,
      nodesRemoved: nodesRemoved,
      tagsCreated: tagsCreated,
    );
  }

  static Future<ImportSummary> applyPyqImport({
    required Database db,
    required ImportValidationResult parsed,
    bool mergeById = true,
  }) async {
    if (!parsed.isValid || parsed.schema != pyqSchema) {
      throw ArgumentError('Cannot import invalid PYQ payload.');
    }

    final now = Formatters.nowIso();
    var created = 0;
    var updated = 0;
    var tagsCreated = 0;
    var matchedLinks = 0;
    var unmatchedLinks = 0;

    await db.transaction((txn) async {
      final tagRows = await txn.query('tags');
      final tagIdByLowerName = {
        for (final r in tagRows) (r['name'] as String).toLowerCase(): r['id'] as String,
      };
      Future<String> ensureTag(String name, {String colorHex = '#64A6AB'}) async {
        final key = name.trim().toLowerCase();
        final existing = tagIdByLowerName[key];
        if (existing != null) return existing;
        final id = IdGen.next('tag');
        await txn.insert('tags', {'id': id, 'name': name.trim(), 'color_hex': colorHex, 'created_at': now});
        tagIdByLowerName[key] = id;
        tagsCreated++;
        return id;
      }

      for (final t in parsed.tags) {
        await ensureTag(t.name, colorHex: t.colorHex);
      }

      final nodeRows = await txn.query('hierarchy_nodes', columns: ['id', 'title'], where: 'deleted_at IS NULL');
      final existingNodeIds = {for (final r in nodeRows) r['id'] as String};
      final nodeIdByLowerTitle = <String, String>{};
      for (final r in nodeRows) {
        final lt = (r['title'] as String).trim().toLowerCase();
        nodeIdByLowerTitle.putIfAbsent(lt, () => r['id'] as String);
      }

      final existingQRows = await txn.query('questions', columns: ['id']);
      final existingQIds = {for (final r in existingQRows) r['id'] as String};

      for (final q in parsed.questions) {
        String id;
        if (mergeById && q.id != null && existingQIds.contains(q.id!)) {
          id = q.id!;
          await txn.update(
            'questions',
            {
              'collection_type': q.collectionType,
              'question_format': q.questionFormat,
              'programme': q.programme,
              'system_or_unit': q.systemOrUnit,
              'section_heading': q.sectionHeading,
              'question_text': q.questionText,
              'evidence_text': q.evidenceText,
              'years_json': jsonEncode(q.years),
              'year_uncertain': q.yearUncertain ? 1 : 0,
              'marks': q.marks,
              'priority': q.priority,
              'study_direction': q.studyDirection,
              'flags_json': jsonEncode(q.flags),
              'deleted_at': null,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: [id],
          );
          updated++;
        } else {
          id = (q.id != null && !existingQIds.contains(q.id!)) ? q.id! : IdGen.next('q');
          existingQIds.add(id);
          await txn.insert('questions', {
            'id': id,
            'collection_type': q.collectionType,
            'question_format': q.questionFormat,
            'programme': q.programme,
            'system_or_unit': q.systemOrUnit,
            'section_heading': q.sectionHeading,
            'question_text': q.questionText,
            'evidence_text': q.evidenceText,
            'years_json': jsonEncode(q.years),
            'year_uncertain': q.yearUncertain ? 1 : 0,
            'marks': q.marks, // NEVER fabricated
            'priority': q.priority,
            'study_direction': q.studyDirection,
            'status': 'not_attempted',
            'is_original_source': 0,
            'is_bookmarked': 0,
            'is_archived': 0,
            'flags_json': jsonEncode(q.flags),
            'attempt_count': 0,
            'revision_count': 0,
            'created_at': now,
            'updated_at': now,
          });
          created++;
        }

        // Smart linking: IDs first, then case-insensitive exact titles
        final resolvedNodeIds = <String>{};
        for (final nid in q.linkedNodeIds) {
          if (existingNodeIds.contains(nid)) {
            resolvedNodeIds.add(nid);
            matchedLinks++;
          } else {
            unmatchedLinks++;
          }
        }
        for (final title in q.linkedNodeTitles) {
          final found = nodeIdByLowerTitle[title.trim().toLowerCase()];
          if (found != null) {
            resolvedNodeIds.add(found);
            matchedLinks++;
          } else {
            unmatchedLinks++;
          }
        }
        for (final nid in resolvedNodeIds) {
          await txn.insert(
            'question_node_links',
            {'question_id': id, 'node_id': nid},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }

        for (final tagName in q.tags) {
          final tid = await ensureTag(tagName);
          await txn.insert(
            'entity_tags',
            {'tag_id': tid, 'entity_type': 'question', 'entity_id': id},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }
    });

    return ImportSummary(
      questionsCreated: created,
      questionsUpdated: updated,
      tagsCreated: tagsCreated,
      matchedLinks: matchedLinks,
      unmatchedLinks: unmatchedLinks,
    );
  }

  static Future<ImportSummary> applyTagsImport({
    required Database db,
    required ImportValidationResult parsed,
  }) async {
    if (!parsed.isValid || parsed.schema != tagsSchema) {
      throw ArgumentError('Cannot import invalid tags payload.');
    }
    final now = Formatters.nowIso();
    var created = 0;
    await db.transaction((txn) async {
      final rows = await txn.query('tags');
      final existing = {for (final r in rows) (r['name'] as String).toLowerCase(): r['id'] as String};
      for (final t in parsed.tags) {
        final key = t.name.toLowerCase();
        if (existing.containsKey(key)) {
          await txn.update('tags', {'color_hex': t.colorHex}, where: 'id = ?', whereArgs: [existing[key]]);
        } else {
          await txn.insert('tags', {
            'id': IdGen.next('tag'),
            'name': t.name,
            'color_hex': t.colorHex,
            'created_at': now,
          });
          created++;
        }
      }
    });
    return ImportSummary(tagsCreated: created);
  }
}
