import '../domain/store.dart';
import '../domain/store_branch.dart';

/// Persistence boundary for Store and Branch management.
///
/// UI and controllers talk only to this contract and never import Drift.
abstract class StoreRepository {
  /// Emits all stores with their associated branches whenever either changes.
  Stream<List<Store>> watchStores();

  /// Fetches all stores along with their associated branches.
  Future<List<Store>> getAllStores();

  /// Fetches a single store with its branches, or `null` when unknown.
  Future<Store?> getStore(String id);

  /// Creates a new store with a generated UUID and returns it.
  Future<Store> createStore({required String name, String? notes});

  /// Updates an existing store. Returns `null` when [id] does not exist.
  Future<Store?> updateStore(String id, {required String name, String? notes});

  /// Deletes a store and cascades to its child branches.
  /// Returns `true` if a row was removed.
  Future<bool> deleteStore(String id);

  /// Creates a new branch under [storeId] with a generated UUID.
  Future<StoreBranch> createBranch({
    required String storeId,
    required String branchName,
    String? address,
  });

  /// Updates an existing branch. Returns `null` when [id] does not exist.
  Future<StoreBranch?> updateBranch(
    String id, {
    required String branchName,
    String? address,
  });

  /// Deletes a branch. Returns `true` if a row was removed.
  Future<bool> deleteBranch(String id);
}
