import 'package:flutter/material.dart';

import '../data/issuer_repository.dart';
import '../data/purchase_repository.dart';
import '../models/issuer.dart';
import '../models/purchase.dart';
import '../services/auth_service.dart';
import '../services/session.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/search.dart';
import 'purchase_detail_screen.dart';
import 'purchase_form_screen.dart';

/// Compras a proveedores: cada una suma stock y fija el costo de sus artículos.
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  final _search = TextEditingController();
  List<Purchase>? _purchases;
  Issuer _issuer = const Issuer();

  @override
  void initState() {
    super.initState();
    SyncService.instance.dataVersion.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    SyncService.instance.dataVersion.removeListener(_reload);
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final list = await PurchaseRepository().list();
    final issuer = await IssuerRepository().get();
    if (!mounted) return;
    setState(() {
      _purchases = list;
      _issuer = issuer;
    });
  }

  bool _matches(Purchase p) {
    final q = normalizeSearch(_search.text);
    if (q.isEmpty) return true;
    final text = normalizeSearch('${p.number ?? ''} ${p.supplier} ${p.document}');
    return q.split(' ').every(text.contains);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final visible = _purchases?.where(_matches).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Compras')),
      floatingActionButton: AuthService.instance.can(Perm.purchases)
          ? FloatingActionButton.extended(
              onPressed: () => _open(const PurchaseFormScreen()),
              icon: const Icon(Icons.add),
              label: const Text('Nueva compra'),
            )
          : null,
      body: visible == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: SyncService.instance.sync,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  TextField(
                    controller: _search,
                    decoration: const InputDecoration(
                      hintText: 'Buscar por proveedor o número',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Text(
                        _purchases!.isEmpty
                            ? 'Todavía no hay compras. Registra la primera para tener stock y precios de venta.'
                            : 'Ninguna compra coincide con la búsqueda.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted),
                      ),
                    ),
                  for (final p in visible)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => _open(PurchaseDetailScreen(purchaseId: p.id!)),
                        title: Text(
                          '${p.displayNumber}${p.supplier.isEmpty ? '' : ' · ${p.supplier}'}',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: p.isVoided ? colors.muted : null),
                        ),
                        subtitle: Text(
                          '${fmtDate(p.date)} · ${p.items.length} artículo${p.items.length == 1 ? '' : 's'}'
                          '${p.isVoided ? ' · Anulada' : p.isPending ? ' · Sin sincronizar' : ''}',
                          style: TextStyle(color: p.isVoided ? colors.overdue : colors.muted),
                        ),
                        trailing: Text(
                          fmtMoney(p.total, _issuer.currency),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontFeatures: AppTheme.tabular,
                            decoration: p.isVoided ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
