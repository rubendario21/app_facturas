import 'package:flutter/material.dart';

import '../data/issuer_repository.dart';
import '../data/product_repository.dart';
import '../data/purchase_repository.dart';
import '../models/issuer.dart';
import '../models/product.dart';
import '../models/purchase.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/uuid.dart';
import '../widgets/product_picker.dart';

/// Nueva compra: suma el stock de sus artículos y fija su costo (el de esta
/// compra pasa a ser el último). Funciona sin conexión.
class PurchaseFormScreen extends StatefulWidget {
  const PurchaseFormScreen({super.key});

  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _Line {
  Product? product;
  final quantity = TextEditingController(text: '1');
  final cost = TextEditingController();

  double get total => (parseNum(quantity.text) ?? 0) * (parseNum(cost.text) ?? 0);

  void dispose() {
    quantity.dispose();
    cost.dispose();
  }
}

class _PurchaseFormScreenState extends State<PurchaseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _supplier = TextEditingController();
  final _document = TextEditingController();
  final _notes = TextEditingController();
  final _lines = <_Line>[_Line()];
  DateTime _date = dateOnly(DateTime.now());
  List<Product> _products = const [];
  Issuer _issuer = const Issuer();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    ProductRepository().list(onlyActive: true).then((p) => mounted ? setState(() => _products = p) : null);
    IssuerRepository().get().then((i) => mounted ? setState(() => _issuer = i) : null);
  }

  @override
  void dispose() {
    _supplier.dispose();
    _document.dispose();
    _notes.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(_Line line) async {
    final p = await showProductPicker(context,
        products: _products, mode: PickerMode.purchase, globalFactor: _issuer.saleFactor, currency: _issuer.currency);
    if (p == null) return;
    setState(() {
      line.product = p;
      if (line.cost.text.trim().isEmpty && p.lastCost > 0) line.cost.text = fmtQty(p.lastCost);
    });
  }

  Future<void> _save() async {
    if (_lines.any((l) => l.product == null)) {
      _message('Elige el artículo de cada línea.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await PurchaseRepository().create(Purchase(
      uuid: newUuid(),
      date: _date,
      supplier: _supplier.text.trim(),
      document: _document.text.trim(),
      notes: _notes.text.trim(),
      items: [
        for (final l in _lines)
          PurchaseItem(productUuid: l.product!.uuid, quantity: parseNum(l.quantity.text)!, unitCost: parseNum(l.cost.text)!),
      ],
    ));
    if (!mounted) return;
    _message('Compra registrada. El stock ya está actualizado; el número se asigna al sincronizar.');
    Navigator.of(context).pop(true);
  }

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  String? _number(String? v, {bool positive = false}) {
    final n = parseNum(v ?? '');
    if (n == null) return 'Número no válido';
    if (n < 0 || (positive && n == 0)) return 'Valor no válido';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final total = _lines.fold<double>(0, (s, l) => s + l.total);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nueva compra'),
        actions: [IconButton(tooltip: 'Guardar', icon: const Icon(Icons.save), onPressed: _saving ? null : _save)],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) setState(() => _date = d);
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Fecha', suffixIcon: Icon(Icons.calendar_today)),
                child: Text(fmtDate(_date)),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _supplier,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Proveedor'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _document,
              decoration: const InputDecoration(labelText: 'Factura o remisión del proveedor'),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(child: Text('Artículos', style: theme.textTheme.titleMedium)),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Añadir'),
                  onPressed: () => setState(() => _lines.add(_Line())),
                ),
              ],
            ),
            if (_products.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Primero crea los artículos en Inventario.', style: TextStyle(color: colors.overdue)),
              ),
            for (var i = 0; i < _lines.length; i++) _lineCard(i),
            const SizedBox(height: 8),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Observaciones'),
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total', style: theme.textTheme.titleMedium),
                    Text(fmtMoney(total, _issuer.currency),
                        style: theme.textTheme.titleMedium?.copyWith(fontFeatures: AppTheme.tabular)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save),
              label: const Text('Registrar compra'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lineCard(int index) {
    final line = _lines[index];
    final colors = AppColors.of(context);
    final p = line.product;
    return Card(
      key: ObjectKey(line),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _pick(line),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                          labelText: 'Artículo *', suffixIcon: Icon(Icons.search)),
                      child: Text(p?.name ?? 'Elegir del inventario',
                          style: TextStyle(color: p == null ? colors.muted : null)),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close),
                  onPressed: _lines.length == 1
                      ? null
                      : () {
                          setState(() => _lines.removeAt(index));
                          WidgetsBinding.instance.addPostFrameCallback((_) => line.dispose());
                        },
                ),
              ],
            ),
            if (p != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4),
                  child: Text(
                    '${p.code} · Stock actual: ${fmtQty(p.stock)} ${p.unit} · Último costo: '
                    '${p.lastCost > 0 ? fmtMoney(p.lastCost, _issuer.currency) : '—'}',
                    style: TextStyle(fontSize: 12.5, color: colors.muted),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 90,
                    child: TextFormField(
                      controller: line.quantity,
                      decoration: InputDecoration(labelText: 'Cant.', suffixText: p?.unit),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) => _number(v, positive: true),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: line.cost,
                      decoration: InputDecoration(labelText: 'Costo unit.', prefixText: '${_issuer.currency} '),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: _number,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(fmtMoney(line.total, _issuer.currency),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: AppTheme.tabular)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
