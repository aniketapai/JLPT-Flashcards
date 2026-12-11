import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'local_db.dart';

Future<LocalDb> openPlatformDb() async {
  try {
    final dir = await getApplicationSupportDirectory();
    return FileDb(File('${dir.path}${Platform.pathSeparator}kotobako-db.json'), legacy: await PrefsDb.open());
  } catch (_) {
    // no path_provider (e.g. under `flutter test`): fall back to preferences
    return PrefsDb.open();
  }
}

/// The database as a JSON file. Writes go to a temporary file that then replaces the real one, so a
/// crash or a killed app never leaves half a file; the previous version is kept as `.bak`.
class FileDb implements LocalDb {
  final File file;
  final LocalDb? legacy; // where older versions of the app kept their data
  FileDb(this.file, {this.legacy});

  Future<void> _last = Future.value();

  File get _tmp => File('${file.path}.tmp');
  File get _bak => File('${file.path}.bak');

  @override
  Future<String?> read() async {
    for (final f in [file, _bak]) {
      try {
        if (await f.exists()) {
          final s = await f.readAsString();
          if (jsonDecode(s) is Map) return s; // a damaged file throws here and the backup is tried
        }
      } catch (_) {
        // unreadable: try the backup
      }
    }
    return legacy?.read();
  }

  @override
  Future<void> write(String json) {
    // chain the writes, so they land in the order they were made
    return _last = _last.then((_) async {
      try {
        await file.parent.create(recursive: true);
        await _tmp.writeAsString(json, flush: true);
        if (await file.exists()) await file.copy(_bak.path);
        await _tmp.rename(file.path);
      } catch (_) {
        // disk full or similar: the next save tries again
      }
    });
  }

  @override
  String get location => file.path;
}
