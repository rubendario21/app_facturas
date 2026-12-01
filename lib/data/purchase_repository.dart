import 'package:sqflite/sqflite.dart';

import '../models/purchase.dart';
import '../utils/format.dart';
import '../utils/uuid.dart';
import 'database_helper.dart';
import 'invoice_repository.dart';
import 'outbox.dart';

/// Compras en la base local. Cada compra se guarda al momento y se encola;
/// su cantidad cuenta en el stock que se ve desde ya (ver ProductRepository).
class PurchaseRepository {
  PurchaseRepository([this._helper]);

  final DatabaseHelper? _helper;

  Future<Database> get _db => (_helper ?? DatabaseHelper.instance).database;

  Future<List<Purchase>> list() async {
    final db = await _db;
    final rows = await db.query('purchases', orderBy: 'date DESC, id DESC');
    final itemRows = await db.query('purchase_items', orderBy: 'position');
    final byPurchase = <int, List<PurchaseItem>>{};
    for (final r in itemRows) {
      byPurchase.putIfAbsent(r['purchase_id'] as int, () => []).add(PurchaseItem.fromMap(r));
    }
    return [for (final r in rows) Purchase.fromMap(r, byPurchase[r['id'] as int] ?? const [])];
  }

  Future<Purchase?> get(int id) async {
    final db = await _db;
    return _get(db, id);
  }

  static Future<Purchase?> _get(DatabaseExecutor db, int id) async {
    final rows = await db.query('purchases', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final items = await db.query('purchase_items', where: 'purchase_id = ?', whereArgs: [id], orderBy: 'position');
    return Purchase.fromMap(rows.first, items.map(PurchaseItem.fromMap).toList());
  }

  /// Registra una compra (sin número hasta llegar al servidor) y la encola.
  Future<int> create(Purchase purchase) async {
    final db = await _db;
    final uuid = purchase.uuid.isEmpty ? newUuid() : purchase.uuid;
    final id = await db.transaction((txn) async {
      final id = await txn.insert('purchases', {
        'uuid': uuid,
        'date': dateOnly(purchase.date).toIso8601String(),
        'supplier': purchase.supplier,
        'document': purchase.document,
        'notes': purchase.notes,
        'created_at': DateTime.now().toIso8601String(),
      });
      await _insertItems(txn, id, purchase.items);
      await Outbox.add(
        txn,
        'purchase_add',
        uuid,
        {
          'id': uuid,
          'date': ymd(purchase.date),
          'supplier': purchase.supplier,
          'document': purchase.document,
          'notes': purchase.notes,
          'items': [for (final i in purchase.items) i.toJson()],
        },
        stock: _quantities(purchase.items),
      );
      return id;
    });
    Outbox.notifyChanged();
    return id;
  }

  /// Anula una compra: su cantidad sale del stock. Si aún no había llegado al
  /// servidor, simplemente se quita.
  Future<void> voidPurchase(int id, String reason) async {
    final r = InvoiceRepository.checkVoidReason(reason);
    final db = await _db;
    await db.transaction((txn) async {
      final purchase = await _get(txn, id);
      if (purchase == null || purchase.isVoided) return;
      final row = (await txn.query('purchases', where: 'id = ?', whereArgs: [id])).first;
      if (row['server_rev'] == null && await Outbox.hasPending(txn, purchase.uuid)) {
        await txn.delete('purchases', where: 'id = ?', whereArgs: [id]);
        await txn.delete('outbox', where: 'entity_uuid = ?', whereArgs: [purchase.uuid]);
        return;
      }
      await txn.update('purchases', {'voided_at': DateTime.now().toIso8601String(), 'void_reason': r},
          where: 'id = ?', whereArgs: [id]);
      await Outbox.add(txn, 'purchase_void', purchase.uuid, {'id': purchase.uuid, 'reason': r},
          stock: _quantities(purchase.items).map((k, v) => MapEntry(k, -v)));
    });
    Outbox.notifyChanged();
  }

  // ------------------------------------------------- datos del servidor

  /// Aplica una compra recibida del servidor, salvo que tenga cambios sin enviar.
  static Future<void> applyServerPurchase(DatabaseExecutor db, Map<String, Object?> j) async {
    final uuid = j['id'] as String;
    if (await Outbox.hasPending(db, uuid)) return;
    final fields = {
      'uuid': uuid,
      'number': j['number'],
      'date': DateTime.parse(j['date'] as String).toIso8601String(),
      'supplier': j['supplier'],
      'document': j['document'],
      'notes': j['notes'],
      'voided_at': j['voided_at'] == null ? null : DateTime.parse(j['voided_at'] as String).toIso8601String(),
      'void_reason': j['void_reason'],
      'server_rev': j['rev'],
    };
    final local = (await db.query('purchases', where: 'uuid = ?', whereArgs: [uuid])).firstOrNull;
    final int id;
    if (local == null) {
      id = await db.insert('purchases', {...fields, 'created_at': DateTime.now().toIso8601String()});
    } else {
      id = local['id'] as int;
      await db.update('purchases', fields, where: 'id = ?', whereArgs: [id]);
      await db.delete('purchase_items', where: 'purchase_id = ?', whereArgs: [id]);
    }
    final items = (j['items'] as List).cast<Map<String, Object?>>();
    await _insertItems(db, id, [
      for (final i in items)
        PurchaseItem(
          productUuid: i['product_id'] as String,
          quantity: (i['quantity'] as num).toDouble(),
          unitCost: (i['unit_cost'] as num).toDouble(),
        ),
    ]);
  }

  // ------------------------------------------------------------- comunes

  static Map<String, double> _quantities(List<PurchaseItem> items) {
    final out = <String, double>{};
    for (final i in items) {
      out[i.productUuid] = (out[i.productUuid] ?? 0) + i.quantity;
    }
    return out;
  }

  static Future<void> _insertItems(DatabaseExecutor db, int purchaseId, List<PurchaseItem> items) async {
    for (var i = 0; i < items.length; i++) {
      await db.insert('purchase_items', {
        'purchase_id': purchaseId,
        'product_uuid': items[i].productUuid,
        'quantity': items[i].quantity,
        'unit_cost': items[i].unitCost,
        'position': i,
      });
    }
  }
}
