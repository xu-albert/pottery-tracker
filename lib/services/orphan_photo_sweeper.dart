import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;

import '../database/database.dart';
import 'photo_paths.dart';
import 'telemetry_service.dart';

/// Tracks local photo files created by `ImageService.processImage` that have
/// not yet been committed to SQLite by `PieceWriter` (or discarded on failure).
///
/// The ordering invariant is:
/// 1. Producer registers `(pieceId, photoId)` *before* creating the directory
///    or writing bytes to disk.
/// 2. Consumer commits the SQLite row (or discards the files on failure)
///    *before* calling [releasePendingPhoto].
///
/// When [OrphanPhotoSweeper] scans disk first, takes [snapshot] second, and
/// reads SQLite third, any live in-flight file observed on disk is guaranteed
/// to appear in either the snapshot or the SQLite query.
class InFlightPhotoTracker {
  /// Maps each pending `photoId` to the `pieceId` directory holding its files.
  final Map<String, String> _pendingPhotos = {};

  /// Reference count per `pieceId` so overlapping captures into the same piece
  /// directory keep it protected from empty-directory removal.
  final Map<String, int> _pieceCounts = {};

  void trackPendingPhoto(String pieceId, String photoId) {
    final existingPiece = _pendingPhotos[photoId];
    if (existingPiece == pieceId) return;
    if (existingPiece != null) {
      _decrementPiece(existingPiece);
    }
    _pendingPhotos[photoId] = pieceId;
    _pieceCounts[pieceId] = (_pieceCounts[pieceId] ?? 0) + 1;
  }

  void releasePendingPhoto(String pieceId, String photoId) {
    final trackedPiece = _pendingPhotos.remove(photoId);
    if (trackedPiece != null) {
      _decrementPiece(trackedPiece);
    } else if (_pieceCounts.containsKey(pieceId)) {
      // Nothing was tracked for photoId; leave piece count untouched.
    }
  }

  /// Idempotent release by [photoId] alone, used when discarding an
  /// [ImageResult] without an explicit `pieceId` parameter.
  void releasePhotoId(String photoId) {
    final trackedPiece = _pendingPhotos.remove(photoId);
    if (trackedPiece != null) {
      _decrementPiece(trackedPiece);
    }
  }

  bool isPieceProtected(String pieceId) => (_pieceCounts[pieceId] ?? 0) > 0;

  bool get isEmpty => _pendingPhotos.isEmpty;

  ({Set<String> relativePaths, Set<String> pieceIds}) snapshot() {
    final relativePaths = <String>{};
    for (final entry in _pendingPhotos.entries) {
      final photoId = entry.key;
      final pieceId = entry.value;
      relativePaths.add(PhotoPaths.relativeMainPath(pieceId, photoId));
      relativePaths.add(PhotoPaths.relativeThumbnailPath(pieceId, photoId));
    }
    return (
      relativePaths: relativePaths,
      pieceIds: Set<String>.of(_pieceCounts.keys),
    );
  }

  void _decrementPiece(String pieceId) {
    final next = (_pieceCounts[pieceId] ?? 0) - 1;
    if (next <= 0) {
      _pieceCounts.remove(pieceId);
    } else {
      _pieceCounts[pieceId] = next;
    }
  }
}

/// Summary of one [OrphanPhotoSweeper.sweep] pass.
class OrphanSweepResult {
  const OrphanSweepResult({
    this.deletedFiles = 0,
    this.deletedDirectories = 0,
    this.failedDeletes = 0,
    this.skipped = false,
  });

  final int deletedFiles;
  final int deletedDirectories;
  final int failedDeletes;
  final bool skipped;

  bool get hasFailures => failedDeletes > 0;
}

class _ScannedPieceDir {
  const _ScannedPieceDir({
    required this.directory,
    required this.pieceId,
    required this.candidates,
    required this.hasUnmanagedEntry,
  });

  final Directory directory;
  final String pieceId;
  final List<_CandidateFile> candidates;
  final bool hasUnmanagedEntry;
}

class _CandidateFile {
  const _CandidateFile({required this.file, required this.relativePath});

  final File file;
  final String relativePath;
}

/// Removes orphaned local JPEG and thumbnail files under `Documents/photos/`
/// that no longer belong to any active local photo row or in-flight capture,
/// along with piece directories left empty afterwards.
///
/// Safety properties:
/// - Only inspects managed `<photoId>.jpg` and `<photoId>_thumb.jpg` files
///   inside direct child directories of `Documents/photos/`.
/// - Never touches files outside `Documents/photos/`, symlinks, hidden files,
///   non-JPEG files, or `.tmp` atomic-write staging files.
/// - Scans disk first, snapshots [inFlightTracker] second, and queries SQLite
///   third so a concurrent capture or download cannot race into deletion.
/// - Removes empty piece directories with `recursive: false` (`rmdir`), so a
///   file written concurrently into the directory cannot be removed.
/// - Swallows I/O errors per entry, records [hasPendingCleanup], and retries
///   on the next pass without crashing or blocking the UI.
class OrphanPhotoSweeper {
  /// Persisted while a recovered device keeps restored photo files for a cloud
  /// re-pull (`LocalDatabaseBootstrap.redownloadFromCloud`). Cleared once a
  /// sync completes, the user starts fresh/unlocks, or local data is wiped.
  static const deferSweepUntilSyncKey = 'deferOrphanPhotoSweepUntilSync';

  /// Process-wide instance shared between startup (`main.dart`), Riverpod
  /// providers, and lifecycle resume hooks.
  static final OrphanPhotoSweeper shared = OrphanPhotoSweeper();

  OrphanPhotoSweeper({
    InFlightPhotoTracker? inFlightTracker,
    TelemetryService? telemetry,
    Future<void> Function(File file)? deleteFile,
    Future<void> Function(Directory directory)? deleteDirectory,
  }) : inFlightTracker = inFlightTracker ?? InFlightPhotoTracker(),
       _telemetry = telemetry ?? TelemetryService.shared,
       _deleteFile = deleteFile ?? _defaultDeleteFile,
       _deleteDirectory = deleteDirectory ?? _defaultDeleteDirectory;

  final InFlightPhotoTracker inFlightTracker;
  final TelemetryService _telemetry;
  final Future<void> Function(File file) _deleteFile;
  final Future<void> Function(Directory directory) _deleteDirectory;

  Future<void>? _activeSweep;
  bool _hasPendingCleanup = false;
  int _cleanupVersion = 0;
  int _pauseCount = 0;

  /// True when a local photo file deletion or previous sweep encountered a
  /// failure and should be retried on the next opportunity (e.g., app resume,
  /// post-sync, or startup).
  bool get hasPendingCleanup => _hasPendingCleanup;

  /// True while a destructive local operation (such as a local-data wipe) has
  /// paused orphan sweeps.
  bool get isPaused => _pauseCount > 0;

  /// Marks that local photo cleanup failed and should be retried on the next
  /// sweep opportunity.
  void markPendingCleanup() {
    _cleanupVersion++;
    _hasPendingCleanup = true;
  }

  /// Clears [hasPendingCleanup] once a full local-photo wipe removes
  /// `Documents/photos/`.
  void clearPendingCleanup() {
    _hasPendingCleanup = false;
  }

  /// Pauses new orphan sweeps, signals any in-flight sweep to abort at its next
  /// checkpoint, waits for it to unwind, runs [action], and resumes sweeps
  /// afterwards.
  Future<T> pauseDuring<T>(Future<T> Function() action) async {
    _pauseCount++;
    try {
      final active = _activeSweep;
      if (active != null) {
        await active;
      }
      return await action();
    } finally {
      _pauseCount--;
    }
  }

  bool _shouldStop(bool Function()? shouldAbort) =>
      _pauseCount > 0 || shouldAbort?.call() == true;

  void _recordSweepOutcome({
    required int startedVersion,
    required int failedDeletes,
  }) {
    if (failedDeletes > 0) {
      _hasPendingCleanup = true;
    } else if (_cleanupVersion == startedVersion) {
      _hasPendingCleanup = false;
    }
  }

  static Future<void> _defaultDeleteFile(File file) => file.delete();

  static Future<void> _defaultDeleteDirectory(Directory directory) =>
      directory.delete(recursive: false);

  /// Runs a serialized orphan-file sweep. Concurrent callers queue behind any
  /// active pass so two sweeps never race on the same directory entries.
  /// Never throws.
  Future<OrphanSweepResult> sweep({
    required AppDatabase db,
    required PhotoPaths photoPaths,
    bool Function()? shouldAbort,
  }) {
    if (_pauseCount > 0) {
      return Future.value(const OrphanSweepResult(skipped: true));
    }
    final completer = Completer<OrphanSweepResult>();
    final previous = _activeSweep;
    Future<void> run() async {
      OrphanSweepResult result;
      try {
        result = await _runSweep(
          db: db,
          photoPaths: photoPaths,
          shouldAbort: shouldAbort,
        );
      } catch (e) {
        debugPrint('OrphanPhotoSweeper: unexpected sweep failure: $e');
        _hasPendingCleanup = true;
        unawaited(
          _telemetry.logBreadcrumb('photo.orphan_sweep_failed', error: e),
        );
        result = const OrphanSweepResult(failedDeletes: 1);
      }
      completer.complete(result);
    }

    late final Future<void> current;
    current = (previous == null ? run() : previous.then((_) => run()))
        .whenComplete(() {
          if (identical(_activeSweep, current)) {
            _activeSweep = null;
          }
        });
    _activeSweep = current;
    return completer.future;
  }

  Future<OrphanSweepResult> _runSweep({
    required AppDatabase db,
    required PhotoPaths photoPaths,
    bool Function()? shouldAbort,
  }) async {
    final startedVersion = _cleanupVersion;
    final docsPath = photoPaths.documentsPath;
    if (docsPath == null || docsPath.isEmpty) {
      return const OrphanSweepResult(skipped: true);
    }
    if (_shouldStop(shouldAbort)) {
      return const OrphanSweepResult(skipped: true);
    }

    final photosRootPath = p.normalize(p.absolute(p.join(docsPath, 'photos')));
    final rootType = await FileSystemEntity.type(
      photosRootPath,
      followLinks: false,
    );
    if (_shouldStop(shouldAbort)) {
      return const OrphanSweepResult(skipped: true);
    }
    if (rootType == FileSystemEntityType.notFound) {
      _recordSweepOutcome(startedVersion: startedVersion, failedDeletes: 0);
      return const OrphanSweepResult();
    }
    if (rootType != FileSystemEntityType.directory) {
      // Never follow symlinks or touch an unexpected non-directory at photos/.
      return const OrphanSweepResult(skipped: true);
    }

    final photosRoot = Directory(photosRootPath);
    final scannedDirs = <_ScannedPieceDir>[];
    var failedDeletes = 0;

    // Phase 1: Scan disk first (non-recursive beyond photos/<pieceId>/<file>,
    // never following symlinks).
    try {
      await for (final entity in photosRoot.list(followLinks: false)) {
        if (_shouldStop(shouldAbort)) {
          return const OrphanSweepResult(skipped: true);
        }
        if (entity is! Directory) {
          // Leave files and symlinks directly inside Documents/photos/ alone.
          continue;
        }
        final normalizedDirPath = p.normalize(p.absolute(entity.path));
        if (!p.isWithin(photosRootPath, normalizedDirPath)) {
          continue;
        }
        final pieceId = p.basename(normalizedDirPath);
        if (pieceId.isEmpty ||
            pieceId.startsWith('.') ||
            pieceId == '..' ||
            pieceId.contains('/') ||
            pieceId.contains('\\')) {
          continue;
        }

        final candidates = <_CandidateFile>[];
        var hasUnmanagedEntry = false;
        try {
          await for (final child in entity.list(followLinks: false)) {
            if (_shouldStop(shouldAbort)) {
              return const OrphanSweepResult(skipped: true);
            }
            if (child is! File) {
              // Preserve nested subdirectories and symlinks untouched.
              hasUnmanagedEntry = true;
              continue;
            }
            final normalizedFilePath = p.normalize(p.absolute(child.path));
            if (!p.isWithin(normalizedDirPath, normalizedFilePath)) {
              hasUnmanagedEntry = true;
              continue;
            }
            final fileName = p.basename(normalizedFilePath);
            if (_isManagedPhotoFileName(fileName)) {
              candidates.add(
                _CandidateFile(
                  file: child,
                  relativePath: 'photos/$pieceId/$fileName',
                ),
              );
            } else {
              hasUnmanagedEntry = true;
            }
          }
        } on PathNotFoundException {
          // Piece directory was removed concurrently; nothing left to sweep.
          continue;
        } catch (e) {
          failedDeletes++;
          debugPrint('OrphanPhotoSweeper: could not list piece directory: $e');
          continue;
        }

        scannedDirs.add(
          _ScannedPieceDir(
            directory: entity,
            pieceId: pieceId,
            candidates: candidates,
            hasUnmanagedEntry: hasUnmanagedEntry,
          ),
        );
      }
    } on PathNotFoundException {
      if (_shouldStop(shouldAbort)) {
        return const OrphanSweepResult(skipped: true);
      }
      _recordSweepOutcome(startedVersion: startedVersion, failedDeletes: 0);
      return const OrphanSweepResult();
    } catch (e) {
      debugPrint('OrphanPhotoSweeper: could not list photos root: $e');
      _hasPendingCleanup = true;
      unawaited(
        _telemetry.logBreadcrumb('photo.orphan_sweep_list_failed', error: e),
      );
      return const OrphanSweepResult(failedDeletes: 1);
    }

    if (_shouldStop(shouldAbort)) {
      return const OrphanSweepResult(skipped: true);
    }

    if (scannedDirs.isEmpty) {
      _recordSweepOutcome(
        startedVersion: startedVersion,
        failedDeletes: failedDeletes,
      );
      return OrphanSweepResult(failedDeletes: failedDeletes);
    }

    // Phase 2: Snapshot in-flight captures *before* reading SQLite.
    final inFlight = inFlightTracker.snapshot();

    if (_shouldStop(shouldAbort)) {
      return const OrphanSweepResult(skipped: true);
    }

    // Phase 3: Query all photo rows (including Recently Deleted) from SQLite so
    // trashed photos stay intact on disk during their 30-day recovery window.
    final List<Photo> activePhotos;
    try {
      activePhotos = await db.photosDao.getAllPhotos(includeTrashed: true);
    } catch (e) {
      debugPrint('OrphanPhotoSweeper: could not read active photos: $e');
      _hasPendingCleanup = true;
      unawaited(
        _telemetry.logBreadcrumb('photo.orphan_sweep_db_failed', error: e),
      );
      return OrphanSweepResult(failedDeletes: failedDeletes + 1);
    }

    if (_shouldStop(shouldAbort)) {
      return const OrphanSweepResult(skipped: true);
    }

    final activeRelativePaths = <String>{};
    final activePieceIds = <String>{};
    for (final photo in activePhotos) {
      activePieceIds.add(photo.pieceId);
      activeRelativePaths.add(
        PhotoPaths.relativeMainPath(photo.pieceId, photo.id),
      );
      activeRelativePaths.add(
        PhotoPaths.relativeThumbnailPath(photo.pieceId, photo.id),
      );
      final extractedLocal = PhotoPaths.extractRelativePath(photo.localPath);
      if (extractedLocal != null) {
        activeRelativePaths.add(extractedLocal);
      }
      final thumbPath = photo.thumbnailPath;
      if (thumbPath != null) {
        final extractedThumb = PhotoPaths.extractRelativePath(thumbPath);
        if (extractedThumb != null) {
          activeRelativePaths.add(extractedThumb);
        }
      }
    }

    // Phase 4: Delete orphaned managed photo files, then remove newly-empty
    // piece directories non-recursively.
    var deletedFiles = 0;
    var deletedDirectories = 0;

    OrphanSweepResult abortPhase4() {
      if (_pauseCount == 0 || failedDeletes > 0) {
        _hasPendingCleanup = true;
      }
      return OrphanSweepResult(
        deletedFiles: deletedFiles,
        deletedDirectories: deletedDirectories,
        failedDeletes: failedDeletes,
        skipped: true,
      );
    }

    for (final pieceDir in scannedDirs) {
      if (_shouldStop(shouldAbort)) {
        return abortPhase4();
      }

      var keptAny = pieceDir.hasUnmanagedEntry;

      for (final candidate in pieceDir.candidates) {
        if (_shouldStop(shouldAbort)) {
          return abortPhase4();
        }
        if (activeRelativePaths.contains(candidate.relativePath) ||
            inFlight.relativePaths.contains(candidate.relativePath)) {
          keptAny = true;
          continue;
        }
        final normalizedCandidate = p.normalize(
          p.absolute(candidate.file.path),
        );
        if (!p.isWithin(photosRootPath, normalizedCandidate)) {
          keptAny = true;
          continue;
        }

        try {
          await _deleteFile(candidate.file);
          deletedFiles++;
        } on PathNotFoundException {
          // Already removed concurrently.
        } catch (e) {
          failedDeletes++;
          keptAny = true;
          debugPrint('OrphanPhotoSweeper: failed to delete orphan file: $e');
        }
      }

      if (!keptAny &&
          !activePieceIds.contains(pieceDir.pieceId) &&
          !inFlight.pieceIds.contains(pieceDir.pieceId) &&
          !inFlightTracker.isPieceProtected(pieceDir.pieceId)) {
        if (_shouldStop(shouldAbort)) {
          return abortPhase4();
        }
        try {
          await _deleteDirectory(pieceDir.directory);
          deletedDirectories++;
        } on PathNotFoundException {
          // Already removed concurrently.
        } catch (e) {
          // If a file raced into the directory before rmdir, the directory is
          // legitimately non-empty and must stay without counting as failure.
          var racedNonEmpty = false;
          try {
            if (pieceDir.directory.existsSync()) {
              racedNonEmpty = pieceDir.directory
                  .listSync(followLinks: false)
                  .isNotEmpty;
            }
          } catch (_) {}
          if (!racedNonEmpty) {
            failedDeletes++;
            debugPrint(
              'OrphanPhotoSweeper: failed to delete empty piece directory: $e',
            );
          }
        }
      }
    }

    _recordSweepOutcome(
      startedVersion: startedVersion,
      failedDeletes: failedDeletes,
    );

    if (deletedFiles > 0 || deletedDirectories > 0 || failedDeletes > 0) {
      unawaited(
        _telemetry.logBreadcrumb(
          'photo.orphan_sweep',
          attributes: {
            'deleted_files': '$deletedFiles',
            'deleted_dirs': '$deletedDirectories',
            'failed': '$failedDeletes',
          },
        ),
      );
    }

    return OrphanSweepResult(
      deletedFiles: deletedFiles,
      deletedDirectories: deletedDirectories,
      failedDeletes: failedDeletes,
    );
  }

  /// Recognizes managed photo files (`<photoId>.jpg` and `<photoId>_thumb.jpg`)
  /// while rejecting hidden files, `.tmp` atomic-write staging files, and any
  /// non-JPEG files.
  static bool _isManagedPhotoFileName(String fileName) {
    if (fileName.isEmpty || fileName.startsWith('.')) return false;
    if (fileName.endsWith('_thumb.jpg')) {
      return fileName.length > '_thumb.jpg'.length;
    }
    if (fileName.endsWith('.jpg')) {
      return fileName.length > '.jpg'.length;
    }
    return false;
  }
}
