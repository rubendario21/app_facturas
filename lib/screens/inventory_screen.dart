import 'package:flutter/material.dart';

import '../data/issuer_repository.dart';
import '../data/product_repository.dart';
import '../models/issuer.dart';
import '../models/product.dart';
import '../services/auth_service.dart';
import '../services/session.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/product_picker.dart';
import 'product_form_screen.dart';
import 'purchases_screen.dart';

/// Inventario: artículos con su stock, costo y precio de venta.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _repo = ProductRepository();
  final _search = TextEditingController();
  List<Product>? _products;
  Issuer _issuer = const Issuer();

  AuthService get _auth => AuthService.instance;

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
    final products = await _repo.list();
    final issuer = await IssuerRepository().get();
    if (!mounted) return;
    setState(() {
      _products = products;
      _issuer = issuer;
    });
  }

  Future<void> _open(Product? product) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProductFormScreen(product: product, globalFactor: _issuer.saleFactor, currency: _issuer.currency)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final canEdit = _auth.can(Perm.products);
    final visible = _products?.where((p) => matchesProductSearch(p, _search.text)).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario'),
        actions: [
          if (_auth.can(Perm.purchases) || _auth.can(Perm.voidPurchases))
            TextButton.icon(
              icon: const Icon(Icons.shopping_cart_outlined),
              label: const Text('Compras'),
              onPressed: () async {
                await Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const PurchasesScreen()));
                _reload();
              },
            ),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _open(null),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo artículo'),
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
                      hintText: 'Buscar por nombre o código',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Precio de venta = costo de la última compra × factor '
                    '(global: ${fmtQty(_issuer.saleFactor)}).',
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Text(
                        _products!.isEmpty
                            ? 'Todavía no hay artículos.${canEdit ? ' Crea el primero con el botón de abajo.' : ''}'
                            : 'Ningún artículo coincide con la búsqueda.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted),
                      ),
                    ),
                  for (final p in visible)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: canEdit ? () => _open(p) : null,
                        title: Text(p.name,
                            style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: p.active ? null : colors.muted)),
                        subtitle: Text(
                          '${p.code} · ${p.unit}${p.active ? '' : ' · Inactivo'}\n'
                          'Costo ${p.lastCost > 0 ? fmtMoney(p.lastCost, _issuer.currency) : '—'}'
                          ' · Factor ${fmtQty(p.factorWith(_issuer.saleFactor))}${p.factor == null ? ' (global)' : ''}',
                          style: TextStyle(color: colors.muted),
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              p.lastCost > 0 ? fmtMoney(p.priceWith(_issuer.saleFactor), _issuer.currency) : '—',
                              style: theme.textTheme.titleSmall?.copyWith(fontFeatures: AppTheme.tabular),
                            ),
                            const SizedBox(height: 4),
                            _StockBadge(stock: p.stock, unit: p.unit),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _StockBadge extends StatelessWidget {
  const _StockBadge({required this.stock, required this.unit});
  final double stock;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final empty = stock <= 0.0005;
    return Text(
      empty ? (stock < -0.0005 ? 'Stock ${fmtQty(stock)}' : 'Sin stock') : '${fmtQty(stock)} $unit',
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: empty ? colors.overdue : colors.paid,
        fontFeatures: AppTheme.tabular,
      ),
    );
  }
}
