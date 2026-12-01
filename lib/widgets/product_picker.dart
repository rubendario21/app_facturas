import 'package:flutter/material.dart';

import '../models/product.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/search.dart';

/// Para qué se elige el artículo: vender (stock y precio de venta; sin stock
/// no se puede elegir) o comprar (stock y último costo).
enum PickerMode { sale, purchase }

/// Hoja con buscador para elegir un artículo del inventario. Busca por nombre
/// o código, sin mayúsculas ni tildes y con las palabras en cualquier orden.
///
/// [reserved]: en una factura que se edita, lo que ya tiene apartado cada
/// artículo (cuenta como disponible).
Future<Product?> showProductPicker(
  BuildContext context, {
  required List<Product> products,
  required PickerMode mode,
  required double globalFactor,
  required String currency,
  Map<String, double> reserved = const {},
}) {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ProductPicker(
      products: products,
      mode: mode,
      globalFactor: globalFactor,
      currency: currency,
      reserved: reserved,
    ),
  );
}

/// Lo que se puede vender de un artículo en esta factura.
double availableFor(Product p, Map<String, double> reserved) => p.stock + (reserved[p.uuid] ?? 0);

/// ¿Coincide el artículo con lo escrito en el buscador?
bool matchesProductSearch(Product p, String query) {
  final q = normalizeSearch(query);
  if (q.isEmpty) return true;
  final haystack = normalizeSearch('${p.name} ${p.code}');
  return q.split(' ').every(haystack.contains);
}

class _ProductPicker extends StatefulWidget {
  const _ProductPicker({
    required this.products,
    required this.mode,
    required this.globalFactor,
    required this.currency,
    required this.reserved,
  });

  final List<Product> products;
  final PickerMode mode;
  final double globalFactor;
  final String currency;
  final Map<String, double> reserved;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final visible = widget.products.where((p) => matchesProductSearch(p, _search.text)).toList();
    final sale = widget.mode == PickerMode.sale;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre o código',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          widget.products.isEmpty
                              ? 'Todavía no hay artículos en el inventario.'
                              : sale
                                  ? 'Ningún artículo coincide. Cierra y escribe el concepto a mano si no es del inventario.'
                                  : 'Ningún artículo coincide. Créalo primero en Inventario.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.muted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final p = visible[i];
                        final stock = sale ? availableFor(p, widget.reserved) : p.stock;
                        final blocked = sale && stock <= 0.0005;
                        final value = sale
                            ? fmtMoney(p.priceWith(widget.globalFactor), widget.currency)
                            : (p.lastCost > 0 ? fmtMoney(p.lastCost, widget.currency) : '—');
                        return ListTile(
                          enabled: !blocked,
                          onTap: blocked ? null : () => Navigator.of(context).pop(p),
                          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            blocked
                                ? '${p.code} · Sin stock'
                                : '${p.code} · Stock: ${fmtQty(stock)} ${p.unit}',
                            style: TextStyle(color: blocked ? colors.overdue : colors.muted),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(value,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontFeatures: AppTheme.tabular)),
                              Text(sale ? 'Precio de venta' : 'Último costo',
                                  style: theme.textTheme.bodySmall?.copyWith(color: colors.muted)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
