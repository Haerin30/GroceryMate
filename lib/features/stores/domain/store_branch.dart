/// Physical branch belonging to a [Store]. It has no Drift dependency.
class StoreBranch {
  const StoreBranch({
    required this.id,
    required this.storeId,
    required this.branchName,
    this.address,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String storeId;
  final String branchName;
  final String? address;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Trims [value] and throws [ArgumentError] if empty.
  static String cleanBranchName(String value) {
    final String clean = value.trim();
    if (clean.isEmpty) {
      throw ArgumentError.value(value, 'branchName', 'Branch name is required');
    }
    return clean;
  }

  /// Trims optional text fields, converting blank strings to `null`.
  static String? cleanOptional(String? value) {
    if (value == null) return null;
    final String clean = value.trim();
    return clean.isEmpty ? null : clean;
  }

  StoreBranch copyWith({
    String? id,
    String? storeId,
    String? branchName,
    String? address,
    bool clearAddress = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return StoreBranch(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      branchName: branchName ?? this.branchName,
      address: clearAddress ? null : (address ?? this.address),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StoreBranch &&
            other.id == id &&
            other.storeId == storeId &&
            other.branchName == branchName &&
            other.address == address &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt);
  }

  @override
  int get hashCode =>
      Object.hash(id, storeId, branchName, address, createdAt, updatedAt);

  @override
  String toString() =>
      'StoreBranch(id: $id, storeId: $storeId, branchName: $branchName, '
      'address: $address)';
}
