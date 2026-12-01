import 'package:flutter/material.dart';

import '../services/counting_service.dart';
import '../services/history_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fruit_ui.dart';

class ProfileScreen extends StatefulWidget {
  final PreferencesService preferencesService;
  final HistoryService historyService;
  final CountingService? countingService;
  final ValueChanged<int>? onNavigate;

  const ProfileScreen({
    super.key,
    required this.preferencesService,
    required this.historyService,
    this.countingService,
    this.onNavigate,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _farmController;
  late final TextEditingController _emailController;

  @override
  void initState() {
    super.initState();
    final pref = widget.preferencesService;
    _nameController = TextEditingController(text: pref.userName);
    _farmController = TextEditingController(text: pref.farmName);
    _emailController = TextEditingController(text: pref.userEmail);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _farmController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _saveProfile() {
    widget.preferencesService.updateProfile(
      name: _nameController.text.trim(),
      farm: _farmController.text.trim(),
      role: widget.preferencesService.userRole,
      email: _emailController.text.trim(),
      location: widget.preferencesService.userLocation,
    );
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profile saved successfully!'),
        backgroundColor: AppTheme.lime300,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pref = widget.preferencesService;
    final records = widget.historyService.records;
    final totalScans = records.length;
    int totalPieces = 0;
    for (final r in records) {
      totalPieces += r.totalCount;
    }

    return Scaffold(
      backgroundColor: AppTheme.darkCanvas,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeader(
              eyebrow: 'Profile',
              title: 'Profile',
              subtitle: 'Manage your personal details and farm identification.',
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 850;

                final leftCard = FruitCard(
                  title: 'Farmer Identity',
                  subtitle: 'Displayed across your scans and menu',
                  icon: const Icon(Icons.person_outline_rounded),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          FruitAvatar(name: pref.userName, size: 56),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pref.userName.trim().isNotEmpty
                                      ? pref.userName
                                      : 'Farmer',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  pref.farmName.trim().isNotEmpty
                                      ? pref.farmName
                                      : 'My Farm',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.lime300,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildInputLabel('FULL NAME'),
                      const SizedBox(height: 6),
                      _buildTextField(_nameController, 'e.g. Maria Santos'),
                      const SizedBox(height: 14),
                      _buildInputLabel('FARM OR ORCHARD NAME'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        _farmController,
                        'e.g. Green Valley Fruit Farm',
                      ),
                      const SizedBox(height: 14),
                      _buildInputLabel('EMAIL ADDRESS'),
                      const SizedBox(height: 6),
                      _buildTextField(
                        _emailController,
                        'e.g. maria@fruitfarm.com',
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: _saveProfile,
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: const Text('Save Profile'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.lime300,
                          foregroundColor: AppTheme.limeDarkText,
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                            horizontal: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                );

                final rightCard = Column(
                  children: [
                    FruitCard(
                      title: 'Activity Statistics',
                      subtitle: 'Harvest inspections recorded on this device',
                      icon: const Icon(Icons.analytics_outlined),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              _buildMetricItem(
                                'TOTAL SCANS',
                                '$totalScans',
                                Icons.qr_code_scanner_rounded,
                              ),
                              const SizedBox(width: 12),
                              _buildMetricItem(
                                'FRUITS DETECTED',
                                '$totalPieces',
                                Icons.apple_rounded,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.03),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: Row(
                              children: const [
                                Icon(
                                  Icons.verified_user_outlined,
                                  color: AppTheme.lime300,
                                  size: 20,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'All profile information and inspection logs remain private and stored only on this device.',
                                    style: TextStyle(
                                      color: AppTheme.textSlate400,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: leftCard),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: rightCard),
                    ],
                  );
                } else {
                  return Column(
                    children: [leftCard, const SizedBox(height: 16), rightCard],
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hint) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: Colors.white, fontSize: 13.5),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppTheme.textSlate600),
        filled: true,
        fillColor: Colors.black.withValues(alpha: 0.25),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0x1AFFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.lime300),
        ),
      ),
    );
  }

  Widget _buildInputLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.bold,
        color: AppTheme.textSlate500,
        letterSpacing: 1.4,
      ),
    );
  }

  Widget _buildMetricItem(String label, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: AppTheme.lime300),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSlate500,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
