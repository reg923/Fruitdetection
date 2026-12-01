import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum BadgeVariant {
  pending,
  success,
  info,
  warning,
  alert,
  neutral,
}

class StatusBadge extends StatelessWidget {
  final String label;
  final BadgeVariant variant;
  final IconData? icon;
  final bool isLarge;

  const StatusBadge({
    super.key,
    required this.label,
    this.variant = BadgeVariant.neutral,
    this.icon,
    this.isLarge = false,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    Color border;

    switch (variant) {
      case BadgeVariant.pending:
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFF92400E);
        border = const Color(0xFFFDE68A);
        break;
      case BadgeVariant.success:
        bg = const Color(0xFFDCFCE7);
        fg = const Color(0xFF166534);
        border = const Color(0xFFBBF7D0);
        break;
      case BadgeVariant.warning:
        bg = const Color(0xFFFFEDD5);
        fg = const Color(0xFFC2410C);
        border = const Color(0xFFFED7AA);
        break;
      case BadgeVariant.alert:
        bg = AppTheme.statusAlertBg;
        fg = AppTheme.cinnamonSpice;
        border = AppTheme.cinnamonSpice.withValues(alpha: 0.3);
        break;
      case BadgeVariant.info:
        bg = const Color(0xFFE0F2FE);
        fg = const Color(0xFF075985);
        border = const Color(0xFFBAE6FD);
        break;
      case BadgeVariant.neutral:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
        border = const Color(0xFFE2E8F0);
        break;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isLarge ? 14 : 10,
        vertical: isLarge ? 8 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: isLarge ? 16 : 13,
              color: fg,
            ),
            SizedBox(width: isLarge ? 6 : 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: isLarge ? 14 : 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
