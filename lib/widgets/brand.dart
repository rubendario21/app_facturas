import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Nombre de la aplicación.
const appName = 'Vendora';

/// Logo completo de Vendora; en tema oscuro, la versión con letras blancas.
class VendoraLogo extends StatelessWidget {
  const VendoraLogo({super.key, this.height = 96});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? 'assets/brand/logo_on_dark.png' : 'assets/brand/logo.png',
      height: height,
      fit: BoxFit.contain,
      semanticLabel: appName,
    );
  }
}

/// Símbolo de Vendora (el carrito), para espacios pequeños.
class VendoraMark extends StatelessWidget {
  const VendoraMark({super.key, this.height = 18});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? 'assets/brand/mark_on_dark.png' : 'assets/brand/mark.png',
      height: height,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
  }
}

/// Nombre del negocio con la firma "by Vendora" debajo.
class BusinessTitle extends StatelessWidget {
  const BusinessTitle({super.key, required this.businessName, this.trailing});

  final String businessName;

  /// Junto al nombre (p. ej. la flecha para cambiar de negocio).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(businessName,
                  overflow: TextOverflow.ellipsis, style: theme.appBarTheme.titleTextStyle ?? theme.textTheme.titleLarge),
            ),
            if (trailing != null) trailing!,
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('by ', style: TextStyle(fontSize: 12, color: colors.muted, fontWeight: FontWeight.w500)),
            Text(appName,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: theme.brightness == Brightness.dark ? AppTheme.amber : AppTheme.orange,
                )),
            const SizedBox(width: 4),
            const VendoraMark(height: 11),
          ],
        ),
      ],
    );
  }
}
