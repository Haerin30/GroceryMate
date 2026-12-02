import 'package:drift/drift.dart';

/// Store brands or chains managed offline by the user.
@DataClassName('StoreRow')
@TableIndex(name: 'stores_name', columns: {#name})
@TableIndex(name: 'stores_updated_at', columns: {#updatedAt})
class Stores extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(name)) > 0)',
  ];
}

/// Physical branches belonging to a store.
///
/// Deleting a parent [Stores] row cascades to its child branches.
@DataClassName('StoreBranchRow')
@TableIndex(name: 'store_branches_store_id', columns: {#storeId})
@TableIndex(name: 'store_branches_branch_name', columns: {#branchName})
@TableIndex(name: 'store_branches_updated_at', columns: {#updatedAt})
class StoreBranches extends Table {
  TextColumn get id => text()();
  TextColumn get storeId =>
      text().references(Stores, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchName => text()();
  TextColumn get address => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(branch_name)) > 0)',
  ];
}
