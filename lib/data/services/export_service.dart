import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/formatters.dart';
import '../db/app_database.dart';
import '../models/node_progress.dart';
import '../repositories/practical_repository.dart';
import '../repositories/question_repository.dart';
import '../repositories/study_repository.dart';
import '../repositories/syllabus_repository.dart';
import '../repositories/vault_repository.dart';
import 'local_storage_service.dart';

class BackupResult {
  final String filePath;
  final String sha256;
  final int sizeBytes;
  final int recordCount;

  const BackupResult({
    required this.filePath,
    required this.sha256,
    required this.sizeBytes,
    required this.recordCount,
  });
}

class ExportService {
  static const List<String> _backupTables = [
    'hierarchy_nodes',
    'questions',
    'question_node_links',
    'practical_station_groups',
    'practical_items',
    'notes',
    'attachments',
    'checklists',
    'tags',
    'entity_tags',
    'study_sessions',
    'sync_queue',
    'app_meta',
  ];

  /// Creates a complete offline ZIP backup containing `finx_backup.json` + all local Vault files.
  static Future<BackupResult> createFullZipBackup() async {
    final db = await AppDatabase.instance.database;
    final dump = <String, dynamic>{
      'app': AppConstants.appName,
      'schema_version': AppConstants.dbVersion,
      'exported_at': Formatters.nowIso(),
      'tables': <String, List<Map<String, Object?>>>{},
    };

    var totalRows = 0;
    for (final table in _backupTables) {
      final rows = await db.query(table);
      (dump['tables'] as Map<String, dynamic>)[table] = rows;
      totalRows += rows.length;
    }

    final vaultRoot = await LocalStorageService.instance.getVaultRoot();
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final fileName = 'FINX_Backup_$stamp.zip';
    final backupDir = Directory(p.join(vaultRoot.path, 'Backups'));
    if (!await backupDir.exists()) await backupDir.create(recursive: true);
    final outFile = File(p.join(backupDir.path, fileName));

    final jsonBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(dump),
    );
    final encoder = ZipFileEncoder();
    encoder.create(outFile.path);
    try {
      encoder.addArchiveFile(
        ArchiveFile('finx_backup.json', jsonBytes.length, jsonBytes),
      );
      if (await vaultRoot.exists()) {
        await for (final entity in vaultRoot.list(recursive: true)) {
          if (entity is File) {
            final rel = p
                .relative(entity.path, from: vaultRoot.path)
                .replaceAll('\\', '/');
            // Avoid nesting old backups inside new backups
            if (rel.startsWith('Backups/')) continue;
            await encoder.addFile(entity, 'vault/$rel');
          }
        }
      }
    } finally {
      await encoder.close();
    }

    final sizeBytes = await outFile.length();
    final digest = (await sha256.bind(outFile.openRead()).first).toString();
    return BackupResult(
      filePath: outFile.path,
      sha256: digest,
      sizeBytes: sizeBytes,
      recordCount: totalRows,
    );
  }

  /// Restores database snapshot & vault files from a FINX ZIP backup inside a transaction.
  static Future<int> restoreFromZipBackup(String zipPath) async {
    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    final jsonEntry = archive.findFile('finx_backup.json');
    if (jsonEntry == null) {
      throw const FormatException(
        'Invalid FINX backup: missing finx_backup.json',
      );
    }
    final dump = jsonDecode(
      utf8.decode(jsonEntry.content as List<int>),
    ) as Map<String, dynamic>;
    final tables = dump['tables'] as Map<String, dynamic>? ?? const {};

    final db = await AppDatabase.instance.database;
    var restoredRows = 0;

    await db.transaction((txn) async {
      for (final table in _backupTables) {
        if (!tables.containsKey(table)) continue;
        final rows = tables[table] as List<dynamic>;
        await txn.delete(table);
        for (final raw in rows) {
          final map = Map<String, Object?>.from(raw as Map);
          await txn.insert(
            table,
            map,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          restoredRows++;
        }
      }
    });

    // Restore vault files (updating local_path references if app directory changed)
    final vaultRoot = await LocalStorageService.instance.getVaultRoot();
    for (final file in archive.files) {
      if (!file.isFile || !file.name.startsWith('vault/')) continue;
      final rel = file.name.substring('vault/'.length);
      final target = File(p.join(vaultRoot.path, rel));
      await target.parent.create(recursive: true);
      await target.writeAsBytes(file.content as List<int>, flush: true);
      await db.update(
        'attachments',
        {'local_path': target.path},
        where: 'vault_rel_path = ?',
        whereArgs: [rel],
      );
    }

    return restoredRows;
  }

  /// Exports current progress, notes summary, and syllabus tree as clean Markdown.
  static Future<File> exportMarkdownReport() async {
    final syllabusRepo = SyllabusRepository();
    final qRepo = QuestionRepository();
    final pRepo = PracticalRepository();
    final vRepo = VaultRepository();
    final sRepo = StudyRepository();

    final nodes = await syllabusRepo.getAllNodes();
    final stats = ProgressCalculator.computeForTree(nodes);
    final questions = await qRepo.getAllQuestions();
    final practicals = await pRepo.getAllItems();
    final notes = await vRepo.getAllNotes();
    final sessions = await sRepo.getAllSessions(limit: 500);

    final totalStudySec = sessions
        .where((s) => s.isStudyType)
        .fold<int>(0, (a, b) => a + b.activeSeconds);
    final qDone = questions.where((q) => q.isCompleted).length;
    final pDone = practicals.where((p) => p.isCompleted).length;

    final buf = StringBuffer()
      ..writeln('# FINX — Study Progress & Notes Export')
      ..writeln()
      ..writeln('- Exported: `${Formatters.dateTime(Formatters.nowIso())}`')
      ..writeln(
        '- Total active study time: **${Formatters.durationFromSeconds(totalStudySec)}**',
      )
      ..writeln('- PYQ / Questions completed: **$qDone / ${questions.length}**')
      ..writeln(
        '- Practical stations completed: **$pDone / ${practicals.length}**',
      )
      ..writeln()
      ..writeln('## Syllabus Progress')
      ..writeln();

    final children = <String?, List<dynamic>>{};
    for (final n in nodes) {
      children.putIfAbsent(n.parentId, () => []).add(n);
    }

    void writeTree(String? parentId, int depth) {
      for (final n in children[parentId] ?? const []) {
        final st = stats[n.id] ?? ProgressStats.empty;
        final indent = '  ' * depth;
        final badge = st.total > 0
            ? ' — ${Formatters.percent(st.ratio)} (${st.completed}/${st.total})'
            : '';
        buf.writeln('$indent- **${n.title}** `[${n.nodeType}]`$badge');
        if (depth < 4) writeTree(n.id, depth + 1);
      }
    }

    writeTree(null, 0);

    if (notes.isNotEmpty) {
      buf.writeln('\n## Personal Notes (${notes.length})\n');
      for (final note in notes) {
        buf.writeln('### ${note.title}');
        buf.writeln(
          '*Type: ${note.noteType} · Updated: ${Formatters.shortDate(note.updatedAt)}*\n',
        );
        buf.writeln(note.content);
        buf.writeln('\n---\n');
      }
    }

    buf.writeln('\n*Generated by FINX — ${AppConstants.attribution}*');

    final vaultRoot = await LocalStorageService.instance.getVaultRoot();
    final exportDir = Directory(p.join(vaultRoot.path, 'Exports'));
    if (!await exportDir.exists()) await exportDir.create(recursive: true);
    final outFile = File(
      p.join(
        exportDir.path,
        'FINX_Export_${DateTime.now().millisecondsSinceEpoch}.md',
      ),
    );
    await outFile.writeAsString(buf.toString(), flush: true);
    return outFile;
  }

  /// Exports a clean PDF study progress report.
  static Future<File> exportPdfReport() async {
    final syllabusRepo = SyllabusRepository();
    final qRepo = QuestionRepository();
    final pRepo = PracticalRepository();
    final sRepo = StudyRepository();

    final nodes = await syllabusRepo.getAllNodes();
    final stats = ProgressCalculator.computeForTree(nodes);
    final questions = await qRepo.getAllQuestions();
    final practicals = await pRepo.getAllItems();
    final sessions = await sRepo.getAllSessions(limit: 500);
    final totalSec = sessions
        .where((s) => s.isStudyType)
        .fold<int>(0, (a, b) => a + b.activeSeconds);

    final doc = pw.Document();
    final majorNodes = nodes
        .where(
          (n) => [
            'course',
            'programme',
            'system',
            'unit',
            'subject',
          ].contains(n.nodeType),
        )
        .toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          pw.Text(
            'FINX — Study Progress Report',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Generated ${Formatters.dateTime(Formatters.nowIso())}  |  ${AppConstants.attribution}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.Divider(),
          pw.SizedBox(height: 10),
          pw.Text(
            'Active Study Time: ${Formatters.durationFromSeconds(totalSec)}',
          ),
          pw.Text(
            'Questions Completed: ${questions.where((q) => q.isCompleted).length} / ${questions.length}',
          ),
          pw.Text(
            'Practicals Completed: ${practicals.where((p) => p.isCompleted).length} / ${practicals.length}',
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Hierarchy Summary',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: ['Item', 'Type', 'Completed', 'Remaining', 'Progress'],
            data: majorNodes.map((n) {
              final s = stats[n.id] ?? ProgressStats.empty;
              return [
                n.title,
                n.nodeType,
                '${s.completed}',
                '${s.remaining}',
                Formatters.percent(s.ratio),
              ];
            }).toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
          ),
        ],
      ),
    );

    final pdfBytes = await doc.save();
    final vaultRoot = await LocalStorageService.instance.getVaultRoot();
    final exportDir = Directory(p.join(vaultRoot.path, 'Exports'));
    if (!await exportDir.exists()) await exportDir.create(recursive: true);
    final outFile = File(
      p.join(
        exportDir.path,
        'FINX_Report_${DateTime.now().millisecondsSinceEpoch}.pdf',
      ),
    );
    await outFile.writeAsBytes(pdfBytes, flush: true);
    return outFile;
  }
}
