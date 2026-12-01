import 'package:flutter/material.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import 'fruit_ui.dart';

class AppSideNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelectPage;
  final bool isBackendConnected;
  final PreferencesService preferencesService;
  final int historyCount;
  final bool isDrawer;

  const AppSideNav({
    super.key,
    required this.selectedIndex,
    required this.onSelectPage,
    required this.isBackendConnected,
    required this.preferencesService,
    this.historyCount = 0,
    this.isDrawer = false,
  });

  @override
  Widget build(BuildContext context) {
    final name = preferencesService.userName.trim().isNotEmpty
        ? preferencesService.userName.trim()
        : 'Farmer';
    final farm = preferencesService.farmName.trim().isNotEmpty
        ? preferencesService.farmName.trim()
        : 'My Farm';

    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: AppTheme.darkSidebar,
        border: Border(
          right: BorderSide(
            color: Color(0x14FFFFFF), // white/0.07
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Brand
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: InkWell(
                onTap: () => onSelectPage(0),
                borderRadius: BorderRadius.circular(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1116),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.lime300.withValues(alpha: 0.35),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.lime300.withValues(alpha: 0.15),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/logo_icon.png',
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FRUITSCAN',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'FRUIT RECOGNITION AI',
                            style: TextStyle(
                              color: AppTheme.textSlate400,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),
            // Menu Label
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Text(
                'MENU',
                style: TextStyle(
                  color: AppTheme.textSlate600,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2.0,
                ),
              ),
            ),
            const SizedBox(height: 4),

            // Navigation Items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  _buildNavItem(
                    index: 0,
                    icon: Icons.dashboard_outlined,
                    activeIcon: Icons.dashboard_rounded,
                    label: 'Dashboard',
                  ),
                  _buildNavItem(
                    index: 1,
                    icon: Icons.history_outlined,
                    activeIcon: Icons.history_rounded,
                    label: 'History',
                    badgeCount: historyCount,
                  ),
                  _buildNavItem(
                    index: 2,
                    icon: Icons.settings_outlined,
                    activeIcon: Icons.settings_rounded,
                    label: 'Settings',
                  ),
                  _buildNavItem(
                    index: 3,
                    icon: Icons.bar_chart_rounded,
                    activeIcon: Icons.bar_chart_rounded,
                    label: 'Model Metrics',
                  ),
                ],
              ),
            ),

            // Profile at the Bottom of the Navigation Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // User Profile Button (Navigates to dedicated Profile Page index 4)
                  InkWell(
                    onTap: () => onSelectPage(4),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: selectedIndex == 4
                            ? AppTheme.lime300.withValues(alpha: 0.08)
                            : Colors.white.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selectedIndex == 4
                              ? AppTheme.lime300.withValues(alpha: 0.4)
                              : const Color(0x14FFFFFF),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          FruitAvatar(name: name, size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  farm,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textSlate500,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppTheme.textSlate500,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    int? badgeCount,
  }) {
    final active = selectedIndex == index;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: () => onSelectPage(index),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: active ? AppTheme.lime300.withValues(alpha: 0.09) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: active ? AppTheme.lime300 : Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  active ? activeIcon : icon,
                  color: active ? AppTheme.limeDarkText : AppTheme.textSlate400,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: active ? Colors.white : AppTheme.textSlate400,
                    fontSize: 14,
                    fontWeight: active ? FontWeight.bold : FontWeight.w600,
                  ),
                ),
              ),
              if (badgeCount != null && badgeCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: AppTheme.textSlate300,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else if (active)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.lime300,
                  size: 15,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
