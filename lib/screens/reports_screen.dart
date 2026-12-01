import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'report_detail_screen.dart';

/// Informes que permite el rol del usuario. Se calculan en el servidor con
/// los datos ya sincronizados, así que necesitan conexión.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Map<String, Object?>>? _reports;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await AuthService.instance.request('GET', '/reports');
      if (!mounted) return;
      setState(() => _reports = (r['reports'] as List).cast<Map<String, Object?>>());
    } on NetworkException {
      if (mounted) setState(() => _error = 'Los informes necesitan conexión con el servidor. Revisa tu conexión e inténtalo de nuevo.');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final reports = _reports;
    return Scaffold(
      appBar: AppBar(title: const Text('Informes')),
      body: _error != null
          ? ReportError(message: _error!, onRetry: _load)
          : reports == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'Calculados con la información ya sincronizada. Las facturas y los pagos '
                        'anulados solo cuentan en el informe de anulaciones.',
                        style: TextStyle(color: colors.muted, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      if (reports.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Text('Tu rol no tiene informes asignados.',
                              textAlign: TextAlign.center, style: TextStyle(color: colors.muted)),
                        ),
                      for (final r in reports)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(Icons.insert_chart_outlined),
                            title: Text(r['title'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(r['description'] as String, style: TextStyle(color: colors.muted)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => ReportDetailScreen(
                                      reportKey: r['key'] as String,
                                      title: r['title'] as String,
                                    ))),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

/// Mensaje de error con botón para reintentar.
class ReportError extends StatelessWidget {
  const ReportError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off, size: 40, color: AppColors.of(context).muted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
