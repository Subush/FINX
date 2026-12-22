import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/formatters.dart';
import '../../core/utils/id_generator.dart';
import '../models/attachment_item.dart';

class StoredFileResult {
  final String localPath;
  final String vaultRelPath;
  final String fileName;
  final String mimeType;
  final int fileSize;
  final String sha256;

  const StoredFileResult({
    required this.localPath,
    required this.vaultRelPath,
    required this.fileName,
    required this.mimeType,
    required this.fileSize,
    required this.sha256,
  });
}

/// Manages local offline-first file storage under `<appDocs>/FINX_Study_Vault/`.
class LocalStorageService {
  LocalStorageService._();
  static final LocalStorageService instance = LocalStorageService._();

  static const String rootFolderName = 'FINX_Study_Vault';

  Future<Directory> getVaultRoot() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, rootFolderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String sanitizeSegment(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]+'), '_')
        .replaceAll(RegExp(r'\s+'), '_');
    return cleaned.isEmpty
        ? 'General'
        : cleaned.substring(0, cleaned.length > 48 ? 48 : cleaned.length);
  }

  static String guessMimeType(String fileName) {
    final ext = p.extension(fileName).toLowerCase();
    switch (ext) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      case '.pdf':
        return 'application/pdf';
      case '.txt':
        return 'text/plain';
      case '.md':
        return 'text/markdown';
      case '.doc':
      case '.docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case '.json':
        return 'application/json';
      case '.zip':
        return 'application/zip';
      default:
        return 'application/octet-stream';
    }
  }

  /// Computes SHA-256 hex digest of a file without copying it into the vault.
  Future<String> computeSha256(String sourcePath) async {
    final digest = await sha256.bind(File(sourcePath).openRead()).first;
    return digest.toString();
  }

  Future<StoredFileResult> importFile({
    required String sourcePath,
    required String folderRelPath, // e.g. "First-Year_MBBS/IBMS/Anatomy"
    String? preferredFileName,
    String? knownSha256,
  }) async {
    final src = File(sourcePath);
    final bytes = await src.readAsBytes();
    final digest = knownSha256 ?? sha256.convert(bytes).toString();

    final originalName = preferredFileName ?? p.basename(sourcePath);
    final safeName =
        '${IdGen.next('f')}_${sanitizeSegment(p.basenameWithoutExtension(originalName))}${p.extension(originalName)}';

    final root = await getVaultRoot();
    final safeSegments = folderRelPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .map(sanitizeSegment)
        .toList();
    final targetDir = Directory(p.joinAll([root.path, ...safeSegments]));
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    final targetFile = File(p.join(targetDir.path, safeName));
    await targetFile.writeAsBytes(bytes, flush: true);

    final rel = p.joinAll([...safeSegments, safeName]).replaceAll('\\', '/');
    return StoredFileResult(
      localPath: targetFile.path,
      vaultRelPath: rel,
      fileName: originalName,
      mimeType: guessMimeType(originalName),
      fileSize: bytes.length,
      sha256: digest,
    );
  }

  Future<StoredFileResult> saveBytes({
    required List<int> bytes,
    required String fileName,
    required String folderRelPath,
  }) async {
    final digest = sha256.convert(bytes).toString();
    final safeName =
        '${IdGen.next('f')}_${sanitizeSegment(p.basenameWithoutExtension(fileName))}${p.extension(fileName)}';
    final root = await getVaultRoot();
    final safeSegments = folderRelPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .map(sanitizeSegment)
        .toList();
    final targetDir = Directory(p.joinAll([root.path, ...safeSegments]));
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    final targetFile = File(p.join(targetDir.path, safeName));
    await targetFile.writeAsBytes(bytes, flush: true);
    final rel = p.joinAll([...safeSegments, safeName]).replaceAll('\\', '/');
    return StoredFileResult(
      localPath: targetFile.path,
      vaultRelPath: rel,
      fileName: fileName,
      mimeType: guessMimeType(fileName),
      fileSize: bytes.length,
      sha256: digest,
    );
  }

  AttachmentItem buildAttachmentRecord({
    required StoredFileResult stored,
    required String category,
    String? nodeId,
    String? questionId,
    String? practicalId,
    String? noteId,
  }) {
    final now = Formatters.nowIso();
    return AttachmentItem(
      id: IdGen.next('att'),
      nodeId: nodeId,
      questionId: questionId,
      practicalId: practicalId,
      noteId: noteId,
      fileName: stored.fileName,
      localPath: stored.localPath,
      vaultRelPath: stored.vaultRelPath,
      mimeType: stored.mimeType,
      fileSize: stored.fileSize,
      sha256: stored.sha256,
      category: category,
      syncStatus: 'pending',
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<bool> fileExists(String path) async => File(path).exists();
}
