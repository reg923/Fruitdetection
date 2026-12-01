import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ai_model_info.dart';
import '../models/history_record.dart';

class FruitHarvestSummary {
  final int totalFruitsCounted;
  final int totalSessions;
  final Map<String, int> varietyCounts;
  final Map<String, double> varietyPercentages;
  final String mostCountedVariety;

  const FruitHarvestSummary({
    required this.totalFruitsCounted,
    required this.totalSessions,
    required this.varietyCounts,
    required this.varietyPercentages,
    required this.mostCountedVariety,
  });

  factory FruitHarvestSummary.empty() {
    return const FruitHarvestSummary(
      totalFruitsCounted: 0,
      totalSessions: 0,
      varietyCounts: {},
      varietyPercentages: {},
      mostCountedVariety: 'None',
    );
  }
}

class HistoryService extends ChangeNotifier {
  static const String _storageKey = 'fruitscan_history_records_v1';
  final List<FruitCountHistoryRecord> _records = [];
  bool _isLoaded = false;

  HistoryService() {
    loadFromStorage();
  }

  bool get isLoaded => _isLoaded;
  List<FruitCountHistoryRecord> get records => List.unmodifiable(_records);

  int get totalRecordsCount => _records.length;

  int get totalFruitsCounted =>
      _records.fold(0, (sum, r) => sum + r.totalCount);

  int get totalUniqueVarieties {
    final set = <String>{};
    for (final r in _records) {
      for (final f in r.recognizedFruits) {
        set.add(f.fruitName.trim().toLowerCase());
      }
    }
    return set.length;
  }

  /// Load persisted history records from local storage
  Future<void> loadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_storageKey);
      if (list != null && list.isNotEmpty) {
        _records.clear();
        for (final item in list) {
          try {
            final map = jsonDecode(item) as Map<String, dynamic>;
            _records.add(FruitRecognitionHistoryRecord.fromJson(map));
          } catch (e) {
            debugPrint('Failed to parse history record: $e');
          }
        }
        _isLoaded = true;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to load history from SharedPreferences: $e');
    }
  }

  /// Persist records to local storage
  Future<void> _saveToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Keep up to 50 records to prevent local storage quota overflow
      final toSave = _records.take(50).map((r) => jsonEncode(r.toJson())).toList();
      await prefs.setStringList(_storageKey, toSave);
    } catch (e) {
      debugPrint('Failed to save history to SharedPreferences: $e');
    }
  }

  /// Add a newly completed counting session to history
  void addRecord(FruitCountHistoryRecord record) {
    // Prevent duplicate entries for the exact same scan ID
    _records.removeWhere((r) => r.id == record.id);
    _records.insert(0, record); // Newest first
    _saveToStorage();
    notifyListeners();
  }

  /// Delete a specific history record
  void deleteRecord(String id) {
    _records.removeWhere((r) => r.id == id);
    _saveToStorage();
    notifyListeners();
  }

  /// Clear all history records
  void clearAll() {
    _records.clear();
    _saveToStorage();
    notifyListeners();
  }

  /// Filter and search records
  List<FruitCountHistoryRecord> query({
    String query = '',
    AiModelType? modelFilter,
  }) {
    return _records.where((record) {
      if (modelFilter != null && record.modelUsed != modelFilter) {
        return false;
      }
      if (query.trim().isEmpty) return true;

      final q = query.toLowerCase().trim();
      final matchesModel =
          record.modelUsed.displayName.toLowerCase().contains(q);
      final matchesFruit = record.recognizedFruits.any(
        (c) => c.fruitName.toLowerCase().contains(q),
      );
      return matchesModel || matchesFruit;
    }).toList();
  }

  /// Generate harvest statistics and variety distribution
  FruitHarvestSummary generateSummary() {
    if (_records.isEmpty) {
      return FruitHarvestSummary.empty();
    }

    int totalFruits = 0;
    final Map<String, int> counts = {};

    for (final record in _records) {
      totalFruits += record.recognizedFruits.length;
      for (final fruit in record.recognizedFruits) {
        final key = fruit.fruitName.trim();
        final current = counts[key] ?? 0;
        counts[key] = current + 1;
      }
    }

    final Map<String, double> percentages = {};
    String topVariety = 'None';
    int maxCount = -1;

    for (final entry in counts.entries) {
      final pct = totalFruits > 0 ? (entry.value / totalFruits) * 100 : 0.0;
      percentages[entry.key] = pct;
      if (entry.value > maxCount) {
        maxCount = entry.value;
        topVariety = entry.key;
      }
    }

    return FruitHarvestSummary(
      totalFruitsCounted: totalFruits,
      totalSessions: _records.length,
      varietyCounts: counts,
      varietyPercentages: percentages,
      mostCountedVariety: topVariety,
    );
  }
}
