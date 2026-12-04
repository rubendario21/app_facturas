import 'package:flutter/material.dart';

import '../data/invoice_repository.dart';
import '../data/issuer_repository.dart';
import '../models/account_statement.dart';
import '../models/invoice.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'account_statement_screen.dart';

/// Buscador de clientes (por nombre o identificación) para abrir su estado
/// de cuenta. Los que más deben salen primero.
class ClientSearchScreen extends StatefulWidget {
  const ClientSearchScreen({super.key});

  @override
  State<ClientSearchScreen> createState() => _ClientSearchScreenState();
}

class _ClientSearchScreenState extends State<ClientSearchScreen> {
  List<Invoice> _invoices = const [];
  String _currency = '\$';
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    SyncService.instance.dataVersion.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    SyncService.instance.dataVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final invoices = await InvoiceRepository().list();
    final issuer = await IssuerRepository().get();
    if (!mounted) return;
    setState(() {
      _invoices = invoices;
      _currency = issuer.currency;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final clients = AccountStatement.clients(_invoices, query: _query);
    return Scaffold(
      appBar: AppBar(title: const Text('Estados de cuenta')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar cliente por nombre o identificación',
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : clients.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _query.trim().isEmpty
                                ? 'Todavía no hay clientes. Aparecen con su primera factura.'
                                : 'Ningún cliente coincide con «${_query.trim()}».',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.muted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: clients.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, n) {
                          final c = clients[n];
                          final owes = c.balanceCents > 0;
                          return ListTile(
                            title: Text(c.name),
                            subtitle: Text([
                              if (c.taxId.isNotEmpty) c.taxId,
                              owes
                                  ? '${c.openCount} ${c.openCount == 1 ? 'factura pendiente' : 'facturas pendientes'}'
                                  : 'Al día',
                            ].join(' · ')),
                            trailing: owes
                                ? Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(fmtMoney(c.balance, _currency),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontFeatures: AppTheme.tabular)),
                                      if (c.overdueCents > 0)
                                        Text('Vencido ${fmtMoney(c.overdue, _currency)}',
                                            style: TextStyle(
                                                fontSize: 12, color: colors.overdue)),
                                    ],
                                  )
                                : Icon(Icons.check_circle_outline, color: colors.paid),
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => AccountStatementScreen(clientKey: c.key))),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
