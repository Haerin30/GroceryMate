import 'package:flutter/foundation.dart';

import 'store_branch.dart';

/// Domain model for a store chain/brand and its branches. No Drift dependency.
class Store {
  const Store({
    required this.id,
    required this.name,
    this.notes,
    this.branches = const <StoreBranch>[],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? notes;
  final List<StoreBranch> branches;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Trims [value] and throws [ArgumentError] if empty.
  static String cleanName(String value) {
    final String clean = value.trim();
    if (clean.isEmpty) {
      throw ArgumentError.value(value, 'name', 'Store name is required');
    }
    return clean;
  }

  /// Trims optional text fields, converting blank strings to `null`.
  static String? cleanOptional(String? value) {
    if (value == null) return null;
    final String clean = value.trim();
    return clean.isEmpty ? null : clean;
  }

  Store copyWith({
    String? id,
    String? name,
    String? notes,
    bool clearNotes = false,
    List<StoreBranch>? branches,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Store(
      id: id ?? this.id,
      name: name ?? this.name,
      notes: clearNotes ? null : (notes ?? this.notes),
      branches: branches ?? this.branches,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Store &&
            other.id == id &&
            other.name == name &&
            other.notes == notes &&
            listEquals(other.branches, branches) &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    notes,
    Object.hashAll(branches),
    createdAt,
    updatedAt,
  );

  @override
  String toString() =>
      'Store(id: $id, name: $name, notes: $notes, branches: ${branches.length})';
}
