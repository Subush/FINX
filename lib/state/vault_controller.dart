import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/utils/formatters.dart';
import '../data/models/attachment_item.dart';
import '../data/models/study_note.dart';
import '../data/models/sync_queue_item.dart';
import '../data/repositories/vault_repository.dart';
import '../data/services/google_drive_service.dart';
import '../data/services/local_storage_service.dart';

class VaultController extends ChangeNotifier {
  final VaultRepository _repo;
  VaultController(this._repo);

  List<StudyNote> _notes = [];
  List<StudyNote> _deletedNotes = [];
  List<AttachmentItem> _attachments = [];
  List<AttachmentItem> _deletedAttachments = [];
  List<SyncQueueItem> _syncItems = [];
  String? _lastSyncedAt;
  bool _syncing = false;
  String? _syncMessage;
  bool _loading = false;
  bool _hasLoaded = false;

  void Function(String message)? onMutationError;

  List<StudyNote> get notes => _notes;
  List<StudyNote> get deletedNotes => _deletedNotes;
  List<AttachmentItem> get attachments => _attachments;
  List<AttachmentItem> get deletedAttachments => _deletedAttachments;
  List<SyncQueueItem> get syncItems => _syncItems;
  String? get lastSyncedAt => _lastSyncedAt;
  bool get syncing => _syncing;
  String? get syncMessage => _syncMessage;
  bool get loading => _loading && !_hasLoaded;

  int get pendingSyncCount => _syncItems
      .where((i) => i.status == 'pending' || i.status == 'failed')
      .length;
  int get conflictCount =>
      _syncItems.where((i) => i.status == 'conflict').length;

  List<StudyNote> notesForNode(String nodeId) =>
      _notes.where((n) => n.nodeId == nodeId).toList();
  List<AttachmentItem> attachmentsForNode(String nodeId) =>
      _attachments.where((a) => a.nodeId == nodeId).toList();
  List<AttachmentItem> attachmentsForNote(String noteId) =>
      _attachments.where((a) => a.noteId == noteId).toList();

  Future<void> loadAll({bool showSpinner = false}) async {
    if (showSpinner || !_hasLoaded) {
      _loading = true;
      notifyListeners();
    }
    _notes = await _repo.getAllNotes();
    _deletedNotes = await _repo.getDeletedNotes();
    _attachments = await _repo.getAllAttachments();
    _deletedAttachments = await _repo.getDeletedAttachments();
    _syncItems = await _repo.getAllSyncItems();
    _lastSyncedAt = await _repo.getMeta('last_synced_at');
    _loading = false;
    _hasLoaded = true;
    notifyListeners();
  }

  void _reportError(String action, Object e) {
    onMutationError?.call('Could not $action: $e');
  }

  Future<StudyNote> createNote({
    String? nodeId,
    String? questionId,
    String? practicalId,
    required String title,
    String content = '',
    String noteType = 'note',
    String? strokesJson,
  }) async {
    final note = await _repo.createNote(
      nodeId: nodeId,
      questionId: questionId,
      practicalId: practicalId,
      title: title,
      content: content,
      noteType: noteType,
      strokesJson: strokesJson,
    );
    _notes = [note, ..._notes];
    notifyListeners();
    return note;
  }

  Future<void> updateNote(StudyNote note) async {
    final idx = _notes.indexWhere((n) => n.id == note.id);
    final previous = idx != -1 ? _notes[idx] : null;
    final optimistic = note.copyWith(updatedAt: Formatters.nowIso());
    if (idx != -1) {
      _notes[idx] = optimistic;
      notifyListeners();
    }
    try {
      await _repo.updateNote(optimistic);
      if (idx == -1) {
        _notes = [optimistic, ..._notes];
        notifyListeners();
      }
    } catch (e) {
      if (idx != -1 && previous != null) {
        _notes[idx] = previous;
        notifyListeners();
      }
      _reportError('update note', e);
      rethrow;
    }
  }

  Future<void> softDeleteNote(String id) async {
    final idx = _notes.indexWhere((n) => n.id == id);
    StudyNote? removed;
    if (idx != -1) {
      removed = _notes.removeAt(idx);
      _deletedNotes = [
        removed.copyWith(deletedAt: Formatters.nowIso()),
        ..._deletedNotes,
      ];
      notifyListeners();
    }
    try {
      await _repo.softDeleteNote(id);
    } catch (e) {
      if (removed != null) await loadAll();
      _reportError('delete note', e);
    }
  }

  Future<void> restoreNote(String id) async {
    await _repo.restoreNote(id);
    await loadAll();
  }

  Future<void> permanentlyDeleteNote(String id) async {
    await _repo.permanentlyDeleteNote(id);
    await loadAll();
  }

  /// Imports a file into the local FINX Study Vault with SHA-256 duplicate prevention.
  /// Returns `(attachment, isDuplicate)`.
  Future<(AttachmentItem, bool)> importAttachment({
    required String sourcePath,
    required String folderRelPath,
    required String category,
    String? preferredFileName,
    String? nodeId,
    String? questionId,
    String? practicalId,
    String? noteId,
  }) async {
    final sha = await LocalStorageService.instance.computeSha256(sourcePath);
    final existing = await _repo.findBySha256(sha);
    if (existing != null) {
      return (existing, true);
    }
    final stored = await LocalStorageService.instance.importFile(
      sourcePath: sourcePath,
      folderRelPath: folderRelPath,
      preferredFileName: preferredFileName,
      knownSha256: sha,
    );
    final record = LocalStorageService.instance.buildAttachmentRecord(
      stored: stored,
      category: category,
      nodeId: nodeId,
      questionId: questionId,
      practicalId: practicalId,
      noteId: noteId,
    );
    await _repo.insertAttachment(record, enqueueSync: true);
    _attachments = [record, ..._attachments];
    _syncItems = await _repo.getAllSyncItems();
    notifyListeners();
    return (record, false);
  }

  /// Saves raw bytes (e.g., flattened annotated PNG copy) as a new Vault attachment.
  Future<AttachmentItem> saveBytesAsAttachment({
    required List<int> bytes,
    required String fileName,
    required String folderRelPath,
    required String category,
    String? nodeId,
    String? questionId,
    String? practicalId,
    String? noteId,
  }) async {
    final stored = await LocalStorageService.instance.saveBytes(
      bytes: bytes,
      fileName: fileName,
      folderRelPath: folderRelPath,
    );
    final record = LocalStorageService.instance.buildAttachmentRecord(
      stored: stored,
      category: category,
      nodeId: nodeId,
      questionId: questionId,
      practicalId: practicalId,
      noteId: noteId,
    );
    await _repo.insertAttachment(record, enqueueSync: true);
    _attachments = [record, ..._attachments];
    _syncItems = await _repo.getAllSyncItems();
    notifyListeners();
    return record;
  }

  Future<void> updateAttachment(
    AttachmentItem item, {
    bool enqueueSync = false,
  }) async {
    final idx = _attachments.indexWhere((a) => a.id == item.id);
    final previous = idx != -1 ? _attachments[idx] : null;
    final optimistic = item.copyWith(updatedAt: Formatters.nowIso());
    if (idx != -1) {
      _attachments[idx] = optimistic;
      notifyListeners();
    }
    try {
      await _repo.updateAttachment(optimistic, enqueueSync: enqueueSync);
      if (enqueueSync) {
        _syncItems = await _repo.getAllSyncItems();
        notifyListeners();
      }
    } catch (e) {
      if (idx != -1 && previous != null) {
        _attachments[idx] = previous;
        notifyListeners();
      }
      _reportError('update attachment', e);
      rethrow;
    }
  }

  Future<void> softDeleteAttachment(String id) async {
    final idx = _attachments.indexWhere((a) => a.id == id);
    AttachmentItem? removed;
    if (idx != -1) {
      removed = _attachments.removeAt(idx);
      _deletedAttachments = [
        removed.copyWith(deletedAt: Formatters.nowIso()),
        ..._deletedAttachments,
      ];
      notifyListeners();
    }
    try {
      await _repo.softDeleteAttachment(id);
    } catch (e) {
      if (removed != null) await loadAll();
      _reportError('delete file', e);
    }
  }

  Future<void> restoreAttachment(String id) async {
    await _repo.restoreAttachment(id);
    await loadAll();
  }

  Future<void> permanentlyDeleteAttachment(String id) async {
    final target =
        _deletedAttachments.where((a) => a.id == id).firstOrNull ??
        _attachments.where((a) => a.id == id).firstOrNull;
    await _repo.permanentlyDeleteAttachment(id);
    if (target != null && target.localPath.isNotEmpty) {
      try {
        final file = File(target.localPath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Non-fatal: DB record is already removed.
      }
    }
    await loadAll();
  }

  Future<void> queueBackupUpload({
    required String localPath,
    required String fileName,
    required String sha256,
  }) async {
    await _repo.enqueueBackupUpload(
      localPath: localPath,
      driveRelPath: 'Backups/$fileName',
      sha256: sha256,
    );
    _syncItems = await _repo.getAllSyncItems();
    notifyListeners();
  }

  /// Processes offline Google Drive sync queue with retry & conflict preservation.
  Future<void> runSyncNow() async {
    if (_syncing) return;
    if (!GoogleDriveService.instance.isSignedIn) {
      _syncMessage = 'Sign in to Google Drive first.';
      notifyListeners();
      return;
    }

    _syncing = true;
    _syncMessage = 'Syncing with My Drive/FINX Study Vault...';
    notifyListeners();

    final pending = await _repo.getPendingSyncItems();
    var okCount = 0;
    var conflictCount = 0;
    var failCount = 0;

    for (final item in pending) {
      await _repo.updateSyncQueueItem(id: item.id, status: 'in_progress');
      final res = await GoogleDriveService.instance.uploadQueuedItem(item);
      if (res.success) {
        if (res.conflictPreservedBoth) {
          conflictCount++;
          await _repo.updateSyncQueueItem(
            id: item.id,
            status: 'conflict',
            conflictDriveFileId: res.conflictDriveFileId,
            lastError: 'Both local and remote versions preserved in Drive.',
          );
          if (item.entityType == 'attachment') {
            await _repo.updateAttachmentSync(
              id: item.entityId,
              syncStatus: 'conflict',
              driveFileId: res.driveFileId,
            );
          }
        } else {
          okCount++;
          await _repo.updateSyncQueueItem(id: item.id, status: 'synced');
          if (item.entityType == 'attachment') {
            await _repo.updateAttachmentSync(
              id: item.entityId,
              syncStatus: 'synced',
              driveFileId: res.driveFileId,
            );
          }
        }
      } else {
        failCount++;
        await _repo.updateSyncQueueItem(
          id: item.id,
          status: 'failed',
          retryCount: item.retryCount + 1,
          lastError: res.error,
        );
        if (item.entityType == 'attachment') {
          await _repo.updateAttachmentSync(
            id: item.entityId,
            syncStatus: 'error',
          );
        }
      }
    }

    if (failCount == 0 && pending.isNotEmpty) {
      final ts = Formatters.nowIso();
      await _repo.setMeta('last_synced_at', ts);
      _lastSyncedAt = ts;
    }

    _syncing = false;
    if (pending.isEmpty) {
      _syncMessage = 'Everything is up to date.';
    } else {
      _syncMessage =
          'Synced $okCount · Conflicts preserved: $conflictCount · Failed: $failCount';
    }
    await loadAll();
  }
}
