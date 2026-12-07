import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Record = Map<String, String>;

String today() => isoDay(DateTime.now());
String isoDay(DateTime day) => day.toIso8601String().substring(0, 10);
String dayOffset(int days) {
  final now = DateTime.now();
  return isoDay(DateTime(now.year, now.month, now.day + days));
}

String recordId() => DateTime.now().microsecondsSinceEpoch.toString();
String s(Record record, String field) => record[field] ?? '';
double n(Record record, String field) => double.tryParse(s(record, field)) ?? 0;
double sum(Iterable<Record> records, String field) =>
    records.fold(0, (total, record) => total + n(record, field));

class LocalData extends ChangeNotifier {
  LocalData(
    this.key,
    this.seed, {
    SharedPreferencesAsync? preferences,
    this.encode,
    this.decode,
  }) : preferences = preferences ?? SharedPreferencesAsync();

  final Future<String> Function(String)? encode, decode;

  final String key;
  final Map<String, List<Record>> Function() seed;
  final SharedPreferencesAsync preferences;
  Map<String, List<Record>> _tables = {};
  Future<void> _writes = Future.value();

  List<Record> rows(String table) => List.unmodifiable(
    (_tables[table] ?? []).map(Map<String, String>.unmodifiable),
  );
  String setting(String name, [String fallback = '']) =>
      rows('settings').firstOrNull?[name] ?? fallback;

  Future<void> load() async {
    final raw = await preferences.getString(key);
    if (raw == null) {
      _tables = seed();
    } else {
      final decoded = jsonDecode(
        decode == null ? raw : await decode!(raw),
      ) as Map<String, dynamic>;
      if (decoded['version'] != 1) {
        throw const FormatException('Unknown data version');
      }
      _tables = (decoded['tables'] as Map<String, dynamic>).map(
        (table, data) => MapEntry(
          table,
          (data as List)
              .map((entry) => Map<String, String>.from(entry as Map))
              .toList(),
        ),
      );
    }
    notifyListeners();
  }

  Future<void> _change(void Function(Map<String, List<Record>>) apply) {
    final operation = _writes.then((_) async {
      final next = Map<String, List<Record>>.of(_tables);
      apply(next);
      final raw = jsonEncode({'version': 1, 'tables': next});
      await preferences.setString(
        key,
        encode == null ? raw : await encode!(raw),
      );
      _tables = next;
      notifyListeners();
    });
    _writes = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> put(String table, Record record) => putAll(table, [record]);

  Future<void> putAll(String table, List<Record> records) =>
      putTables((_) => {table: records});

  Future<void> putTables(
    Map<String, List<Record>> Function(List<Record> Function(String)) updates,
  ) => _change((next) {
    final pending = updates(rows);
    for (final entry in pending.entries) {
      final index = {
        for (final row in next[entry.key] ?? <Record>[]) row['id']: row,
      };
      for (final record in entry.value) {
        final id = record['id'] ?? recordId();
        index[id] = Map.unmodifiable({...record, 'id': id});
      }
      next[entry.key] = index.values.toList();
    }
  });

  Future<void> remove(String table, String id) => _change((next) {
    next[table] = [...?next[table]?.where((row) => row['id'] != id)];
  });

  Future<void> set(String name, String value) => setAll({name: value});

  Future<void> setAll(Record settings) => _change((next) {
    next['settings'] = [
      {...?next['settings']?.firstOrNull, ...settings},
    ];
  });

  String export(String table) =>
      const JsonEncoder.withIndent('  ').convert(rows(table));
}
