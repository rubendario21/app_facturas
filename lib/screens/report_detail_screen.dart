import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'reports_screen.dart';

/// Un informe: cifras principales, periodo (si lo usa) y detalle, con los
/// mismos datos que en el portal web.
class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({super.key, required this.reportKey, required this.title});

  final String reportKey;
  final String title;

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  Map<String, Object?>? _report;
  String? _error;
  bool _loading = true;
  DateTimeRange? _period;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final p = _period;
    final query = p == null ? '' : '?from=${ymd(p.start)}&to=${ymd(p.end)}';
    try {
      final r = await AuthService.instance.request('GET', '/reports/${widget.reportKey}$query');
      if (!mounted) return;
      setState(() {
        _report = r;
        _loading = false;
        if (r['from'] != null && r['to'] != null) {
          _period = DateTimeRange(start: DateTime.parse(r['from'] as String), end: DateTime.parse(r['to'] as String));
        }
      });
    } on NetworkException {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Los informes necesitan conexión con el servidor. Revisa tu conexión e inténtalo de nuevo.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  void _setPeriod(DateTime start, DateTime end) {
    _period = DateTimeRange(start: start, end: end);
    _load();
  }

  Future<void> _pickPeriod() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _period,
    );
    if (picked != null) _setPeriod(picked.start, picked.end);
  }

  /// Valor de una cifra o celda según su tipo (como en el portal).
  String _value(Object? v, String type, String currency) {
    if (v == null || v == '') return '—';
    final n = v is num ? v.toDouble() : double.tryParse('$v');
    String oneDecimal(double x) => NumberFormat('#,##0.#', 'es').format(x);
    return switch (type) {
      'money' => n == null ? '$v' : fmtMoney(n, currency),
      'count' => n == null ? '$v' : NumberFormat('#,##0', 'es').format(n),
      'percent' => n == null ? '$v' : '${oneDecimal(n)} %',
      'days' => n == null ? '$v' : '${oneDecimal(n)} ${n == 1 ? 'día' : 'días'}',
      'date' => fmtDate(DateTime.parse('$v')),
      _ => '$v',
    };
  }

  Color? _tone(String? tone, AppColors colors) => switch (tone) {
        'paid' => colors.paid,
        'overdue' => colors.overdue,
        'pending' => colors.pending,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final r = _report;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _error != null && r == null
          ? ReportError(message: _error!, onRetry: _load)
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(onRefresh: _load, child: _content(r)),
    );
  }

  Widget _content(Map<String, Object?> r) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final currency = r['currency'] as String? ?? r'$';
    final summary = (r['summary'] as List).cast<Map<String, Object?>>();
    final columns = (r['columns'] as List).cast<Map<String, Object?>>();
    final rows = (r['rows'] as List).cast<List<Object?>>();
    final now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(r['description'] as String? ?? '', style: TextStyle(color: colors.muted)),
        if (_loading) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: colors.overdue)),
          ),
        if (r['uses_period'] == true) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, start, end) in [
                ('Este mes', DateTime(now.year, now.month), DateTime(now.year, now.month + 1, 0)),
                ('Mes pasado', DateTime(now.year, now.month - 1), DateTime(now.year, now.month, 0)),
                ('Este año', DateTime(now.year), DateTime(now.year, 12, 31)),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _period != null &&
                      dateOnly(_period!.start) == start &&
                      dateOnly(_period!.end) == end,
                  onSelected: _loading ? null : (_) => _setPeriod(start, end),
                ),
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(_period == null ? 'Elegir fechas' : '${fmtDate(_period!.start)} – ${fmtDate(_period!.end)}'),
                onPressed: _loading ? null : _pickPeriod,
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        // Cifras principales, de dos en dos.
        LayoutBuilder(builder: (context, box) {
          final width = (box.maxWidth - 8) / 2;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in summary)
                SizedBox(
                  width: width,
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s['label'] as String, style: TextStyle(fontSize: 12.5, color: colors.muted)),
                          const SizedBox(height: 4),
                          Text(
                            _value(s['value'], s['type'] as String? ?? 'text', currency),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppTheme.tabular,
                              color: _tone(s['tone'] as String?, colors),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
        const SizedBox(height: 16),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(r['empty'] as String? ?? 'Sin datos.',
                textAlign: TextAlign.center, style: TextStyle(color: colors.muted)),
          )
        else
          // Detalle: cada fila es una tarjeta; la primera columna es el título.
          for (final row in rows)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(_value(row[0], columns[0]['type'] as String? ?? 'text', currency),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    for (var c = 1; c < columns.length && c < row.length; c++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(child: Text(columns[c]['label'] as String, style: TextStyle(color: colors.muted))),
                            const SizedBox(width: 12),
                            Text(_value(row[c], columns[c]['type'] as String? ?? 'text', currency),
                                style: const TextStyle(fontFeatures: AppTheme.tabular)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
        if (r['note'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(r['note'] as String, style: TextStyle(fontSize: 12.5, color: colors.muted)),
          ),
      ],
    );
  }
}
