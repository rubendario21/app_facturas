import 'dart:io';

import 'package:facturas_app/data/database_helper.dart';
import 'package:facturas_app/data/invoice_repository.dart';
import 'package:facturas_app/data/outbox.dart';
import 'package:facturas_app/data/product_repository.dart';
import 'package:facturas_app/data/purchase_repository.dart';
import 'package:facturas_app/models/invoice.dart';
import 'package:facturas_app/models/product.dart';
import 'package:facturas_app/models/purchase.dart';
import 'package:facturas_app/utils/format.dart';
import 'package:facturas_app/utils/uuid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Inventario en el dispositivo: el stock que se ve es el del servidor más lo
/// que mueven los cambios aún sin enviar, también sin conexión.
void main() {
  late DatabaseHelper helper;
  late InvoiceRepository invoices;
  late ProductRepository products;
  late PurchaseRepository purchases;
  const tornillo = '11111111-1111-4111-8111-111111111111';

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('facturas_inventario');
    helper = DatabaseHelper(path: join(dir.path, 'local.db'));
    invoices = InvoiceRepository(helper);
    products = ProductRepository(helper);
    purchases = PurchaseRepository(helper);
    // El servidor tiene 10 tornillos a 1.000 de costo.
    await ProductRepository.applyServerProduct(await helper.database, {
      'id': tornillo, 'code': 'TOR-14', 'name': 'Tornillo', 'unit': 'UND', 'factor': null,
      'last_cost': 1000, 'stock': 10, 'active': true, 'rev': 5,
    });
  });

  tearDown(() => helper.close());

  Future<double> stock() async => (await products.get(tornillo))!.stock;

  Invoice sale(double qty, {int? id, String? uuid}) => Invoice(
        id: id,
        uuid: uuid,
        issueDate: DateTime(2026, 10, 1),
        clientName: 'Cliente',
        taxRate: 19,
        items: [
          InvoiceItem(description: 'Tornillo', quantity: qty, unitPrice: 1300, productUuid: tornillo),
          const InvoiceItem(description: 'Mano de obra', quantity: 1, unitPrice: 5000),
        ],
      );

  test('precio de venta = último costo × factor (el global o el propio)', () async {
    final p = (await products.get(tornillo))!;
    expect(p.priceWith(1.3), 1300);
    expect(p.priceWith(1.45), 1450);
    expect(const Product(uuid: 'x', code: 'X', name: 'X', lastCost: 1000, factor: 1.5).priceWith(1.3), 1500);
  });

  test('vender sin conexión descuenta del stock que se ve; el concepto libre no cuenta', () async {
    final id = await invoices.create(sale(3));
    expect(await stock(), 7);
    final ops = await Outbox.pending(await helper.database);
    expect((ops.single.data['items'] as List).first['product_id'], tornillo);
    expect((ops.single.data['items'] as List).last.containsKey('product_id'), isFalse);

    // Editar la factura pendiente: un solo cambio en la cola y la diferencia en el stock.
    final inv = (await invoices.get(id))!;
    await invoices.update(sale(5, id: id, uuid: inv.uuid));
    expect(await Outbox.count(await helper.database), 1);
    expect(await stock(), 5);

    // Borrar el borrador (nunca enviado) devuelve todo.
    await invoices.delete(id);
    expect(await stock(), 10);
  });

  test('al enviarse el cambio, cuenta el stock que manda el servidor', () async {
    await invoices.create(sale(4));
    final db = await helper.database;
    final op = (await Outbox.pending(db)).single;
    // El servidor lo aplica: la cola se vacía y llega el stock nuevo.
    await Outbox.remove(db, op.id);
    await ProductRepository.applyServerProduct(db, {
      'id': tornillo, 'code': 'TOR-14', 'name': 'Tornillo', 'unit': 'UND', 'factor': null,
      'last_cost': 1000, 'stock': 6, 'active': true, 'rev': 6,
    });
    expect(await stock(), 6);
    expect(await db.query('outbox_stock'), isEmpty);
  });

  test('si el servidor rechaza el cambio, su movimiento de stock desaparece', () async {
    await invoices.create(sale(4));
    final db = await helper.database;
    await Outbox.remove(db, (await Outbox.pending(db)).single.id);
    expect(await stock(), 10);
  });

  test('anular una factura ya sincronizada devuelve el stock', () async {
    final db = await helper.database;
    final uuid = newUuid();
    await InvoiceRepository.applyServerInvoice(db, {
      'id': uuid, 'number': 'F-0001', 'issue_date': '2026-10-01', 'due_date': null, 'client_name': 'C',
      'client_tax_id': '', 'client_address': '', 'client_email': '', 'tax_rate': 19, 'notes': '',
      'items': [{'description': 'Tornillo', 'quantity': 4, 'unit_price': 1300, 'product_id': tornillo}],
      'voided_at': null, 'void_reason': null, 'rev': 7,
    });
    final inv = (await invoices.list()).single;
    expect(inv.items.single.productUuid, tornillo);
    await invoices.voidInvoice(inv.id!, 'Devolución');
    expect(await stock(), 14, reason: 'el servidor tenía 10 con la venta descontada');
  });

  test('una compra sin conexión suma stock; quitarla antes de enviarla lo deshace', () async {
    final id = await purchases.create(Purchase(
      uuid: newUuid(),
      date: DateTime(2026, 10, 2),
      supplier: 'Proveedor',
      items: const [PurchaseItem(productUuid: tornillo, quantity: 20, unitCost: 1100)],
    ));
    expect(await stock(), 30);
    final p = (await purchases.get(id))!;
    expect(p.isPending, isTrue);
    expect(p.total, 22000);
    await purchases.voidPurchase(id, 'Me equivoqué');
    expect(await purchases.get(id), isNull);
    expect(await stock(), 10);
  });

  test('anular una compra ya sincronizada resta su cantidad', () async {
    final db = await helper.database;
    final uuid = newUuid();
    await PurchaseRepository.applyServerPurchase(db, {
      'id': uuid, 'number': 'CP-0001', 'date': '2026-10-02', 'supplier': 'P', 'document': '', 'notes': '',
      'items': [{'product_id': tornillo, 'quantity': 6, 'unit_cost': 900}], 'voided_at': null, 'void_reason': null, 'rev': 8,
    });
    final p = (await purchases.list()).single;
    await purchases.voidPurchase(p.id!, 'Devuelta al proveedor');
    expect(await stock(), 4);
    expect((await purchases.get(p.id!))!.isVoided, isTrue);
  });

  test('un artículo nuevo nace con código aleatorio, UND y sin stock', () async {
    final uuid = newUuid();
    final code = ProductRepository.randomCode();
    expect(code, matches(RegExp(r'^P[A-HJ-NP-Z2-9]{6}$')));
    await products.save(Product(uuid: uuid, code: code, name: 'Brocha', unit: ''), isNew: true);
    final p = (await products.get(uuid))!;
    expect(p.unit, 'UND');
    expect(p.stock, 0);
    expect(p.hasStock, isFalse);
    final op = (await Outbox.pending(await helper.database)).single;
    expect(op.type, 'product_upsert');
    expect(op.data['code'], code);
    expect(op.data['code_auto'], isTrue, reason: '«Código automático» viene marcado');

    // Con una edición pendiente, el servidor manda en el stock; el código y
    // el nombre son los del dispositivo hasta enviarla.
    await ProductRepository.applyServerProduct(await helper.database, {
      'id': uuid, 'code': 'PZZZZZZ', 'name': 'Otro nombre', 'unit': 'UND', 'factor': null,
      'last_cost': 0, 'stock': 3, 'active': true, 'rev': 9,
    });
    final after = (await products.get(uuid))!;
    expect(after.name, 'Brocha');
    expect(after.code, code);
    expect(after.stock, 3);

    // Ya enviada, el servidor manda también en el código (p. ej. si cambió uno repetido).
    final db = await helper.database;
    await Outbox.remove(db, op.id);
    await ProductRepository.applyServerProduct(db, {
      'id': uuid, 'code': 'PZZZZZZ', 'name': 'Brocha', 'unit': 'UND', 'factor': null,
      'last_cost': 0, 'stock': 3, 'active': true, 'rev': 10,
    });
    expect((await products.get(uuid))!.code, 'PZZZZZZ');
  });

  test('código escrito a mano: formato, mayúsculas y sin repetir', () async {
    expect(ProductRepository.codeFormatError('tor-15'), isNull);
    expect(ProductRepository.codeFormatError('1001'), isNull);
    expect(ProductRepository.codeFormatError(''), contains('Código automático'));
    expect(ProductRepository.codeFormatError('AB'), isNotNull);
    expect(ProductRepository.codeFormatError('CÓDIGO'), isNotNull);
    expect(ProductRepository.codeFormatError('TOR 14'), isNotNull);
    expect(ProductRepository.codeFormatError('A' * 21), isNotNull);

    expect((await products.codeOwner('tor-14'))?.name, 'Tornillo', reason: 'sin distinguir mayúsculas');
    expect(await products.codeOwner('TOR-14', exceptUuid: tornillo), isNull, reason: 'su propio código no cuenta');
    expect(await products.codeOwner('BRK-06'), isNull);

    final uuid = newUuid();
    await products.save(Product(uuid: uuid, code: ' brk-06 ', name: 'Broca'), isNew: true, codeAuto: false);
    expect((await products.get(uuid))!.code, 'BRK-06');
    final op = (await Outbox.pending(await helper.database)).single;
    expect(op.data['code'], 'BRK-06');
    expect(op.data['code_auto'], isFalse, reason: 'el servidor lo rechaza si está repetido en vez de cambiarlo');
    expect((await products.codeOwner('brk-06'))?.uuid, uuid);
  });

  test('editar un artículo aún sin enviar conserva «Código automático» si no cambia el código', () async {
    final uuid = newUuid();
    final code = ProductRepository.randomCode();
    await products.save(Product(uuid: uuid, code: code, name: 'Lija'), isNew: true);
    await products.save(Product(uuid: uuid, code: code, name: 'Lija 120'), isNew: false);
    var op = (await Outbox.pending(await helper.database)).single;
    expect(op.data['name'], 'Lija 120');
    expect(op.data['code_auto'], isTrue);
    await products.save(Product(uuid: uuid, code: 'LIJ-120', name: 'Lija 120'), isNew: false);
    op = (await Outbox.pending(await helper.database)).single;
    expect(op.data['code'], 'LIJ-120');
    expect(op.data['code_auto'], isFalse);
  });

  test('cambiar el código de un artículo ya sincronizado; si el servidor lo rechaza, vuelve el suyo', () async {
    await products.save(const Product(uuid: tornillo, code: 'tor-15', name: 'Tornillo'), isNew: false);
    expect((await products.get(tornillo))!.code, 'TOR-15');
    expect((await products.get(tornillo))!.stock, 10, reason: 'el stock no cambia');
    final db = await helper.database;
    final op = (await Outbox.pending(db)).single;
    expect(op.data['code'], 'TOR-15');
    expect(op.data['code_auto'], isFalse);

    // Rechazado (p. ej. otro dispositivo ya usó TOR-15): llega el artículo del servidor.
    await Outbox.remove(db, op.id);
    await ProductRepository.applyServerProduct(db, {
      'id': tornillo, 'code': 'TOR-14', 'name': 'Tornillo', 'unit': 'UND', 'factor': null,
      'last_cost': 1000, 'stock': 10, 'active': true, 'rev': 6,
    });
    expect((await products.get(tornillo))!.code, 'TOR-14');
  });

  test('los números con puntos de miles se leen como en el portal', () {
    expect(parseNum('18.500'), 18500);
    expect(parseNum('1.250.000'), 1250000);
    expect(parseNum('1.234,5'), 1234.5);
    expect(parseNum('12,5'), 12.5);
    expect(parseNum('12.5'), 12.5);
    expect(parseNum('1.5'), 1.5);
  });
}
