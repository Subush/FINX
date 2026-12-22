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
  List<SyncQueueItem> _syncItems = [];
  String? _lastSyncedAt;
  bool _syncing = false;
  String? _syncMessage;
  bool _loading = false;

  List<StudyNote> get notes => _notes;
  List<StudyNote> get deletedNotes => _deletedNotes;
  List<AttachmentItem> get attachments => _attachments;
  List<SyncQueueItem> get syncItems => _syncItems;
  String? get lastSyncedAt => _lastSyncedAt;
  bool get syncing => _syncing;
  String? get syncMessage => _syncMessage;
  bool get loading => _loading;

  int get pendingSyncCount =>
      _syncItems.where((i) => i.status == 'pending' || i.status == 'failed').length;
  int get conflictCount =>
      _syncItems.where((i) => i.status == 'conflict').length;

  List<StudyNote> notesForNode(String nodeId) =>
      _notes.where((n) => n.nodeId == nodeId).toList();
  List<AttachmentItem> attachmentsForNode(String nodeId) =>
      _attachments.where((a) => a.nodeId == nodeId).toList();

  Future<void> loadAll() async {
    _loading = true;
    notifyListeners();
    _notes = await _repo.getAllNotes();
    _deletedNotes = await _repo.getDeletedNotes();
    _attachments = await _repo.getAllAttachments();
    _syncItems = await _repo.getAllSyncItems();
    _lastSyncedAt = await _repo.getMeta('last_synced_at');
    _loading = false;
    notifyListeners();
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
    await loadAll();
    return note;
  }

  Future<void> updateNote(StudyNote note) async {
    await _repo.updateNote(note);
    final idx = _notes.indexWhere((n) => n.id == note.id);
    if (idx != -1) {
      _notes[idx] = note.copyWith(updatedAt: Formatters.nowIso());
      notifyListeners();
    } else {
      await loadAll();
    }
  }

  Future<void> softDeleteNote(String id) async {
    await _repo.softDeleteNote(id);
    await loadAll();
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
    final stored = await LocalStorageService.instance.importFile(
      sourcePath: sourcePath,
      folderRelPath: folderRelPath,
      preferredFileName: preferredFileName,
    );
    final existing = await _repo.findBySha256(stored.sha256);
    if (existing != null) {
      return (existing, true);
    }
    final record = LocalStorageService.instance.buildAttachmentRecord(
      stored: stored,
      category: category,
      nodeId: nodeId,
      questionId: questionId,
      practicalId: practicalId,
      noteId: noteId,
    );
    await _repo.insertAttachment(record, enqueueSync: true);
    await loadAll();
    return (record, false);
  }

  Future<void> softDeleteAttachment(String id) async {
    await _repo.softDeleteAttachment(id);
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
    await loadAll();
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
          await _repo.updateAttachmentSync(id: item.entityId, syncStatus: 'error');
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
      _syncMessage = 'Synced $okCount · Conflicts preserved: $conflictCount · Failed: $failCount';
    }
    await loadAll();
  }
}
