/// Legacy status values retained only for the schema-v4 shopping-session
/// tables. The active app no longer creates or reads shopping sessions; these
/// values keep the historical Drift schema and migration chain valid.
enum ShoppingSessionStatus { inProgress, completed }

extension ShoppingSessionStatusX on ShoppingSessionStatus {
  String get label => switch (this) {
    ShoppingSessionStatus.inProgress => 'In Progress',
    ShoppingSessionStatus.completed => 'Completed',
  };

  /// Stable value stored in the `status` TEXT column.
  String get storageValue => switch (this) {
    ShoppingSessionStatus.inProgress => 'in_progress',
    ShoppingSessionStatus.completed => 'completed',
  };

  bool get isInProgress => this == ShoppingSessionStatus.inProgress;

  bool get isCompleted => this == ShoppingSessionStatus.completed;
}
