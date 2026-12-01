import 'package:flutter/material.dart';

import '../data/invoice_repository.dart';
import '../data/issuer_repository.dart';
import '../data/product_repository.dart';
import '../data/purchase_repository.dart';
import '../models/issuer.dart';
import '../models/product.dart';
import '../models/purchase.dart';
import '../services/auth_service.dart';
import '../services/session.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// Detalle de una compra, con la opción de anularla (indicando el motivo).
class PurchaseDetailScreen extends StatefulWidget {
  const PurchaseDetailScreen({super.key, required this.purchaseId});

  final int purchaseId;

  @override
  State<PurchaseDetailScreen> createState() => _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends State<PurchaseDetailScreen> {
  Purchase? _purchase;
  Map<String, Product> _products = const {};
  Issuer _issuer = const Issuer();
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    SyncService.instance.dataVersion.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    SyncService.instance.dataVersion.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final p = await PurchaseRepository().get(widget.purchaseId);
    final products = await ProductRepository().list();
    final issuer = await IssuerRepository().get();
    if (!mounted) return;
    setState(() {
      _purchase = p;
      _gone = p == null;
      _products = {for (final x in products) x.uuid: x};
      _issuer = issuer;
    });
  }

  Future<void> _void() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Anular la compra ${_purchase!.displayNumber}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Su cantidad saldrá del stock (puede quedar en negativo si ya se vendió) '
                'y el costo volverá al de la compra anterior. No se puede deshacer.'),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              autofocus: true,
              maxLength: 255,
              decoration: const InputDecoration(labelText: 'Motivo de la anulación'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Anular compra'),
          ),
        ],
      ),
    );
    final text = reason.text;
    reason.dispose();
    if (ok != true) return;
    try {
      await PurchaseRepository().voidPurchase(widget.purchaseId, text);
    } on PaymentException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    await _reload();
    if (_gone && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = _purchase;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: _gone ? const Text('La compra ya no existe.') : const CircularProgressIndicator()),
      );
    }
    String money(double v) => fmtMoney(v, _issuer.currency);

    return Scaffold(
      appBar: AppBar(title: Text('Compra ${p.displayNumber}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p.isVoided)
            Card(
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: Icon(Icons.block, color: theme.colorScheme.onErrorContainer),
                title: Text('Compra anulada', style: TextStyle(color: theme.colorScheme.onErrorContainer)),
                subtitle: Text(p.voidReason, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _row('Fecha', fmtDate(p.date)),
                  _row('Proveedor', p.supplier.isEmpty ? '—' : p.supplier),
                  _row('Documento del proveedor', p.document.isEmpty ? '—' : p.document),
                  if (p.isPending) _row('Estado', 'Sin sincronizar'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('Artículos', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final item in p.items)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(_products[item.productUuid]?.name ?? 'Artículo'),
                subtitle: Text(
                  '${fmtQty(item.quantity)} ${_products[item.productUuid]?.unit ?? ''} × ${money(item.unitCost)}',
                  style: TextStyle(color: colors.muted),
                ),
                trailing: Text(money(item.total),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: AppTheme.tabular)),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: theme.textTheme.titleMedium),
                  Text(money(p.total), style: theme.textTheme.titleMedium?.copyWith(fontFeatures: AppTheme.tabular)),
                ],
              ),
            ),
          ),
          if (p.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(child: ListTile(title: const Text('Observaciones'), subtitle: Text(p.notes))),
          ],
          if (!p.isVoided && AuthService.instance.can(Perm.voidPurchases)) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48), foregroundColor: theme.colorScheme.error),
              icon: const Icon(Icons.block),
              label: Text(p.isPending ? 'Quitar compra (aún no enviada)' : 'Anular compra'),
              onPressed: _void,
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(color: AppColors.of(context).muted)),
            const SizedBox(width: 16),
            Flexible(child: Text(value, textAlign: TextAlign.end)),
          ],
        ),
      );
}
