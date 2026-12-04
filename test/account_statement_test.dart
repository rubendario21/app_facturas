import 'dart:convert';

import 'package:facturas_app/models/account_statement.dart';
import 'package:facturas_app/models/invoice.dart';
import 'package:facturas_app/models/issuer.dart';
import 'package:facturas_app/services/pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Invoice inv(String? number, String client, String tax, double price,
        {required DateTime issue,
        DateTime? due,
        List<Payment> payments = const [],
        bool paid = false,
        DateTime? voidedAt,
        String address = ''}) =>
    Invoice(
      number: number,
      issueDate: issue,
      dueDate: due,
      clientName: client,
      clientTaxId: tax,
      clientAddress: address,
      taxRate: 0,
      paid: paid,
      voidedAt: voidedAt,
      items: [InvoiceItem(description: 'X', quantity: 1, unitPrice: price)],
      payments: payments,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('es'));

  final today = DateTime(2026, 12, 2);
  final invoices = [
    // Cliente con NIT escrito de dos formas: es el mismo.
    inv('F-0001', 'Acme', 'NIT 900.123', 100,
        issue: DateTime(2026, 10, 1), due: DateTime(2026, 11, 1),
        payments: [Payment(amount: 40, date: DateTime(2026, 10, 5))]),
    inv('F-0005', 'ACME S.A.S.', 'nit900123', 250,
        issue: DateTime(2026, 11, 20), due: DateTime(2026, 12, 20),
        address: 'Calle 1'),
    inv('F-0002', 'Acme', 'NIT-900123', 80,
        issue: DateTime(2026, 10, 10), paid: true,
        payments: [Payment(amount: 80, date: DateTime(2026, 10, 11))]),
    inv('F-0003', 'Acme', 'nit 900 123', 500,
        issue: DateTime(2026, 10, 12), voidedAt: DateTime(2026, 10, 13)),
    // Sin identificación: se agrupa por nombre.
    inv('F-0004', 'José Pérez', '', 30, issue: DateTime(2026, 11, 1)),
    inv(null, ' josé pérez', '', 20, issue: DateTime(2026, 11, 2)),
    // Al día.
    inv('F-0006', 'Beta', '', 10, issue: DateTime(2026, 9, 1), paid: true,
        payments: [Payment(amount: 10, date: DateTime(2026, 9, 2))]),
  ];

  test('la clave del cliente ignora puntos, guiones y mayúsculas', () {
    expect(clientKey('Acme', 'NIT 900.123'), clientKey('Otro', 'nit-900123'));
    expect(clientKey(' José ', ''), clientKey('josé', ''));
    expect(clientKey('Acme', ''), isNot(clientKey('Acme', '1')));
  });

  test('estado de cuenta: solo lo pendiente, separando lo vencido', () {
    final s = AccountStatement.forClient(invoices, 't:nit900123', today: today)!;
    expect(s.clientName, 'ACME S.A.S.'); // el de la factura más reciente
    expect(s.clientAddress, 'Calle 1');
    expect(s.lines.map((l) => l.invoice.number), ['F-0001', 'F-0005']);
    expect(s.lines.first.daysLate, 31);
    expect(s.lines.last.daysLate, 0);
    expect(s.balance, 310);
    expect(s.overdue, 60);
    expect(s.current, 250);
    expect(s.isClear, isFalse);
  });

  test('incluye las facturas aún sin número y marca al día a quien no debe', () {
    final jose = AccountStatement.forClient(invoices, clientKey('José Pérez', ''), today: today)!;
    expect(jose.lines.length, 2);
    expect(jose.balance, 50);
    expect(jose.overdue, 0);

    final beta = AccountStatement.forClient(invoices, 'n:beta', today: today)!;
    expect(beta.isClear, isTrue);
    expect(beta.balance, 0);
    expect(AccountStatement.forClient(invoices, 'n:nadie'), isNull);
  });

  test('buscador: por nombre sin tildes o por identificación sin puntos', () {
    final all = AccountStatement.clients(invoices, today: today);
    expect(all.map((c) => c.name), ['ACME S.A.S.', 'josé pérez', 'Beta']);
    expect(all.first.openCount, 2);
    expect(all.first.overdue, 60);

    expect(AccountStatement.clients(invoices, query: 'jose').single.name, 'josé pérez');
    expect(AccountStatement.clients(invoices, query: '900.123').single.name, 'ACME S.A.S.');
    expect(AccountStatement.clients(invoices, query: 'acme sas').single.name, 'ACME S.A.S.');
    expect(AccountStatement.clients(invoices, query: 'zzz'), isEmpty);
  });

  test('genera el PDF del estado de cuenta, con deuda y al día', () async {
    const issuer = Issuer(name: 'Mi Empresa', taxId: '900.000.001-1', bankAccount: 'Banco 123');
    final s = AccountStatement.forClient(invoices, 't:nit900123', today: today)!;
    final clear = AccountStatement.forClient(invoices, 'n:beta', today: today)!;
    for (final st in [s, clear]) {
      final bytes = await PdfService.buildStatement(st, issuer);
      expect(latin1.decode(bytes.sublist(0, 4)), '%PDF');
    }
    expect(PdfService.statementFileName(s), 'estado_de_cuenta_acme_s_a_s_2026-12-02.pdf');
  });
}
