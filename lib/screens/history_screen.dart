import 'package:flutter/material.dart';
import '../models/history_record.dart';
import '../services/history_service.dart';
import '../services/preferences_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fruit_ui.dart';

class HistoryScreen extends StatefulWidget {
  final HistoryService historyService;
  final ValueChanged<FruitRecognitionHistoryRecord>? onOpenRecord;
  final VoidCallback onStartScanning;
  final PreferencesService? preferencesService;

  const HistoryScreen({
    super.key,
    required this.historyService,
    this.onOpenRecord,
    required this.onStartScanning,
    this.preferencesService,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _confirmClear = false;
  String _selectedFruitFilter = 'All Fruits';

  static const List<String> _fruitFilterOptions = [
    'All Fruits',
    'Watermelon',
    'Dragon Fruit',
    'Kiwi',
    'Orange',
  ];

  String _getEmoji(String fruitName) {
    final lower = fruitName.toLowerCase();
    if (lower.contains('watermelon')) return '🍉';
    if (lower.contains('dragon')) return '🐉';
    if (lower.contains('kiwi')) return '🥝';
    if (lower.contains('orange')) return '🍊';
    return '🍎';
  }

  String _formatWhen(DateTime dt) {
    final now = DateTime.now();
    final timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      return 'Today · $timeStr';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (dt.day == yesterday.day && dt.month == yesterday.month && dt.year == yesterday.year) {
      return 'Yesterday · $timeStr';
    }
    return '${dt.day}/${dt.month}/${dt.year} · $timeStr';
  }

  bool _matchesFilter(FruitRecognitionHistoryRecord r, String filter) {
    if (filter == 'All Fruits') return true;
    final f = filter.toLowerCase().trim();
    // Check in recognizedFruits
    for (final rf in r.recognizedFruits) {
      final name = rf.fruitName.toLowerCase();
      if (f.contains('dragon') && name.contains('dragon')) return true;
      if (f.contains('water') && name.contains('water')) return true;
      if (f.contains('kiwi') && name.contains('kiwi')) return true;
      if (f.contains('orange') && name.contains('orange')) return true;
      if (name.contains(f)) return true;
    }
    // Check in boundingBoxes
    for (final b in r.boundingBoxes) {
      final name = b.fruitType.toLowerCase();
      if (f.contains('dragon') && name.contains('dragon')) return true;
      if (f.contains('water') && name.contains('water')) return true;
      if (f.contains('kiwi') && name.contains('kiwi')) return true;
      if (f.contains('orange') && name.contains('orange')) return true;
      if (name.contains(f)) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final records = widget.historyService.records;
    final totalScans = records.length;

    // Filter records by selected capsule filter
    final filteredRecords = _selectedFruitFilter == 'All Fruits'
        ? records
        : records.where((r) => _matchesFilter(r, _selectedFruitFilter)).toList();

    // Calculate stats across all records
    final counts = <String, int>{};
    for (final r in records) {
      final fruit = r.recognizedFruits.isNotEmpty ? r.recognizedFruits.first.fruitName : 'Fruit';
      counts[fruit] = (counts[fruit] ?? 0) + 1;
    }

    String topFruit = '';
    int topCount = 0;
    for (final e in counts.entries) {
      if (e.value > topCount) {
        topCount = e.value;
        topFruit = e.key;
      }
    }

    final agreedCount = records.where((r) => (r.confidence ?? 0.8) >= 0.7).length;
    final agreedPct = totalScans > 0 ? ((agreedCount / totalScans) * 100).toInt() : 100;

    return Scaffold(
      backgroundColor: AppTheme.darkCanvas,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            PageHeader(
              eyebrow: 'History',
              title: 'Your past scans',
              subtitle: 'Every photo you identify is saved here, on this device only.',
              right: totalScans > 0
                  ? (_confirmClear
                      ? Row(
                          children: [
                            const Text(
                              "Delete all? ",
                              style: TextStyle(color: AppTheme.textSlate400, fontSize: 12),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                widget.historyService.clearAll();
                                setState(() => _confirmClear = false);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.rose,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              ),
                              child: const Text('Yes, delete all'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => setState(() => _confirmClear = false),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              ),
                              child: const Text('Keep them'),
                            ),
                          ],
                        )
                      : OutlinedButton.icon(
                          onPressed: () => setState(() => _confirmClear = true),
                          icon: const Icon(Icons.delete_outline_rounded, size: 16),
                          label: const Text('Clear history'),
                        ))
                  : null,
            ),

            const SizedBox(height: 18),

            // -----------------------------------------------------------------
            // CAPSULE-STYLE FRUIT FILTER OPTIONS
            // All Fruits, Watermelon, Dragon Fruit, Kiwi, Orange
            // -----------------------------------------------------------------
            _buildCapsuleFilters(),

            const SizedBox(height: 22),

            if (totalScans == 0) ...[
              // Empty State
              Container(
                padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.02),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    style: BorderStyle.solid,
                  ),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppTheme.lime300.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.access_time_rounded,
                        color: AppTheme.lime300,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No scans yet',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Take or upload a photo on the Dashboard and it will be saved here automatically.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSlate400, fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: widget.onStartScanning,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Go to Dashboard'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // 3 Metric Cards Row (Total scans, Most scanned fruit, Models agree)
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 600;
                  final stat1 = _buildStatCard('TOTAL SCANS', '$totalScans');
                  final stat2 = _buildStatCard(
                    'MOST SCANNED FRUIT',
                    topCount > 0 ? '${_getEmoji(topFruit)} $topFruit × $topCount' : '—',
                  );
                  final stat3 = _buildStatCard('MODELS AGREE', '$agreedPct% of scans');

                  if (isWide) {
                    return Row(
                      children: [
                        Expanded(child: stat1),
                        const SizedBox(width: 12),
                        Expanded(child: stat2),
                        const SizedBox(width: 12),
                        Expanded(child: stat3),
                      ],
                    );
                  } else {
                    return Column(
                      children: [
                        stat1,
                        const SizedBox(height: 10),
                        stat2,
                        const SizedBox(height: 10),
                        stat3,
                      ],
                    );
                  }
                },
              ),

              const SizedBox(height: 22),

              // Past Scans List or Filter Empty State
              if (filteredRecords.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      Text(
                        _getEmoji(_selectedFruitFilter),
                        style: const TextStyle(fontSize: 32),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No $_selectedFruitFilter scans found',
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Scans containing $_selectedFruitFilter will appear here.',
                        style: const TextStyle(color: AppTheme.textSlate500, fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _selectedFruitFilter = 'All Fruits'),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Show All Fruits'),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredRecords.length,
                  separatorBuilder: (ctx, i) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final item = filteredRecords[i];
                    final fruit = item.recognizedFruits.isNotEmpty ? item.recognizedFruits.first.fruitName : 'Fruit';
                    final emoji = _getEmoji(fruit);
                    final conf = ((item.confidence ?? 0.94) * 100).toInt();

                    return InkWell(
                      onTap: () => widget.onOpenRecord?.call(item),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        ),
                        child: Row(
                          children: [
                            // Thumbnail
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0D1319),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: item.imageBytes != null
                                  ? Image.memory(item.imageBytes!, fit: BoxFit.cover)
                                  : Center(child: Text(emoji, style: const TextStyle(fontSize: 24))),
                            ),
                            const SizedBox(width: 14),

                            // Info
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        fruit,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FruitPill(
                                        tone: PillTone.neutral,
                                        child: Text(item.modelUsed.displayName),
                                      ),
                                      const SizedBox(width: 6),
                                      FruitPill(
                                        tone: PillTone.lime,
                                        child: Text('$conf% conf'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.access_time_rounded, size: 11, color: AppTheme.textSlate500),
                                      const SizedBox(width: 4),
                                      Text(
                                        _formatWhen(item.dateTime),
                                        style: const TextStyle(color: AppTheme.textSlate500, fontSize: 11),
                                      ),
                                      if (item.totalCount > 1) ...[
                                        const SizedBox(width: 12),
                                        const Icon(Icons.grain_rounded, size: 11, color: AppTheme.textSlate500),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${item.totalCount} items detected',
                                          style: const TextStyle(color: AppTheme.textSlate500, fontSize: 11),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppTheme.textSlate600,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCapsuleFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: _fruitFilterOptions.map((fruitName) {
          final isSelected = _selectedFruitFilter == fruitName;
          final emoji = fruitName == 'All Fruits' ? '' : _getEmoji(fruitName);

          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: InkWell(
              onTap: () {
                setState(() {
                  _selectedFruitFilter = fruitName;
                });
              },
              borderRadius: BorderRadius.circular(999),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF202A1C)
                      : const Color(0xFF14181F),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected
                        ? AppTheme.lime300
                        : const Color(0xFF262C36),
                    width: isSelected ? 1.8 : 1.0,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: AppTheme.lime300.withValues(alpha: 0.18),
                            blurRadius: 8,
                            spreadRadius: 0.5,
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (emoji.isNotEmpty) ...[
                      Text(emoji, style: const TextStyle(fontSize: 14)),
                      const SizedBox(width: 7),
                    ],
                    Text(
                      fruitName,
                      style: TextStyle(
                        color: isSelected ? AppTheme.lime300 : const Color(0xFFCBD5E1),
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 13,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatCard(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: AppTheme.textSlate500,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
