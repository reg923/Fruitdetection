import 'package:flutter/material.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

class AppTopNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelectPage;
  final bool isBackendConnected;
  final PreferencesService? preferencesService;

  const AppTopNav({
    super.key,
    required this.selectedIndex,
    required this.onSelectPage,
    required this.isBackendConnected,
    this.preferencesService,
  });

  static const List<Map<String, dynamic>> navItems = [
    {
      'title': 'Scan & Detect',
      'icon': Icons.center_focus_strong_outlined,
      'activeIcon': Icons.center_focus_strong,
    },
    {
      'title': 'Model Comparison',
      'icon': Icons.compare_arrows_outlined,
      'activeIcon': Icons.compare_arrows,
    },
    {
      'title': 'History',
      'icon': Icons.history_outlined,
      'activeIcon': Icons.history,
    },
    {
      'title': 'Settings',
      'icon': Icons.settings_outlined,
      'activeIcon': Icons.settings,
    },
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isFarmerMode = preferencesService?.isFarmerMode ?? true;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? (isDark ? AppTheme.surfaceDark : AppTheme.surfaceWhite),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline,
            width: 1.2,
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 680;
            final isVeryNarrow = constraints.maxWidth < 420;

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 12 : 24,
                vertical: 10,
              ),
              child: Row(
                children: [
                  // Logo & Brand Name
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelectPage(0),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0E1116),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.lime300.withValues(alpha: 0.35),
                                  width: 1.0,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Image.asset(
                                'assets/images/logo_icon.png',
                                width: 38,
                                height: 38,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'FRUITSCAN',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: isCompact ? 15 : 17,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                            letterSpacing: 1.0,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Text(
                                    'FRUIT RECOGNITION AI',
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.lime300,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Mode Toggle Button (Farmer Mode vs Technical Mode)
                  if (preferencesService != null) ...[
                    Material(
                      color: isFarmerMode
                          ? (isDark ? AppTheme.surfaceMutedDark : AppTheme.surfaceLichen)
                          : (isDark ? const Color(0xFF3B2F1C) : AppTheme.statusPendingBg),
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        onTap: () => preferencesService!.toggleInterfaceMode(),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isVeryNarrow ? 8 : 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isFarmerMode
                                  ? AppTheme.lichen
                                  : AppTheme.butternutSquash,
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isFarmerMode ? Icons.agriculture : Icons.analytics_outlined,
                                size: 16,
                                color: isFarmerMode
                                    ? (isDark ? AppTheme.lichen : AppTheme.greenhouse)
                                    : (isDark ? AppTheme.butternutSquash : AppTheme.textPrimary),
                              ),
                              if (!isVeryNarrow) ...[
                                const SizedBox(width: 6),
                                Text(
                                  isFarmerMode ? 'Farmer Mode' : 'Technical Mode',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: isFarmerMode
                                        ? (isDark ? AppTheme.lichen : AppTheme.greenhouse)
                                        : (isDark ? AppTheme.butternutSquash : AppTheme.textPrimary),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],

                  // Quick Theme Toggle (Light / Dark)
                  if (preferencesService != null) ...[
                    IconButton(
                      icon: Icon(
                        isDark ? Icons.light_mode : Icons.dark_mode_outlined,
                        size: 20,
                        color: isDark ? AppTheme.butternutSquash : AppTheme.textSecondary,
                      ),
                      tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                      onPressed: () {
                        preferencesService!.setThemeMode(
                          isDark ? ThemeMode.light : ThemeMode.dark,
                        );
                      },
                    ),
                    const SizedBox(width: 4),
                  ],

                  // Desktop/Tablet Navigation Items (or Mobile Status Badge)
                  if (!isCompact)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: navItems.asMap().entries.map((entry) {
                        final index = entry.key;
                        final item = entry.value;
                        final isSelected = selectedIndex == index;

                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Material(
                            color: isSelected
                                ? (isDark ? AppTheme.surfaceMutedDark : AppTheme.primaryLight)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              onTap: () => onSelectPage(index),
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isSelected
                                          ? item['activeIcon']
                                          : item['icon'],
                                      size: 19,
                                      color: isSelected
                                          ? (isDark ? const Color(0xFF6FBAAA) : AppTheme.greenhouse)
                                          : (isDark ? AppTheme.textLightSecondary : AppTheme.textSecondary),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      item['title'] as String,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: isSelected
                                            ? (isDark ? const Color(0xFF6FBAAA) : AppTheme.greenhouse)
                                            : (isDark ? AppTheme.textLight : AppTheme.textPrimary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    )
                  else
                    StatusBadge(
                      label: isBackendConnected ? 'Online' : 'Offline',
                      variant: isBackendConnected
                          ? BadgeVariant.success
                          : BadgeVariant.neutral,
                      icon: isBackendConnected
                          ? Icons.cloud_done
                          : Icons.cloud_off,
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
