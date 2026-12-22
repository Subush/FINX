import 'dart:convert';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../models/sync_queue_item.dart';

class DriveUploadResult {
  final bool success;
  final bool conflictPreservedBoth;
  final String? driveFileId;
  final String? conflictDriveFileId;
  final String? error;

  const DriveUploadResult({
    required this.success,
    this.conflictPreservedBoth = false,
    this.driveFileId,
    this.conflictDriveFileId,
    this.error,
  });
}

/// Official Google Sign-In + Drive REST v3 client targeting `My Drive/FINX Study Vault`.
/// Uses minimum scope (`drive.file`: only files/folders created by FINX).
/// Never breaks offline operation if user is signed out or OAuth isn't configured yet.
class GoogleDriveService {
  GoogleDriveService._();
  static final GoogleDriveService instance = GoogleDriveService._();

  static const List<String> _scopes = ['https://www.googleapis.com/auth/drive.file'];

  GoogleSignInAccount? _account;
  bool _initialized = false;
  final Map<String, String> _folderCache = {};

  GoogleSignInAccount? get currentAccount => _account;
  bool get isSignedIn => _account != null;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  Future<GoogleSignInAccount?> signIn() async {
    await _ensureInit();
    final acc = await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
    _account = acc;
    _folderCache.clear();
    return acc;
  }

  Future<void> signOut() async {
    try {
      await _ensureInit();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    _account = null;
    _folderCache.clear();
  }

  Future<Map<String, String>> _authHeaders() async {
    final acc = _account;
    if (acc == null) throw StateError('Not signed in to Google Drive.');
    final auth = await acc.authorizationClient.authorizationForScopes(_scopes) ??
        await acc.authorizationClient.authorizeScopes(_scopes);
    return {'Authorization': 'Bearer ${auth.accessToken}'};
  }

  Future<String> ensureVaultFolder() async {
    return _ensureFolder(AppConstants.driveVaultFolderName, parentId: 'root');
  }

  Future<String> ensureNestedPath(String relDirPath) async {
    var parentId = await ensureVaultFolder();
    final parts = relDirPath.split('/').where((s) => s.trim().isNotEmpty);
    for (final part in parts) {
      parentId = await _ensureFolder(part.trim(), parentId: parentId);
    }
    return parentId;
  }

  Future<String> _ensureFolder(String name, {required String parentId}) async {
    final cacheKey = '$parentId/$name';
    if (_folderCache.containsKey(cacheKey)) return _folderCache[cacheKey]!;

    final headers = await _authHeaders();
    final escaped = name.replaceAll("'", r"\'");
    final q = "name = '$escaped' and mimeType = 'application/vnd.google-apps.folder' and '$parentId' in parents and trashed = false";
    final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': q,
      'fields': 'files(id,name)',
      'spaces': 'drive',
    });
    final searchResp = await http.get(searchUri, headers: headers);
    if (searchResp.statusCode == 200) {
      final data = jsonDecode(searchResp.body) as Map<String, dynamic>;
      final files = (data['files'] as List<dynamic>? ?? const []);
      if (files.isNotEmpty) {
        final id = (files.first as Map<String, dynamic>)['id'] as String;
        _folderCache[cacheKey] = id;
        return id;
      }
    }

    final createUri = Uri.https('www.googleapis.com', '/drive/v3/files');
    final createResp = await http.post(
      createUri,
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'name': name,
        'mimeType': 'application/vnd.google-apps.folder',
        'parents': [parentId],
      }),
    );
    if (createResp.statusCode != 200 && createResp.statusCode != 201) {
      throw HttpException('Could not create folder "$name": HTTP ${createResp.statusCode}');
    }
    final created = jsonDecode(createResp.body) as Map<String, dynamic>;
    final id = created['id'] as String;
    _folderCache[cacheKey] = id;
    return id;
  }

  /// Uploads a queued item to `My Drive/FINX Study Vault/<driveRelPath>`.
  /// Prevents duplicates via SHA-256 appProperties comparison.
  /// If a same-named file exists with a different SHA-256, preserves BOTH versions!
  Future<DriveUploadResult> uploadQueuedItem(SyncQueueItem item) async {
    try {
      if (item.localPath == null || !await File(item.localPath!).exists()) {
        return const DriveUploadResult(success: false, error: 'Local file missing.');
      }
      final file = File(item.localPath!);
      final bytes = await file.readAsBytes();
      final headers = await _authHeaders();

      final relDir = p.dirname(item.driveRelPath).replaceAll('\\', '/');
      final fileName = p.basename(item.driveRelPath);
      final folderId = await ensureNestedPath(relDir == '.' ? '' : relDir);

      // Check existing files in target folder with same name
      final escaped = fileName.replaceAll("'", r"\'");
      final q = "name = '$escaped' and '$folderId' in parents and trashed = false";
      final checkUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': q,
        'fields': 'files(id,name,appProperties)',
      });
      final checkResp = await http.get(checkUri, headers: headers);
      bool conflict = false;
      String? conflictId;
      String targetName = fileName;

      if (checkResp.statusCode == 200) {
        final files = ((jsonDecode(checkResp.body) as Map<String, dynamic>)['files'] as List<dynamic>? ?? const []);
        for (final raw in files) {
          final f = raw as Map<String, dynamic>;
          final props = f['appProperties'] as Map<String, dynamic>?;
          final remoteSha = props?['finx_sha256']?.toString();
          if (remoteSha != null && item.sha256 != null && remoteSha == item.sha256) {
            // Exact duplicate already uploaded -> treat as synced!
            return DriveUploadResult(success: true, driveFileId: f['id'] as String);
          } else {
            // Different content with same name -> preserve BOTH versions!
            conflict = true;
            conflictId = f['id'] as String?;
            final ts = DateTime.now().toUtc().millisecondsSinceEpoch;
            targetName = '${p.basenameWithoutExtension(fileName)}_conflict_$ts${p.extension(fileName)}';
          }
        }
      }

      // Multipart upload
      final boundary = 'finx_boundary_${DateTime.now().microsecondsSinceEpoch}';
      final metadata = jsonEncode({
        'name': targetName,
        'parents': [folderId],
        'appProperties': {
          if (item.sha256 != null) 'finx_sha256': item.sha256!,
          'finx_entity_type': item.entityType,
          'finx_entity_id': item.entityId,
        },
      });

      final bodyBytes = <int>[
        ...utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n'),
        ...utf8.encode('--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n'),
        ...bytes,
        ...utf8.encode('\r\n--$boundary--\r\n'),
      ];

      final uploadUri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {'uploadType': 'multipart'});
      final uploadResp = await http.post(
        uploadUri,
        headers: {
          ...headers,
          'Content-Type': 'multipart/related; boundary=$boundary',
        },
        body: bodyBytes,
      );

      if (uploadResp.statusCode != 200 && uploadResp.statusCode != 201) {
        return DriveUploadResult(
          success: false,
          error: 'Drive upload failed (HTTP ${uploadResp.statusCode})',
        );
      }

      final created = jsonDecode(uploadResp.body) as Map<String, dynamic>;
      return DriveUploadResult(
        success: true,
        conflictPreservedBoth: conflict,
        driveFileId: created['id'] as String?,
        conflictDriveFileId: conflictId,
      );
    } catch (e) {
      return DriveUploadResult(success: false, error: e.toString());
    }
  }
}
