import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_preferences.dart';

/// Service managing user settings with persistence
class PreferencesService extends ChangeNotifier {
  static const String _keyThemeMode = 'palay_theme_mode';
  static const String _keyColorPalette = 'palay_color_palette';
  static const String _keyConfidenceThreshold = 'palay_confidence_threshold';
  static const String _keyInterfaceMode = 'palay_interface_mode';
  static const String _keyTextScale = 'palay_text_scale';
  static const String _keyLanguage = 'palay_language';
  static const String _keyPushNotifications = 'palay_push_notif';
  static const String _keyHarvestAlerts = 'palay_harvest_alerts';
  static const String _keyUserName = 'palay_user_name';
  static const String _keyFarmName = 'palay_farm_name';
  static const String _keyUserRole = 'palay_user_role';
  static const String _keyUserEmail = 'palay_user_email';
  static const String _keyUserOrg = 'palay_user_org';
  static const String _keyUserLocation = 'palay_user_location';
  static const String _keyBoundingBoxes = 'palay_bounding_boxes';
  static const String _keyAutoSave = 'palay_auto_save';
  static const String _keyLargeText = 'palay_large_text';
  static const String _keyCameraFacing = 'palay_camera_facing';

  UserPreferences _preferences;

  PreferencesService({UserPreferences? initialPreferences})
      : _preferences = initialPreferences ?? const UserPreferences();

  UserPreferences get preferences => _preferences;
  ThemeMode get themeMode => _preferences.themeMode;
  AppColorPalette get colorPalette => _preferences.colorPalette;
  double get confidenceThreshold => _preferences.confidenceThreshold;
  AppInterfaceMode get interfaceMode => _preferences.interfaceMode;
  TextScaleOption get textScale => _preferences.textScale;
  AppLanguage get language => _preferences.language;
  bool get isFarmerMode => _preferences.interfaceMode == AppInterfaceMode.farmer;
  bool get isTechnicalMode => _preferences.interfaceMode == AppInterfaceMode.technical;
  bool get isDarkMode => _preferences.themeMode == ThemeMode.dark;
  String get userName => _preferences.userName;
  String get farmName => _preferences.farmName;
  String get userRole => _preferences.userRole;
  String get userEmail => _preferences.userEmail;
  String get userOrganization => _preferences.userOrganization;
  String get userLocation => _preferences.userLocation;
  bool get largeText => _preferences.largeText;
  String get cameraFacing => _preferences.cameraFacing;
  bool get autoSaveHistory => _preferences.autoSaveHistory;

  /// Load persisted preferences from SharedPreferences
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final themeIndex = prefs.getInt(_keyThemeMode);
      final paletteIndex = prefs.getInt(_keyColorPalette);
      final confThreshold = prefs.getDouble(_keyConfidenceThreshold);
      final interfaceIndex = prefs.getInt(_keyInterfaceMode);
      final textScaleIndex = prefs.getInt(_keyTextScale);
      final langIndex = prefs.getInt(_keyLanguage);

      final themeMode = themeIndex != null && themeIndex < ThemeMode.values.length
          ? ThemeMode.values[themeIndex]
          : _preferences.themeMode;

      final colorPalette = paletteIndex != null && paletteIndex < AppColorPalette.values.length
          ? AppColorPalette.values[paletteIndex]
          : _preferences.colorPalette;

      final confidenceThreshold = confThreshold ?? _preferences.confidenceThreshold;

      final interfaceMode = interfaceIndex != null && interfaceIndex < AppInterfaceMode.values.length
          ? AppInterfaceMode.values[interfaceIndex]
          : _preferences.interfaceMode;

      final textScale = textScaleIndex != null && textScaleIndex < TextScaleOption.values.length
          ? TextScaleOption.values[textScaleIndex]
          : _preferences.textScale;

      final language = langIndex != null && langIndex < AppLanguage.values.length
          ? AppLanguage.values[langIndex]
          : _preferences.language;

      final push = prefs.getBool(_keyPushNotifications) ?? _preferences.pushNotificationsEnabled;
      final alerts = prefs.getBool(_keyHarvestAlerts) ?? _preferences.harvestAlertsEnabled;
      final name = prefs.getString(_keyUserName) ?? _preferences.userName;
      final farm = prefs.getString(_keyFarmName) ?? _preferences.farmName;
      final role = prefs.getString(_keyUserRole) ?? _preferences.userRole;
      final email = prefs.getString(_keyUserEmail) ?? _preferences.userEmail;
      final org = prefs.getString(_keyUserOrg) ?? _preferences.userOrganization;
      final loc = prefs.getString(_keyUserLocation) ?? _preferences.userLocation;
      final boxes = prefs.getBool(_keyBoundingBoxes) ?? _preferences.showBoundingBoxes;
      final autoSave = prefs.getBool(_keyAutoSave) ?? _preferences.autoSaveHistory;
      final largeTxt = prefs.getBool(_keyLargeText) ?? _preferences.largeText;
      final camFacing = prefs.getString(_keyCameraFacing) ?? _preferences.cameraFacing;

      _preferences = _preferences.copyWith(
        themeMode: themeMode,
        colorPalette: colorPalette,
        confidenceThreshold: confidenceThreshold,
        interfaceMode: interfaceMode,
        textScale: textScale,
        language: language,
        pushNotificationsEnabled: push,
        harvestAlertsEnabled: alerts,
        userName: name,
        farmName: farm,
        userRole: role,
        userEmail: email,
        userOrganization: org,
        userLocation: loc,
        showBoundingBoxes: boxes,
        autoSaveHistory: autoSave,
        largeText: largeTxt,
        cameraFacing: camFacing,
      );
      notifyListeners();
    } catch (_) {
      // Fallback to default in-memory preferences
    }
  }

  Future<void> setInterfaceMode(AppInterfaceMode mode) async {
    _preferences = _preferences.copyWith(interfaceMode: mode);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyInterfaceMode, mode.index);
    } catch (_) {}
  }

  Future<void> toggleInterfaceMode() async {
    final nextMode = isFarmerMode ? AppInterfaceMode.technical : AppInterfaceMode.farmer;
    await setInterfaceMode(nextMode);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _preferences = _preferences.copyWith(themeMode: mode);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyThemeMode, mode.index);
    } catch (_) {}
  }

  Future<void> setColorPalette(AppColorPalette palette) async {
    _preferences = _preferences.copyWith(colorPalette: palette);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyColorPalette, palette.index);
    } catch (_) {}
  }

  Future<void> setConfidenceThreshold(double threshold) async {
    _preferences = _preferences.copyWith(confidenceThreshold: threshold);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyConfidenceThreshold, threshold);
    } catch (_) {}
  }

  Future<void> setLargeText(bool value) async {
    _preferences = _preferences.copyWith(
      largeText: value,
      textScale: value ? TextScaleOption.large : TextScaleOption.normal,
    );
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyLargeText, value);
    } catch (_) {}
  }

  Future<void> setCameraFacing(String facing) async {
    _preferences = _preferences.copyWith(cameraFacing: facing);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyCameraFacing, facing);
    } catch (_) {}
  }

  Future<void> updateProfile({
    String? name,
    String? farm,
    String? role,
    String? email,
    String? organization,
    String? location,
  }) async {
    _preferences = _preferences.copyWith(
      userName: name ?? _preferences.userName,
      farmName: farm ?? _preferences.farmName,
      userRole: role ?? _preferences.userRole,
      userEmail: email ?? _preferences.userEmail,
      userOrganization: organization ?? _preferences.userOrganization,
      userLocation: location ?? _preferences.userLocation,
    );
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (name != null) await prefs.setString(_keyUserName, name);
      if (farm != null) await prefs.setString(_keyFarmName, farm);
      if (role != null) await prefs.setString(_keyUserRole, role);
      if (email != null) await prefs.setString(_keyUserEmail, email);
      if (organization != null) await prefs.setString(_keyUserOrg, organization);
      if (location != null) await prefs.setString(_keyUserLocation, location);
    } catch (_) {}
  }

  Future<void> setShowBoundingBoxes(bool show) async {
    _preferences = _preferences.copyWith(showBoundingBoxes: show);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyBoundingBoxes, show);
    } catch (_) {}
  }

  Future<void> setAutoSaveHistory(bool autoSave) async {
    _preferences = _preferences.copyWith(autoSaveHistory: autoSave);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAutoSave, autoSave);
    } catch (_) {}
  }
}
