import 'package:drift/drift.dart';

import 'shopping_session_status.dart';

/// Maps the domain status to the readable TEXT value used by SQLite.
class ShoppingSessionStatusConverter
    extends TypeConverter<ShoppingSessionStatus, String> {
  const ShoppingSessionStatusConverter();

  @override
  ShoppingSessionStatus fromSql(String fromDb) => switch (fromDb) {
    'in_progress' => ShoppingSessionStatus.inProgress,
    'completed' => ShoppingSessionStatus.completed,
    _ => throw ArgumentError.value(
      fromDb,
      'status',
      'Unknown shopping session status',
    ),
  };

  @override
  String toSql(ShoppingSessionStatus value) => value.storageValue;
}
