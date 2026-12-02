import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/stores/data/store_repository.dart';
import 'package:grocery_scan/features/stores/domain/store.dart';
import 'package:grocery_scan/features/stores/domain/store_branch.dart';
import 'package:grocery_scan/features/stores/presentation/controllers/store_controller.dart';

class _MockStoreRepository implements StoreRepository {
  _MockStoreRepository({List<Store>? initialStores})
    : _stores = List<Store>.of(initialStores ?? const <Store>[]);

  final StreamController<List<Store>> _streamController =
      StreamController<List<Store>>.broadcast();
  final List<Store> _stores;
  final List<String> calls = <String>[];

  int _idCounter = 0;
  Object? nextError;
  DateTime now = DateTime(2026, 12, 3, 12);

  void emitStream(List<Store> stores) {
    _stores
      ..clear()
      ..addAll(stores);
    _streamController.add(List<Store>.unmodifiable(_stores));
  }

  void emitStreamError(Object error) {
    _streamController.addError(error);
  }

  Future<void> close() => _streamController.close();

  void _throwIfConfigured() {
    final Object? error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
  }

  @override
  Stream<List<Store>> watchStores() => _streamController.stream;

  @override
  Future<List<Store>> getAllStores() async {
    calls.add('getAllStores');
    _throwIfConfigured();
    return List<Store>.unmodifiable(_stores);
  }

  @override
  Future<Store?> getStore(String id) async {
    calls.add('getStore:$id');
    _throwIfConfigured();
    for (final Store store in _stores) {
      if (store.id == id) return store;
    }
    return null;
  }

  @override
  Future<Store> createStore({required String name, String? notes}) async {
    calls.add('createStore:$name');
    _throwIfConfigured();
    final String cleanName = Store.cleanName(name);
    final Store created = Store(
      id: 'store-${++_idCounter}',
      name: cleanName,
      notes: Store.cleanOptional(notes),
      createdAt: now,
      updatedAt: now,
    );
    _stores.add(created);
    return created;
  }

  @override
  Future<Store?> updateStore(
    String id, {
    required String name,
    String? notes,
  }) async {
    calls.add('updateStore:$id:$name');
    _throwIfConfigured();
    final String cleanName = Store.cleanName(name);
    final int index = _stores.indexWhere((Store s) => s.id == id);
    if (index == -1) return null;
    final Store updated = _stores[index].copyWith(
      name: cleanName,
      notes: Store.cleanOptional(notes),
      clearNotes: Store.cleanOptional(notes) == null,
      updatedAt: now,
    );
    _stores[index] = updated;
    return updated;
  }

  @override
  Future<bool> deleteStore(String id) async {
    calls.add('deleteStore:$id');
    _throwIfConfigured();
    final int before = _stores.length;
    _stores.removeWhere((Store s) => s.id == id);
    return _stores.length < before;
  }

  @override
  Future<StoreBranch> createBranch({
    required String storeId,
    required String branchName,
    String? address,
  }) async {
    calls.add('createBranch:$storeId:$branchName');
    _throwIfConfigured();
    final String cleanBranchName = StoreBranch.cleanBranchName(branchName);
    final int index = _stores.indexWhere((Store s) => s.id == storeId);
    if (index == -1) {
      throw ArgumentError.value(storeId, 'storeId', 'Unknown store');
    }
    final StoreBranch branch = StoreBranch(
      id: 'branch-${++_idCounter}',
      storeId: storeId,
      branchName: cleanBranchName,
      address: StoreBranch.cleanOptional(address),
      createdAt: now,
      updatedAt: now,
    );
    _stores[index] = _stores[index].copyWith(
      branches: <StoreBranch>[..._stores[index].branches, branch],
      updatedAt: now,
    );
    return branch;
  }

  @override
  Future<StoreBranch?> updateBranch(
    String id, {
    required String branchName,
    String? address,
  }) async {
    calls.add('updateBranch:$id:$branchName');
    _throwIfConfigured();
    final String cleanBranchName = StoreBranch.cleanBranchName(branchName);
    for (int i = 0; i < _stores.length; i++) {
      final List<StoreBranch> branches = _stores[i].branches;
      final int branchIndex = branches.indexWhere(
        (StoreBranch b) => b.id == id,
      );
      if (branchIndex != -1) {
        final StoreBranch updated = branches[branchIndex].copyWith(
          branchName: cleanBranchName,
          address: StoreBranch.cleanOptional(address),
          clearAddress: StoreBranch.cleanOptional(address) == null,
          updatedAt: now,
        );
        final List<StoreBranch> nextBranches = List<StoreBranch>.of(branches)
          ..[branchIndex] = updated;
        _stores[i] = _stores[i].copyWith(
          branches: nextBranches,
          updatedAt: now,
        );
        return updated;
      }
    }
    return null;
  }

  @override
  Future<bool> deleteBranch(String id) async {
    calls.add('deleteBranch:$id');
    _throwIfConfigured();
    for (int i = 0; i < _stores.length; i++) {
      final List<StoreBranch> branches = _stores[i].branches;
      if (branches.any((StoreBranch b) => b.id == id)) {
        _stores[i] = _stores[i].copyWith(
          branches: branches.where((StoreBranch b) => b.id != id).toList(),
          updatedAt: now,
        );
        return true;
      }
    }
    return false;
  }
}

void main() {
  group('StoreController', () {
    test('loadStores toggles loading state, populates stores, and notifies listeners', () async {
      final DateTime timestamp = DateTime(2026, 12, 3, 9);
      final Store initial = Store(
        id: 'store-seed',
        name: 'SM Supermarket',
        notes: 'Bulk shopping',
        branches: <StoreBranch>[
          StoreBranch(
            id: 'branch-seed',
            storeId: 'store-seed',
            branchName: 'SM City Cebu',
            address: 'NRA, Cebu City',
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        ],
        createdAt: timestamp,
        updatedAt: timestamp,
      );

      final _MockStoreRepository repository = _MockStoreRepository(
        initialStores: <Store>[initial],
      );
      addTearDown(repository.close);

      final StoreController controller = StoreController(
        repository: repository,
      );
      addTearDown(controller.dispose);

      final List<bool> loadingHistory = <bool>[];
      controller.addListener(() => loadingHistory.add(controller.isLoading));

      await controller.loadStores();

      expect(loadingHistory, <bool>[true, false]);
      expect(controller.isLoading, isFalse);
      expect(controller.error, isNull);
      expect(controller.stores, <Store>[initial]);
      expect(controller.storeById('store-seed'), initial);
      expect(controller.storeById('unknown'), isNull);
      expect(repository.calls, <String>['getAllStores']);
    });

    test(
      'handles store add, update, and delete actions and notifies listeners',
      () async {
        final _MockStoreRepository repository = _MockStoreRepository();
        addTearDown(repository.close);

        final StoreController controller = StoreController(
          repository: repository,
        );
        addTearDown(controller.dispose);

        int notifications = 0;
        controller.addListener(() => notifications++);

        final Store created = await controller.addStore(
          name: 'Metro Supermarket',
          notes: 'Near home',
        );
        expect(created.name, 'Metro Supermarket');
        expect(controller.stores, hasLength(1));
        expect(notifications, 1);

        final Store? updated = await controller.updateStore(
          created.id,
          name: 'Metro Fresh',
          notes: 'Updated note',
        );
        expect(updated?.name, 'Metro Fresh');
        expect(controller.stores.single.name, 'Metro Fresh');
        expect(controller.stores.single.notes, 'Updated note');
        expect(notifications, 2);

        // Unknown store update/delete returns null/false without spurious notification.
        expect(await controller.updateStore('missing', name: 'Nope'), isNull);
        expect(await controller.deleteStore('missing'), isFalse);
        expect(notifications, 2);

        final bool deleted = await controller.deleteStore(created.id);
        expect(deleted, isTrue);
        expect(controller.stores, isEmpty);
        expect(notifications, 3);
      },
    );

    test(
      'handles branch add, update, and delete actions and notifies listeners',
      () async {
        final _MockStoreRepository repository = _MockStoreRepository();
        addTearDown(repository.close);

        final StoreController controller = StoreController(
          repository: repository,
        );
        addTearDown(controller.dispose);

        final Store store = await controller.addStore(name: 'Robinsons');

        int notifications = 0;
        controller.addListener(() => notifications++);

        final StoreBranch branch = await controller.addBranch(
          storeId: store.id,
          branchName: 'Galleria',
          address: 'Cebu City',
        );
        expect(branch.storeId, store.id);
        expect(controller.storeById(store.id)?.branches, hasLength(1));
        expect(notifications, 1);

        final StoreBranch? updated = await controller.updateBranch(
          branch.id,
          branchName: 'Galleria Cebu',
          address: 'Gen. Maxilom Ave',
        );
        expect(updated?.branchName, 'Galleria Cebu');
        expect(
          controller.storeById(store.id)?.branches.single.branchName,
          'Galleria Cebu',
        );
        expect(
          controller.storeById(store.id)?.branches.single.address,
          'Gen. Maxilom Ave',
        );
        expect(notifications, 2);

        // Unknown branch returns null/false without notifying.
        expect(
          await controller.updateBranch('missing', branchName: 'None'),
          isNull,
        );
        expect(await controller.deleteBranch('missing'), isFalse);
        expect(notifications, 2);

        final bool deleted = await controller.deleteBranch(branch.id);
        expect(deleted, isTrue);
        expect(controller.storeById(store.id)?.branches, isEmpty);
        expect(notifications, 3);
      },
    );

    test('records and clears errors from repository failures', () async {
      final _MockStoreRepository repository = _MockStoreRepository();
      addTearDown(repository.close);

      final StoreController controller = StoreController(
        repository: repository,
      );
      addTearDown(controller.dispose);

      int notifications = 0;
      controller.addListener(() => notifications++);

      repository.nextError = StateError('Database unavailable');
      await expectLater(controller.loadStores(), throwsA(isA<StateError>()));
      expect(controller.isLoading, isFalse);
      expect(controller.error, contains('Database unavailable'));
      expect(notifications, 2); // loading=true, then finally loading=false

      controller.clearError();
      expect(controller.error, isNull);
      expect(notifications, 3);

      // Validation error on addStore records error and rethrows.
      await expectLater(
        controller.addStore(name: '   '),
        throwsA(isA<ArgumentError>()),
      );
      expect(controller.error, isNotNull);
      expect(notifications, 4);

      // Next successful mutation clears the error.
      await controller.addStore(name: 'Puregold');
      expect(controller.error, isNull);
      expect(controller.stores, hasLength(1));
    });

    test(
      'reacts to watchStores stream updates and stops after dispose',
      () async {
        final _MockStoreRepository repository = _MockStoreRepository();
        addTearDown(repository.close);

        final StoreController controller = StoreController(
          repository: repository,
        );

        int notifications = 0;
        controller.addListener(() => notifications++);

        final DateTime now = DateTime(2026, 12, 3, 13);
        repository.emitStream(<Store>[
          Store(id: 'live-1', name: 'Landers', createdAt: now, updatedAt: now),
        ]);
        await Future<void>.delayed(Duration.zero);

        expect(controller.stores, hasLength(1));
        expect(controller.stores.single.name, 'Landers');
        expect(notifications, 1);

        controller.dispose();

        // Emitting after dispose must not throw or notify.
        repository.emitStream(<Store>[]);
        await Future<void>.delayed(Duration.zero);
        expect(notifications, 1);
      },
    );
  });
}
