import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/stores/data/drift_store_repository.dart';
import 'package:grocery_scan/features/stores/domain/store.dart';
import 'package:grocery_scan/features/stores/domain/store_branch.dart';

final RegExp _uuidV4Pattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

({
  AppDatabase database,
  DriftStoreRepository repository,
  void Function(DateTime) setNow,
})
openRepository() {
  DateTime currentNow = DateTime(2026, 12, 3, 9);
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  final DriftStoreRepository repository = DriftStoreRepository(
    database,
    now: () => currentNow,
  );
  return (
    database: database,
    repository: repository,
    setNow: (DateTime value) => currentNow = value,
  );
}

void main() {
  group('DriftStoreRepository', () {
    test('creates, reads, updates, and deletes stores with UUIDs', () async {
      final opened = openRepository();
      final DriftStoreRepository repository = opened.repository;

      expect(await repository.getAllStores(), isEmpty);

      final Store created = await repository.createStore(
        name: '  SM Supermarket  ',
        notes: '  Main weekly chain  ',
      );
      expect(created.id, matches(_uuidV4Pattern));
      expect(created.name, 'SM Supermarket');
      expect(created.notes, 'Main weekly chain');
      expect(created.branches, isEmpty);
      expect(created.createdAt, DateTime(2026, 12, 3, 9));
      expect(created.updatedAt, DateTime(2026, 12, 3, 9));

      final Store? fetched = await repository.getStore(created.id);
      expect(fetched, created);

      opened.setNow(DateTime(2026, 12, 3, 10, 30));
      final Store? updated = await repository.updateStore(
        created.id,
        name: 'SM Hypermarket',
        notes: '   ',
      );
      expect(updated, isNotNull);
      expect(updated!.id, created.id);
      expect(updated.name, 'SM Hypermarket');
      expect(updated.notes, isNull);
      expect(updated.createdAt, DateTime(2026, 12, 3, 9));
      expect(updated.updatedAt, DateTime(2026, 12, 3, 10, 30));

      expect(
        await repository.updateStore('missing-id', name: 'Ignored'),
        isNull,
      );
      expect(await repository.deleteStore('missing-id'), isFalse);

      expect(await repository.deleteStore(created.id), isTrue);
      expect(await repository.getStore(created.id), isNull);
      expect(await repository.getAllStores(), isEmpty);
    });

    test(
      'rejects blank store and branch names and unknown parent store',
      () async {
        final DriftStoreRepository repository = openRepository().repository;
        final Store store = await repository.createStore(name: 'Metro');

        await expectLater(
          repository.createStore(name: '   '),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          repository.updateStore(store.id, name: ''),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          repository.createBranch(storeId: store.id, branchName: '   '),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          repository.createBranch(
            storeId: 'non-existent-store',
            branchName: 'Ayala',
          ),
          throwsA(isA<ArgumentError>()),
        );
      },
    );

    test('manages branches, fetches stores with grouped branches, and cascades store deletion', () async {
      final opened = openRepository();
      final DriftStoreRepository repository = opened.repository;

      final Store robinsons = await repository.createStore(
        name: 'Robinsons Supermarket',
      );
      final Store landers = await repository.createStore(
        name: 'Landers Superstore',
      );
      final Store puregold = await repository.createStore(name: 'Puregold');

      opened.setNow(DateTime(2026, 12, 3, 9, 15));
      final StoreBranch galleria = await repository.createBranch(
        storeId: robinsons.id,
        branchName: '  Galleria Cebu  ',
        address: '  Gen. Maxilom Ave, Cebu City  ',
      );
      final StoreBranch fuente = await repository.createBranch(
        storeId: robinsons.id,
        branchName: 'Fuente',
        address: '   ',
      );
      final StoreBranch landersCebu = await repository.createBranch(
        storeId: landers.id,
        branchName: 'Cebu Business Park',
        address: '23 Minore Park, Cebu City',
      );

      expect(galleria.id, matches(_uuidV4Pattern));
      expect(galleria.storeId, robinsons.id);
      expect(galleria.branchName, 'Galleria Cebu');
      expect(galleria.address, 'Gen. Maxilom Ave, Cebu City');
      expect(fuente.address, isNull);

      // getAllStores returns stores sorted alphabetically with branches sorted alphabetically.
      final List<Store> all = await repository.getAllStores();
      expect(all.map((Store s) => s.name), <String>[
        'Landers Superstore',
        'Puregold',
        'Robinsons Supermarket',
      ]);
      expect(all[0].branches.map((StoreBranch b) => b.branchName), <String>[
        'Cebu Business Park',
      ]);
      expect(all[1].branches, isEmpty);
      expect(all[2].branches.map((StoreBranch b) => b.branchName), <String>[
        'Fuente',
        'Galleria Cebu',
      ]);

      // Update a branch and confirm parent store updatedAt refreshes.
      opened.setNow(DateTime(2026, 12, 3, 11));
      final StoreBranch? updatedBranch = await repository.updateBranch(
        fuente.id,
        branchName: 'Fuente Osmena',
        address: 'Osmena Blvd, Cebu City',
      );
      expect(updatedBranch, isNotNull);
      expect(updatedBranch!.branchName, 'Fuente Osmena');
      expect(updatedBranch.address, 'Osmena Blvd, Cebu City');
      expect(updatedBranch.updatedAt, DateTime(2026, 12, 3, 11));
      expect(
        (await repository.getStore(robinsons.id))!.updatedAt,
        DateTime(2026, 12, 3, 11),
      );

      expect(
        await repository.updateBranch('missing-branch', branchName: 'Ignored'),
        isNull,
      );
      expect(await repository.deleteBranch('missing-branch'), isFalse);

      // Delete one branch directly.
      opened.setNow(DateTime(2026, 12, 3, 11, 30));
      expect(await repository.deleteBranch(fuente.id), isTrue);
      final Store robinsonsAfterBranchDelete = (await repository.getStore(
        robinsons.id,
      ))!;
      expect(
        robinsonsAfterBranchDelete.branches.map((StoreBranch b) => b.id),
        <String>[galleria.id],
      );

      // Deleting parent store cascades to its remaining branches without affecting other stores.
      expect(await repository.deleteStore(robinsons.id), isTrue);
      final List<StoreBranchRow> remainingBranchRows = await opened.database
          .select(opened.database.storeBranches)
          .get();
      expect(remainingBranchRows.map((StoreBranchRow row) => row.id), <String>[
        landersCebu.id,
      ]);
      expect(await repository.getStore(puregold.id), isNotNull);
    });

    test('watchStores emits updates on store and branch mutations', () async {
      final DriftStoreRepository repository = openRepository().repository;
      final List<List<Store>> emissions = <List<Store>>[];
      final subscription = repository.watchStores().listen(emissions.add);
      addTearDown(subscription.cancel);

      final Store store = await repository.createStore(name: 'S&R');
      await repository.createBranch(storeId: store.id, branchName: 'Mandaue');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(emissions, isNotEmpty);
      expect(emissions.last, hasLength(1));
      expect(emissions.last.single.name, 'S&R');
      expect(emissions.last.single.branches, hasLength(1));
      expect(emissions.last.single.branches.single.branchName, 'Mandaue');
    });
  });
}
