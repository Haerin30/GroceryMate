import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/store_tables.dart';
import '../../../core/utils/id_generator.dart';
import '../domain/store.dart';
import '../domain/store_branch.dart';
import 'store_repository.dart';

/// Drift-backed offline-first implementation of [StoreRepository].
class DriftStoreRepository implements StoreRepository {
  DriftStoreRepository(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _database;
  final DateTime Function() _now;

  @override
  Stream<List<Store>> watchStores() => _storesJoinQuery().watch().map(_mapRows);

  @override
  Future<List<Store>> getAllStores() async =>
      _mapRows(await _storesJoinQuery().get());

  @override
  Future<Store?> getStore(String id) async {
    final List<Store> matches = _mapRows(
      await _storesJoinQuery(storeId: id).get(),
    );
    return matches.isEmpty ? null : matches.first;
  }

  @override
  Future<Store> createStore({required String name, String? notes}) async {
    final String cleanName = Store.cleanName(name);
    final String? cleanNotes = Store.cleanOptional(notes);

    return _database.transaction(() async {
      final DateTime now = _now().toUtc();
      final String id = IdGenerator.uuidV4();
      await _database
          .into(_database.stores)
          .insert(
            StoresCompanion.insert(
              id: id,
              name: cleanName,
              notes: Value(cleanNotes),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final Store? created = await getStore(id);
      if (created == null) {
        throw StateError('Store $id could not be read after creation');
      }
      return created;
    });
  }

  @override
  Future<Store?> updateStore(
    String id, {
    required String name,
    String? notes,
  }) async {
    final String cleanName = Store.cleanName(name);
    final String? cleanNotes = Store.cleanOptional(notes);

    return _database.transaction(() async {
      final StoreRow? existing = await _storeRow(id);
      if (existing == null) return null;

      final DateTime now = _now().toUtc();
      await (_database.update(
        _database.stores,
      )..where((Stores table) => table.id.equals(id))).write(
        StoresCompanion(
          name: Value(cleanName),
          notes: Value(cleanNotes),
          updatedAt: Value(now),
        ),
      );

      return getStore(id);
    });
  }

  @override
  Future<bool> deleteStore(String id) async {
    final int deleted = await (_database.delete(
      _database.stores,
    )..where((Stores table) => table.id.equals(id))).go();
    return deleted > 0;
  }

  @override
  Future<StoreBranch> createBranch({
    required String storeId,
    required String branchName,
    String? address,
  }) async {
    final String cleanBranchName = StoreBranch.cleanBranchName(branchName);
    final String? cleanAddress = StoreBranch.cleanOptional(address);

    return _database.transaction(() async {
      final StoreRow? parentStore = await _storeRow(storeId);
      if (parentStore == null) {
        throw ArgumentError.value(storeId, 'storeId', 'Unknown store');
      }

      final DateTime now = _now().toUtc();
      final String id = IdGenerator.uuidV4();
      await _database
          .into(_database.storeBranches)
          .insert(
            StoreBranchesCompanion.insert(
              id: id,
              storeId: storeId,
              branchName: cleanBranchName,
              address: Value(cleanAddress),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _touchStore(storeId, now);

      final StoreBranchRow? created = await _branchRow(id);
      if (created == null) {
        throw StateError('Store branch $id could not be read after creation');
      }
      return _mapBranch(created);
    });
  }

  @override
  Future<StoreBranch?> updateBranch(
    String id, {
    required String branchName,
    String? address,
  }) async {
    final String cleanBranchName = StoreBranch.cleanBranchName(branchName);
    final String? cleanAddress = StoreBranch.cleanOptional(address);

    return _database.transaction(() async {
      final StoreBranchRow? existing = await _branchRow(id);
      if (existing == null) return null;

      final DateTime now = _now().toUtc();
      await (_database.update(
        _database.storeBranches,
      )..where((StoreBranches table) => table.id.equals(id))).write(
        StoreBranchesCompanion(
          branchName: Value(cleanBranchName),
          address: Value(cleanAddress),
          updatedAt: Value(now),
        ),
      );
      await _touchStore(existing.storeId, now);

      final StoreBranchRow? updated = await _branchRow(id);
      return updated == null ? null : _mapBranch(updated);
    });
  }

  @override
  Future<bool> deleteBranch(String id) {
    return _database.transaction(() async {
      final StoreBranchRow? existing = await _branchRow(id);
      if (existing == null) return false;

      final int deleted = await (_database.delete(
        _database.storeBranches,
      )..where((StoreBranches table) => table.id.equals(id))).go();
      if (deleted > 0) {
        await _touchStore(existing.storeId, _now().toUtc());
      }
      return deleted > 0;
    });
  }

  JoinedSelectStatement<HasResultSet, dynamic> _storesJoinQuery({
    String? storeId,
  }) {
    final JoinedSelectStatement<HasResultSet, dynamic> query = _database
        .select(_database.stores)
        .join(<Join<HasResultSet, dynamic>>[
          leftOuterJoin(
            _database.storeBranches,
            _database.storeBranches.storeId.equalsExp(_database.stores.id),
          ),
        ]);
    if (storeId != null) {
      query.where(_database.stores.id.equals(storeId));
    }
    return query;
  }

  Future<StoreRow?> _storeRow(String id) => (_database.select(
    _database.stores,
  )..where((Stores table) => table.id.equals(id))).getSingleOrNull();

  Future<StoreBranchRow?> _branchRow(String id) => (_database.select(
    _database.storeBranches,
  )..where((StoreBranches table) => table.id.equals(id))).getSingleOrNull();

  Future<void> _touchStore(String storeId, DateTime nowUtc) =>
      (_database.update(_database.stores)
            ..where((Stores table) => table.id.equals(storeId)))
          .write(StoresCompanion(updatedAt: Value(nowUtc)));

  List<Store> _mapRows(List<TypedResult> rows) {
    final Map<String, StoreRow> storesById = <String, StoreRow>{};
    final Map<String, List<StoreBranch>> branchesByStore =
        <String, List<StoreBranch>>{};

    for (final TypedResult row in rows) {
      final StoreRow storeRow = row.readTable(_database.stores);
      storesById.putIfAbsent(storeRow.id, () => storeRow);
      final List<StoreBranch> branchList = branchesByStore.putIfAbsent(
        storeRow.id,
        () => <StoreBranch>[],
      );
      final StoreBranchRow? branchRow = row.readTableOrNull(
        _database.storeBranches,
      );
      if (branchRow != null) {
        branchList.add(_mapBranch(branchRow));
      }
    }

    final List<Store> stores = <Store>[
      for (final StoreRow storeRow in storesById.values)
        Store(
          id: storeRow.id,
          name: storeRow.name,
          notes: storeRow.notes,
          branches: List<StoreBranch>.unmodifiable(
            branchesByStore[storeRow.id]!..sort(_compareBranches),
          ),
          createdAt: storeRow.createdAt.toLocal(),
          updatedAt: storeRow.updatedAt.toLocal(),
        ),
    ]..sort(_compareStores);

    return List<Store>.unmodifiable(stores);
  }

  StoreBranch _mapBranch(StoreBranchRow row) => StoreBranch(
    id: row.id,
    storeId: row.storeId,
    branchName: row.branchName,
    address: row.address,
    createdAt: row.createdAt.toLocal(),
    updatedAt: row.updatedAt.toLocal(),
  );

  static int _compareStores(Store a, Store b) {
    final int byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  static int _compareBranches(StoreBranch a, StoreBranch b) {
    final int byName = a.branchName.toLowerCase().compareTo(
      b.branchName.toLowerCase(),
    );
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }
}
