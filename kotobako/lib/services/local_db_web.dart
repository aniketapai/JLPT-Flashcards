import 'local_db.dart';

Future<LocalDb> openPlatformDb() => PrefsDb.open();
