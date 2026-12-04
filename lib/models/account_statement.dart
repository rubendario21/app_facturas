import '../utils/search.dart';
import 'invoice.dart';

/// Clave del cliente, igual que en el servidor: la identificación fiscal sin
/// puntos ni guiones si la tiene ("NIT 900.123" = "nit900123") y si no el nombre.
String clientKey(String name, String taxId) {
  final tax = taxId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  return tax.isNotEmpty ? 't:$tax' : 'n:${name.trim().toLowerCase()}';
}

/// ¿Cuenta como deuda? Sin pagar, sin anular y con saldo.
bool _owes(Invoice i) => i.isOpen && toCents(i.balance) > 0;

/// Días que lleva vencida a [today] (0 si no ha vencido o no tiene vencimiento).
int daysLate(Invoice i, DateTime today) {
  if (i.dueDate == null) return 0;
  final due = DateTime(i.dueDate!.year, i.dueDate!.month, i.dueDate!.day);
  final d = DateTime(today.year, today.month, today.day).difference(due).inDays;
  return d > 0 ? d : 0;
}

/// Un cliente en el buscador de estados de cuenta.
class ClientSummary {
  ClientSummary({required this.key, required this.name, required this.taxId});

  final String key;
  final String name;
  final String taxId;
  int openCount = 0;
  int balanceCents = 0;
  int overdueCents = 0;
  final _search = StringBuffer();

  double get balance => balanceCents / 100;
  double get overdue => overdueCents / 100;
}

/// Una factura pendiente dentro del estado de cuenta.
class StatementLine {
  const StatementLine(this.invoice, this.daysLate);

  final Invoice invoice;
  final int daysLate;
}

/// Lo que debe un cliente a una fecha de corte, factura por factura.
class AccountStatement {
  const AccountStatement({
    required this.key,
    required this.clientName,
    required this.clientTaxId,
    required this.clientAddress,
    required this.clientEmail,
    required this.date,
    required this.lines,
  });

  final String key;
  final String clientName;
  final String clientTaxId;
  final String clientAddress;
  final String clientEmail;

  /// Fecha de corte.
  final DateTime date;

  /// Facturas pendientes, de la más antigua a la más nueva.
  final List<StatementLine> lines;

  int get balanceCents =>
      lines.fold(0, (s, l) => s + toCents(l.invoice.balance));
  int get overdueCents => lines
      .where((l) => l.daysLate > 0)
      .fold(0, (s, l) => s + toCents(l.invoice.balance));

  double get balance => balanceCents / 100;
  double get overdue => overdueCents / 100;
  double get current => (balanceCents - overdueCents) / 100;
  bool get isClear => lines.isEmpty;

  /// Clientes de [invoices] (sin anuladas), los que más deben primero.
  /// [query] filtra por nombre o identificación (sin tildes; la
  /// identificación también sin puntos ni guiones).
  static List<ClientSummary> clients(List<Invoice> invoices,
      {String query = '', DateTime? today}) {
    final now = today ?? DateTime.now();
    final byKey = <String, ClientSummary>{};
    for (final i in _newestFirst(invoices)) {
      if (i.isVoided) continue;
      final key = clientKey(i.clientName, i.clientTaxId);
      final c = byKey.putIfAbsent(
          key, () => ClientSummary(key: key, name: i.clientName.trim(), taxId: i.clientTaxId.trim()));
      c._search.write(' ${i.clientName} ${i.clientTaxId}');
      if (_owes(i)) {
        final cents = toCents(i.balance);
        c.openCount++;
        c.balanceCents += cents;
        if (daysLate(i, now) > 0) c.overdueCents += cents;
      }
    }
    var list = byKey.values.toList();
    final words = normalizeSearch(query).split(' ').where((w) => w.isNotEmpty);
    if (words.isNotEmpty) {
      list = list.where((c) {
        final text = normalizeSearch(c._search.toString());
        final compact = text.replaceAll(RegExp(r'[^a-z0-9]'), '');
        return words.every((w) {
          final wc = w.replaceAll(RegExp(r'[^a-z0-9]'), '');
          return text.contains(w) || (wc.isNotEmpty && compact.contains(wc));
        });
      }).toList();
    }
    list.sort((a, b) {
      final byBalance = b.balanceCents.compareTo(a.balanceCents);
      return byBalance != 0
          ? byBalance
          : normalizeSearch(a.name).compareTo(normalizeSearch(b.name));
    });
    return list;
  }

  /// Estado de cuenta del cliente con clave [key], o null si no tiene facturas.
  static AccountStatement? forClient(List<Invoice> invoices, String key,
      {DateTime? today}) {
    final now = today ?? DateTime.now();
    final mine = _newestFirst(invoices)
        .where((i) => !i.isVoided && clientKey(i.clientName, i.clientTaxId) == key)
        .toList();
    if (mine.isEmpty) return null;
    final latest = mine.first;
    final open = mine.where(_owes).toList()
      ..sort((a, b) {
        final byDate = a.issueDate.compareTo(b.issueDate);
        return byDate != 0
            ? byDate
            : (a.number ?? '￿').compareTo(b.number ?? '￿');
      });
    return AccountStatement(
      key: key,
      clientName: latest.clientName.trim(),
      clientTaxId: latest.clientTaxId,
      clientAddress: latest.clientAddress,
      clientEmail: latest.clientEmail,
      date: DateTime(now.year, now.month, now.day),
      lines: [for (final i in open) StatementLine(i, daysLate(i, now))],
    );
  }

  static List<Invoice> _newestFirst(List<Invoice> invoices) => [...invoices]
    ..sort((a, b) {
      final byDate = b.issueDate.compareTo(a.issueDate);
      return byDate != 0
          ? byDate
          : (b.number ?? '￿').compareTo(a.number ?? '￿');
    });
}
