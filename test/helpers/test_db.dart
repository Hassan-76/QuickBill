import 'dart:io';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Points sqflite at a fresh temp directory so each test file gets its own
/// empty quickbill.db. Without this, test files running in parallel share
/// (and race on) one database file that also persists between runs.
Future<void> useFreshTestDatabase() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final dir = await Directory.systemTemp.createTemp('quickbill_test_');
  await databaseFactory.setDatabasesPath(dir.path);
}
