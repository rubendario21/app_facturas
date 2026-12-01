/// Línea de una compra: artículo, cantidad y costo unitario.
class PurchaseItem {
  final String productUuid;
  final double quantity;
  final double unitCost;

  const PurchaseItem({required this.productUuid, required this.quantity, required this.unitCost});

  double get total => quantity * unitCost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
        productUuid: m['product_uuid'] as String,
        quantity: (m['quantity'] as num).toDouble(),
        unitCost: (m['unit_cost'] as num).toDouble(),
      );

  Map<String, Object?> toJson() =>
      {'product_id': productUuid, 'quantity': quantity, 'unit_cost': unitCost};
}

/// Compra a un proveedor: suma stock y fija el costo de sus artículos. No se
/// edita; si hay un error se anula (con motivo) y se registra otra.
class Purchase {
  final int? id;
  final String uuid;

  /// Número (CP-0001). Null mientras no ha llegado al servidor.
  final String? number;
  final DateTime date;
  final String supplier;

  /// Factura o remisión del proveedor.
  final String document;
  final String notes;
  final List<PurchaseItem> items;
  final DateTime? voidedAt;
  final String voidReason;

  const Purchase({
    this.id,
    required this.uuid,
    this.number,
    required this.date,
    this.supplier = '',
    this.document = '',
    this.notes = '',
    this.items = const [],
    this.voidedAt,
    this.voidReason = '',
  });

  bool get isVoided => voidedAt != null;
  bool get isPending => number == null;
  String get displayNumber => number ?? 'Pendiente';
  double get total => items.fold(0, (s, i) => s + i.total);

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int,
        uuid: m['uuid'] as String,
        number: m['number'] as String?,
        date: DateTime.parse(m['date'] as String),
        supplier: m['supplier'] as String? ?? '',
        document: m['document'] as String? ?? '',
        notes: m['notes'] as String? ?? '',
        items: items,
        voidedAt: m['voided_at'] == null ? null : DateTime.parse(m['voided_at'] as String),
        voidReason: m['void_reason'] as String? ?? '',
      );
}
