import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/product_repository.dart';
import '../models/product.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/uuid.dart';

/// Alta y edición de un artículo. Al crearlo, el código es aleatorio
/// («Código automático») o el que escribe el usuario; al editarlo se puede
/// cambiar. El stock y el costo no se editan: cambian con las compras y las
/// ventas.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product, required this.globalFactor, this.currency = r'$'});

  final Product? product;
  final double globalFactor;
  final String currency;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _unit = TextEditingController(text: Product.defaultUnit);
  final _factor = TextEditingController();
  final _repo = ProductRepository();
  final _autoCode = ProductRepository.randomCode();
  bool _codeAuto = true;
  String _typedCode = '';
  String? _codeError;
  bool _active = true;
  bool _saving = false;

  bool get _isNew => widget.product == null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _code.text = p.code;
      _name.text = p.name;
      _unit.text = p.unit;
      _factor.text = p.factor == null ? '' : fmtQty(p.factor!);
      _active = p.active;
    } else {
      _code.text = _autoCode;
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _unit.dispose();
    _factor.dispose();
    super.dispose();
  }

  void _toggleAuto(bool auto) {
    setState(() {
      _codeAuto = auto;
      _codeError = null;
      if (auto) {
        _typedCode = _code.text;
        _code.text = _autoCode;
      } else {
        _code.text = _typedCode;
      }
    });
  }

  bool get _manualCode => !_isNew || !_codeAuto;

  Future<void> _save() async {
    setState(() => _codeError = null);
    if (!_formKey.currentState!.validate()) return;
    final p = widget.product;
    final code = _code.text.trim().toUpperCase();
    // Un código escrito no puede repetirse (el servidor también lo comprueba).
    if (_manualCode && code != p?.code) {
      final owner = await _repo.codeOwner(code, exceptUuid: p?.uuid);
      if (owner != null) {
        setState(() => _codeError = 'Ya lo tiene el artículo «${owner.name}». Escribe otro.');
        return;
      }
    }
    setState(() => _saving = true);
    await _repo.save(
      Product(
        uuid: p?.uuid ?? newUuid(),
        code: code,
        name: _name.text.trim(),
        unit: _unit.text.trim().isEmpty ? Product.defaultUnit : _unit.text.trim().toUpperCase(),
        factor: _factor.text.trim().isEmpty ? null : parseNum(_factor.text),
        active: _active,
      ),
      isNew: _isNew,
      codeAuto: _isNew && _codeAuto,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_isNew
            ? 'Artículo creado con el código $code. Su stock sube al registrar una compra.'
            : 'Artículo guardado.')));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final p = widget.product;
    final factor = parseNum(_factor.text) ?? widget.globalFactor;
    final help = TextStyle(fontSize: 12.5, color: colors.muted);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Nuevo artículo' : 'Editar artículo'),
        actions: [
          IconButton(tooltip: 'Guardar', icon: const Icon(Icons.save), onPressed: _saving ? null : _save),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _code,
              readOnly: !_manualCode,
              style: TextStyle(
                fontFeatures: AppTheme.tabular,
                color: _manualCode ? null : colors.muted,
              ),
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
                LengthLimitingTextInputFormatter(20),
                _UpperCaseFormatter(),
              ],
              decoration: InputDecoration(
                labelText: _manualCode ? 'Código *' : 'Código',
                errorText: _codeError,
                errorMaxLines: 2,
                suffixIcon: _manualCode ? null : const Icon(Icons.lock_outline, size: 18),
              ),
              validator: (v) => _manualCode ? ProductRepository.codeFormatError(v ?? '') : null,
              onChanged: (_) {
                if (_codeError != null) setState(() => _codeError = null);
              },
            ),
            if (_isNew)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _codeAuto,
                onChanged: (v) => _toggleAuto(v ?? true),
                title: const Text('Código automático'),
                subtitle: Text(_codeAuto
                    ? 'Generado al azar. Si ya existiera, se asigna otro al sincronizar.'
                    : 'De 3 a 20 letras sin tildes, cifras o guiones. No puede repetirse.'),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text('Puedes cambiarlo: de 3 a 20 letras sin tildes, cifras o guiones, sin repetir.', style: help),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre del artículo *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Campo obligatorio' : null,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _unit,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Unidad de medida'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _factor,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Factor propio',
                      hintText: '${fmtQty(widget.globalFactor)} (global)',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final n = parseNum(v);
                      return (n == null || n < 0.01 || n > 100) ? 'Entre 0,01 y 100' : null;
                    },
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Vacío usa el factor global (${fmtQty(widget.globalFactor)}). '
              'Precio de venta = costo de la última compra × factor.',
              style: help,
            ),
            if (!_isNew) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('Activo'),
                subtitle: const Text('Un artículo inactivo no aparece al facturar ni al comprar.'),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _row('Stock', '${fmtQty(p!.stock)} ${p.unit}'),
                      _row('Costo (última compra)', p.lastCost > 0 ? fmtMoney(p.lastCost, widget.currency) : '—'),
                      _row('Precio de venta', p.lastCost > 0 ? fmtMoney(p.lastCost * factor, widget.currency) : '—', bold: true),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save),
              label: Text(_isNew ? 'Crear artículo' : 'Guardar cambios'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    final style = bold ? Theme.of(context).textTheme.titleMedium : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(value, style: style?.copyWith(fontFeatures: AppTheme.tabular))],
      ),
    );
  }
}

/// Escribe en mayúsculas, como se guardan los códigos.
class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}
