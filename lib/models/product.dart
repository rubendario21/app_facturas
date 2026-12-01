/// Artículo del inventario.
///
/// [stock] es el que se ve en el dispositivo: el del servidor más lo que
/// mueven los cambios aún sin enviar (ver ProductRepository).
class Product {
  final int? id;

  /// Identificador compartido con el servidor (se genera en el dispositivo).
  final String uuid;

  /// Código del artículo (aleatorio al crearlo; el servidor lo confirma).
  final String code;
  final String name;

  /// Unidad de medida (UND por defecto).
  final String unit;

  /// Factor propio para el precio de venta; null = el factor global.
  final double? factor;

  /// Costo unitario de la última compra vigente.
  final double lastCost;
  final double stock;
  final bool active;

  const Product({
    this.id,
    required this.uuid,
    required this.code,
    required this.name,
    this.unit = defaultUnit,
    this.factor,
    this.lastCost = 0,
    this.stock = 0,
    this.active = true,
  });

  static const defaultUnit = 'UND';
  static const defaultFactor = 1.30;

  /// Factor que se aplica: el propio o el global.
  double factorWith(double globalFactor) => factor ?? globalFactor;

  /// Precio de venta = costo de la última compra × factor (redondeado a 2 decimales).
  double priceWith(double globalFactor) =>
      (lastCost * factorWith(globalFactor) * 100).round() / 100;

  bool get hasStock => stock > 0.0005;

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        uuid: m['uuid'] as String,
        code: m['code'] as String? ?? '',
        name: m['name'] as String,
        unit: m['unit'] as String? ?? defaultUnit,
        factor: (m['factor'] as num?)?.toDouble(),
        lastCost: (m['last_cost'] as num?)?.toDouble() ?? 0,
        // "available" (con lo pendiente) si viene de la consulta del repositorio.
        stock: ((m['available'] ?? m['stock']) as num?)?.toDouble() ?? 0,
        active: (m['active'] as int? ?? 1) == 1,
      );
}
