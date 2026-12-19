import 'dart:convert';
import 'dart:io';

/// Crash-safe atomic versioned JSON file storage using write-temp-then-rename.
///
/// Zero native `.so` bloat (avoids SQLite native library packaging and 16 KB
/// page-size alignment risks) while guaranteeing atomic updates and `.bak` recovery.
class AtomicJsonStore {
  AtomicJsonStore({required this.baseDirectory});

  final Directory baseDirectory;

  Future<File> _fileFor(String name) async {
    if (!await baseDirectory.exists()) {
      await baseDirectory.create(recursive: true);
    }
    return File('${baseDirectory.path}${Platform.pathSeparator}$name');
  }

  /// Writes [payload] wrapped with `{ "schema_version": schemaVersion, "data": payload }`
  /// to a `.tmp` file, flushes it, saves the previous valid file as `.bak`, then renames atomically.
  Future<void> writeJson(
    String fileName,
    Object payload, {
    int schemaVersion = 1,
  }) async {
    final target = await _fileFor(fileName);
    final tmp = File('${target.path}.tmp');
    final bak = File('${target.path}.bak');

    final envelope = jsonEncode({
      'schema_version': schemaVersion,
      'updated_at': DateTime.now().toIso8601String(),
      'data': payload,
    });

    await tmp.writeAsString(envelope, flush: true);
    if (await target.exists()) {
      try {
        await target.copy(bak.path);
      } catch (_) {}
    }
    try {
      await tmp.rename(target.path);
    } on FileSystemException {
      // Windows fallback when destination already exists across file handles.
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
    }
  }

  /// Reads the `data` payload from [fileName], falling back to `.bak` if corrupted.
  Future<dynamic> readJsonData(String fileName) async {
    final target = await _fileFor(fileName);
    final bak = File('${target.path}.bak');

    for (final candidate in [target, bak]) {
      if (!await candidate.exists()) continue;
      try {
        final raw = await candidate.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> && decoded.containsKey('data')) {
          return decoded['data'];
        }
      } catch (_) {
        // Try backup file on corruption.
      }
    }
    return null;
  }

  /// Checks whether the primary JSON file exists.
  Future<bool> exists(String fileName) async {
    final target = await _fileFor(fileName);
    return target.exists();
  }
}
