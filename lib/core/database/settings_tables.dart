import 'package:drift/drift.dart';

/// Persisted key-value preferences stored locally in SQLite.
@DataClassName('AppSettingRow')
class AppSettings extends Table {
  TextColumn get settingKey => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {settingKey};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(setting_key)) > 0)',
  ];
}
