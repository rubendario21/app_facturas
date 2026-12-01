import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../models/product.dart';
import 'database_helper.dart';
import 'outbox.dart';

/// Artículos del inventario en la base local.
///
/// El stock que se devuelve es el del servidor más lo que mueven los cambios
/// todavía en la cola (ventas, compras y anulaciones sin enviar), para que
/// el dispositivo vea el stock real también sin conexión.
class ProductRepository {
  ProductRepository([this._helper]);

  final DatabaseHelper? _helper;

  Future<Database> get _db => (_helper ?? DatabaseHelper.instance).database;

  static const _select = '''
      SELECT p.*, p.stock + COALESCE(
               (SELECT SUM(s.delta) FROM outbox_stock s WHERE s.product_uuid = p.uuid), 0) AS available
      FROM products p''';

  Future<List<Product>> list({bool onlyActive = false}) async {
    final db = await _db;
    final rows = await db.rawQuery(
        '$_select ${onlyActive ? 'WHERE p.active = 1' : ''} ORDER BY p.active DESC, p.name COLLATE NOCASE');
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> get(String uuid) async {
    final db = await _db;
    final rows = await db.rawQuery('$_select WHERE p.uuid = ?', [uuid]);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Crea o edita un artículo y lo encola para el servidor. El stock y el
  /// costo no se tocan aquí: solo cambian con compras y ventas.
  ///
  /// [codeAuto] (al crear): el código es el aleatorio y, si en el servidor ya
  /// lo tuviera otro artículo, este asigna otro. Sin él, el código es el
  /// escrito a mano y el servidor rechaza el artículo si está repetido (antes
  /// hay que comprobarlo con [codeOwner]). Al editar, el código se puede
  /// cambiar y el servidor lo valida igual que uno escrito a mano.
  Future<void> save(Product product, {required bool isNew, bool codeAuto = true}) async {
    final db = await _db;
    final code = product.code.trim().toUpperCase();
    await db.transaction((txn) async {
      final fields = {
        'code': code,
        'name': product.name,
        'unit': product.unit.isEmpty ? Product.defaultUnit : product.unit.toUpperCase(),
        'factor': product.factor,
        'active': product.active ? 1 : 0,
      };
      var auto = isNew && codeAuto;
      if (!isNew) {
        // Editar un artículo aún sin enviar sigue siendo crearlo: se conserva
        // si su código era automático (mientras no se cambie).
        final pending = await txn.query('outbox',
            where: 'type = ? AND entity_uuid = ?', whereArgs: ['product_upsert', product.uuid], orderBy: 'id DESC', limit: 1);
        if (pending.isNotEmpty) {
          final data = jsonDecode(pending.first['payload'] as String) as Map<String, Object?>;
          auto = data['code_auto'] == true && data['code'] == code;
        }
      }
      if (isNew) {
        await txn.insert('products', {...fields, 'uuid': product.uuid});
      } else {
        await txn.update('products', fields, where: 'uuid = ?', whereArgs: [product.uuid]);
      }
      await Outbox.add(txn, 'product_upsert', product.uuid, {
        'id': product.uuid,
        ...fields,
        'active': product.active,
        'code_auto': auto,
      });
    });
    Outbox.notifyChanged();
  }

  /// Formato de un código de artículo (en mayúsculas), como en el servidor.
  static final codePattern = RegExp(r'^[A-Z0-9-]{3,20}$');

  /// Motivo por el que un código escrito a mano no es válido, o null.
  static String? codeFormatError(String code) {
    final c = code.trim().toUpperCase();
    if (c.isEmpty) return 'Escribe el código o marca «Código automático»';
    if (!codePattern.hasMatch(c)) return 'De 3 a 20 letras sin tildes, cifras o guiones (p. ej. TOR-14)';
    return null;
  }

  /// Artículo del dispositivo que ya usa este código (sin contar [exceptUuid]).
  Future<Product?> codeOwner(String code, {String? exceptUuid}) async {
    final db = await _db;
    final rows = await db.rawQuery(
        '$_select WHERE UPPER(p.code) = ? AND p.uuid <> ? LIMIT 1', [code.trim().toUpperCase(), exceptUuid ?? '']);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Letras y cifras que no se confunden (sin 0/O ni 1/I/L), como el servidor.
  static const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static final _random = Random.secure();

  /// Código aleatorio para un artículo nuevo ("P" + 6). Si ya lo tuviera otro
  /// artículo en el servidor, este asigna otro al sincronizar.
  static String randomCode() =>
      'P${List.generate(6, (_) => _alphabet[_random.nextInt(_alphabet.length)]).join()}';

  // ------------------------------------------------- datos del servidor

  /// Aplica un artículo recibido del servidor. Si en el dispositivo hay una
  /// edición sin enviar, se respetan sus datos (también el código, que se
  /// puede editar y el servidor validará al recibirla), pero el stock y el
  /// costo siempre son los del servidor.
  static Future<void> applyServerProduct(DatabaseExecutor db, Map<String, Object?> j) async {
    final uuid = j['id'] as String;
    final server = {
      'last_cost': (j['last_cost'] as num).toDouble(),
      'stock': (j['stock'] as num).toDouble(),
      'server_rev': j['rev'],
    };
    final local = (await db.query('products', where: 'uuid = ?', whereArgs: [uuid])).firstOrNull;
    final pending = await Outbox.hasPending(db, uuid, types: ['product_upsert']);
    if (local != null && pending) {
      await db.update('products', server, where: 'uuid = ?', whereArgs: [uuid]);
      return;
    }
    final row = {
      ...server,
      'uuid': uuid,
      'code': j['code'],
      'name': j['name'],
      'unit': j['unit'],
      'factor': (j['factor'] as num?)?.toDouble(),
      'active': j['active'] == true ? 1 : 0,
    };
    if (local == null) {
      await db.insert('products', row);
    } else {
      await db.update('products', row, where: 'uuid = ?', whereArgs: [uuid]);
    }
  }
}
