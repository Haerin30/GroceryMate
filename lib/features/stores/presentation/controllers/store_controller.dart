import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/store_repository.dart';
import '../../domain/store.dart';
import '../../domain/store_branch.dart';

/// Repository-backed [ChangeNotifier] for Store and Branch management.
///
/// Screens interact only with this controller and domain models, never Drift.
class StoreController extends ChangeNotifier {
  StoreController({required this.repository, bool watch = true}) {
    if (watch) {
      _storesSubscription = repository.watchStores().listen(
        (List<Store> stores) {
          _stores = List<Store>.of(stores);
          _error = null;
          _notify();
        },
        onError: (Object error) {
          _error = error.toString();
          _notify();
        },
      );
    }
  }

  final StoreRepository repository;
  StreamSubscription<List<Store>>? _storesSubscription;

  List<Store> _stores = <Store>[];
  bool _isLoading = false;
  String? _error;
  bool _disposed = false;

  /// All stores with their associated branches.
  List<Store> get stores => List<Store>.unmodifiable(_stores);

  /// Whether an explicit [loadStores] request is currently in flight.
  bool get isLoading => _isLoading;

  /// Most recent error message, or `null` when healthy.
  String? get error => _error;

  /// Finds a loaded store by [id], or `null` if absent.
  Store? storeById(String id) {
    for (final Store store in _stores) {
      if (store.id == id) return store;
    }
    return null;
  }

  /// Clears any displayed error message.
  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  /// Fetches all stores and their branches from the repository.
  Future<void> loadStores() async {
    _isLoading = true;
    _error = null;
    _notify();

    try {
      _stores = List<Store>.of(await repository.getAllStores());
    } catch (error) {
      _error = error.toString();
      rethrow;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  /// Creates a store, refreshes state, and notifies listeners.
  Future<Store> addStore({required String name, String? notes}) async {
    try {
      final Store created = await repository.createStore(
        name: name,
        notes: notes,
      );
      await _syncFromRepository();
      return created;
    } catch (error) {
      _recordError(error);
      rethrow;
    }
  }

  /// Updates an existing store, refreshes state, and notifies listeners.
  Future<Store?> updateStore(
    String id, {
    required String name,
    String? notes,
  }) async {
    try {
      final Store? updated = await repository.updateStore(
        id,
        name: name,
        notes: notes,
      );
      if (updated != null) {
        await _syncFromRepository();
      }
      return updated;
    } catch (error) {
      _recordError(error);
      rethrow;
    }
  }

  /// Deletes a store (and its child branches), refreshes state, and notifies.
  Future<bool> deleteStore(String id) async {
    try {
      final bool deleted = await repository.deleteStore(id);
      if (deleted) {
        await _syncFromRepository();
      }
      return deleted;
    } catch (error) {
      _recordError(error);
      rethrow;
    }
  }

  /// Creates a branch under [storeId], refreshes state, and notifies listeners.
  Future<StoreBranch> addBranch({
    required String storeId,
    required String branchName,
    String? address,
  }) async {
    try {
      final StoreBranch created = await repository.createBranch(
        storeId: storeId,
        branchName: branchName,
        address: address,
      );
      await _syncFromRepository();
      return created;
    } catch (error) {
      _recordError(error);
      rethrow;
    }
  }

  /// Updates an existing branch, refreshes state, and notifies listeners.
  Future<StoreBranch?> updateBranch(
    String id, {
    required String branchName,
    String? address,
  }) async {
    try {
      final StoreBranch? updated = await repository.updateBranch(
        id,
        branchName: branchName,
        address: address,
      );
      if (updated != null) {
        await _syncFromRepository();
      }
      return updated;
    } catch (error) {
      _recordError(error);
      rethrow;
    }
  }

  /// Deletes a branch, refreshes state, and notifies listeners.
  Future<bool> deleteBranch(String id) async {
    try {
      final bool deleted = await repository.deleteBranch(id);
      if (deleted) {
        await _syncFromRepository();
      }
      return deleted;
    } catch (error) {
      _recordError(error);
      rethrow;
    }
  }

  Future<void> _syncFromRepository() async {
    _stores = List<Store>.of(await repository.getAllStores());
    _error = null;
    _notify();
  }

  void _recordError(Object error) {
    _error = error.toString();
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _storesSubscription?.cancel();
    super.dispose();
  }
}
