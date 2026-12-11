import 'package:shared_preferences/shared_preferences.dart';

import 'local_db_io.dart' if (dart.library.js_interop) 'local_db_web.dart' as platform;

/// Where the app keeps everything it saves (settings, progress, collections, the open session) as one
/// JSON document.
///
/// * Android, iOS, desktop: a file, `kotobako-db.json`, in the app's support folder ([FileDb]).
/// * Web: the browser's local storage ([PrefsDb]).
abstract class LocalDb {
  /// The saved document, or null when nothing was saved yet.
  Future<String?> read();

  /// Replaces the saved document. Writes happen in order; a newer one never loses to an older one.
  Future<void> write(String json);

  /// Where the data lives, for the about box.
  String get location;

  /// Set by tests to use a particular database.
  static LocalDb? override;

  static Future<LocalDb> open() async => override ?? await platform.openPlatformDb();
}

/// shared_preferences (local storage on the web). Also what the app used before the file database, so
/// [FileDb] reads it once to carry old progress over.
class PrefsDb implements LocalDb {
  static const key = 'kotobako.v1';
  final SharedPreferences prefs;
  PrefsDb(this.prefs);

  static Future<PrefsDb> open() async => PrefsDb(await SharedPreferences.getInstance());

  @override
  Future<String?> read() async => prefs.getString(key);

  @override
  Future<void> write(String json) => prefs.setString(key, json);

  @override
  String get location => 'browser storage';
}
