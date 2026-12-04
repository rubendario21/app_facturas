import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../data/invoice_repository.dart';
import '../data/issuer_repository.dart';
import '../models/account_statement.dart';
import '../models/issuer.dart';
import '../services/pdf_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'invoice_detail_screen.dart';
import 'pdf_preview_screen.dart';

/// Estado de cuenta de un cliente: lo que debe hoy, factura por factura, con
/// botones para ver el PDF y compartirlo (WhatsApp, correo...).
class AccountStatementScreen extends StatefulWidget {
  /// Clave del cliente (ver [clientKey]).
  final String clientKey;

  const AccountStatementScreen({super.key, required this.clientKey});

  @override
  State<AccountStatementScreen> createState() => _AccountStatementScreenState();
}

class _AccountStatementScreenState extends State<AccountStatementScreen> {
  AccountStatement? _statement;
  Issuer _issuer = const Issuer();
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
      _statement = AccountStatement.forClient(invoices, widget.clientKey);
      _issuer = issuer;
      _loading = false;
    });
  }

  String _money(double v) => fmtMoney(v, _issuer.currency);

  void _openPdf() {
    final s = _statement!;
    final issuer = _issuer;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PdfPreviewScreen(
        title: 'Estado de cuenta',
        fileName: PdfService.statementFileName(s),
        builder: () => PdfService.buildStatement(s, issuer),
      ),
    ));
  }

  Future<void> _share() async {
    final s = _statement!;
    final bytes = await PdfService.buildStatement(s, _issuer);
    await Printing.sharePdf(bytes: bytes, filename: PdfService.statementFileName(s));
  }

  @override
  Widget build(BuildContext context) {
    final s = _statement;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Estado de cuenta')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (s == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Estado de cuenta')),
        body: const Center(child: Text('Este cliente ya no tiene facturas.')),
      );
    }
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final money = theme.textTheme.titleMedium
        ?.copyWith(fontFeatures: AppTheme.tabular, fontWeight: FontWeight.w600);

    return Scaffold(
      appBar: AppBar(title: const Text('Estado de cuenta')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(s.clientName, style: theme.textTheme.titleLarge),
          if (s.clientTaxId.isNotEmpty)
            Text(s.clientTaxId, style: TextStyle(color: colors.muted)),
          Text('Fecha de corte: ${fmtDate(s.date)}', style: TextStyle(color: colors.muted)),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: s.isClear
                  ? Row(children: [
                      Icon(Icons.check_circle_outline, color: colors.paid),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('Sin saldo pendiente: está al día.')),
                    ])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Total adeudado', style: TextStyle(color: colors.muted)),
                        Text(_money(s.balance),
                            style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700, fontFeatures: AppTheme.tabular)),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: _figure('Vencido', _money(s.overdue),
                              s.overdueCents > 0 ? colors.overdue : null)),
                          Expanded(child: _figure('Por vencer', _money(s.current), null)),
                          Expanded(child: _figure('Facturas', '${s.lines.length}', null)),
                        ]),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          for (final l in s.lines)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                onTap: l.invoice.id == null
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => InvoiceDetailScreen(invoiceId: l.invoice.id!))),
                title: Text(l.invoice.number ?? 'Sin número aún'),
                subtitle: Text(
                  [
                    'Fecha ${fmtDate(l.invoice.issueDate)}',
                    if (l.invoice.dueDate != null) 'vence ${fmtDate(l.invoice.dueDate!)}',
                    if (l.invoice.paidAmount > 0) 'abonado ${_money(l.invoice.paidAmount)}',
                  ].join(' · '),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_money(l.invoice.balance), style: money),
                    Text(
                      l.daysLate > 0
                          ? '${l.daysLate} ${l.daysLate == 1 ? 'día' : 'días'} de atraso'
                          : 'Al día',
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: l.daysLate > 0 ? colors.overdue : colors.muted),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Ver PDF'),
                  onPressed: _openPdf,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.share),
                  label: const Text('Enviar PDF'),
                  onPressed: _share,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _figure(String label, String value, Color? color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: AppColors.of(context).muted, fontSize: 12)),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: color,
                  fontFeatures: AppTheme.tabular)),
        ],
      );
}
