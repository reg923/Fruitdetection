import 'package:flutter/material.dart';

import 'models/ai_model_info.dart';
import 'screens/charts_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'services/api_client.dart';
import 'services/counting_service.dart';
import 'services/history_service.dart';
import 'services/image_service.dart';
import 'services/model_service.dart';
import 'services/preferences_service.dart';
import 'theme/app_theme.dart';
import 'widgets/app_side_nav.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferencesService = PreferencesService();
  await preferencesService.load();
  runApp(FruitCountApp(preferencesService: preferencesService));
}

class FruitCountApp extends StatefulWidget {
  final ApiClient? apiClient;
  final ImageService? imageService;
  final HistoryService? historyService;
  final ModelService? modelService;
  final CountingService? countingService;
  final PreferencesService? preferencesService;

  const FruitCountApp({
    super.key,
    this.apiClient,
    this.imageService,
    this.historyService,
    this.modelService,
    this.countingService,
    this.preferencesService,
  });

  @override
  State<FruitCountApp> createState() => _FruitCountAppState();
}

class _FruitCountAppState extends State<FruitCountApp> {
  late final PreferencesService _preferencesService;

  @override
  void initState() {
    super.initState();
    _preferencesService = widget.preferencesService ?? PreferencesService();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _preferencesService,
      builder: (context, _) {
        final scaleFactor = _preferencesService.textScale.factor;
        final palette = _preferencesService.colorPalette;

        return MaterialApp(
          title: 'FruitScan – Fruit Recognition AI',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildTheme(
            brightness: _preferencesService.isDarkMode
                ? Brightness.dark
                : Brightness.light,
            palette: palette,
          ),
          darkTheme: AppTheme.buildTheme(
            brightness: Brightness.dark,
            palette: palette,
          ),
          themeMode: _preferencesService.themeMode,
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scaleFactor)),
              child: child!,
            );
          },
          home: FruitCountMainShell(
            apiClient: widget.apiClient,
            imageService: widget.imageService,
            historyService: widget.historyService,
            modelService: widget.modelService,
            countingService: widget.countingService,
            preferencesService: _preferencesService,
          ),
        );
      },
    );
  }
}

class FruitCountMainShell extends StatefulWidget {
  final ApiClient? apiClient;
  final ImageService? imageService;
  final HistoryService? historyService;
  final ModelService? modelService;
  final CountingService? countingService;
  final PreferencesService? preferencesService;

  const FruitCountMainShell({
    super.key,
    this.apiClient,
    this.imageService,
    this.historyService,
    this.modelService,
    this.countingService,
    this.preferencesService,
  });

  @override
  State<FruitCountMainShell> createState() => _FruitCountMainShellState();
}

class _FruitCountMainShellState extends State<FruitCountMainShell> {
  int _currentIndex = 0;
  bool _isBackendConnected = false;
  AiModelType _activeModel = AiModelType.resnet50;

  late final ApiClient _apiClient;
  late final ImageService _imageService;
  late final HistoryService _historyService;
  late final ModelService _modelService;
  late final CountingService _countingService;
  late final PreferencesService _preferencesService;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? ApiClient();
    _imageService = widget.imageService ?? ImageService();
    _historyService = widget.historyService ?? HistoryService();
    _modelService = widget.modelService ?? ModelService(apiClient: _apiClient);
    _preferencesService = widget.preferencesService ?? PreferencesService();

    _countingService =
        widget.countingService ??
        CountingService(apiClient: _apiClient, historyService: _historyService);

    _countingService.setConfidenceThreshold(
      _preferencesService.confidenceThreshold,
    );

    _apiClient.checkHealth().then((resp) {
      if (mounted) {
        setState(() {
          _isBackendConnected = resp.isSuccess;
        });
      }
    });
  }

  void _navigateTo(int index) {
    if (index >= 0 && index <= 4) {
      setState(() {
        _currentIndex = index;
      });
      if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
        Navigator.of(context).pop();
      }
    }
  }

  String _getPageTitle(int index) {
    return switch (index) {
      0 => 'Dashboard',
      1 => 'History',
      2 => 'Settings',
      3 => 'Model Metrics',
      4 => 'Profile',
      _ => 'FruitScan',
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 768;

        final screens = [
          // Index 0: Dashboard (Take/upload photo, bounding box visualizer, 3 models comparison, chart)
          DashboardScreen(
            countingService: _countingService,
            historyService: _historyService,
            modelService: _modelService,
            imageService: _imageService,
            preferencesService: _preferencesService,
            onNavigate: _navigateTo,
            isBackendConnected: _isBackendConnected,
          ),

          // Index 1: History (Past scans, thumbnails, model breakdown, open, delete)
          HistoryScreen(
            historyService: _historyService,
            onStartScanning: () => _navigateTo(0),
            preferencesService: _preferencesService,
          ),

          // Index 2: Settings (Display, confidence threshold slider, storage, about)
          SettingsScreen(
            apiClient: _apiClient,
            modelService: _modelService,
            historyService: _historyService,
            countingService: _countingService,
            activeDefaultModel: _activeModel,
            isBackendConnected: _isBackendConnected,
            preferencesService: _preferencesService,
            onDefaultModelChanged: (model) {
              setState(() {
                _activeModel = model;
                _countingService.setModel(model);
              });
            },
            onConnectionStatusChanged: (connected) {
              setState(() {
                _isBackendConnected = connected;
              });
            },
          ),

          // Index 3: Charts (Performance & metrics, winner cards, benchmark matrix)
          ChartsScreen(
            countingService: _countingService,
            modelService: _modelService,
            preferencesService: _preferencesService,
            onNavigate: _navigateTo,
          ),

          // Index 4: Profile (Dedicated user profile & farm management)
          ProfileScreen(
            preferencesService: _preferencesService,
            historyService: _historyService,
          ),
        ];

        if (isDesktop) {
          // Desktop & Tablet View: Persistent Side Navigation Bar on the Left
          return Scaffold(
            backgroundColor: AppTheme.darkCanvas,
            body: Row(
              children: [
                // Persistent Side Navigation Bar with Profile at the bottom
                AppSideNav(
                  selectedIndex: _currentIndex,
                  onSelectPage: _navigateTo,
                  isBackendConnected: _isBackendConnected,
                  preferencesService: _preferencesService,
                  historyCount: _historyService.records.length,
                ),

                // Active Page Content
                Expanded(
                  child: IndexedStack(index: _currentIndex, children: screens),
                ),
              ],
            ),
          );
        } else {
          // Mobile View: AppBar with Hamburger Drawer containing the exact same Side Navigation
          return Scaffold(
            key: _scaffoldKey,
            backgroundColor: AppTheme.darkCanvas,
            appBar: AppBar(
              title: Text(_getPageTitle(_currentIndex)),
              actions: [
                Container(
                  margin: const EdgeInsets.only(right: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _isBackendConnected
                        ? AppTheme.lime300.withValues(alpha: 0.15)
                        : AppTheme.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _isBackendConnected
                              ? AppTheme.lime300
                              : AppTheme.amber,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isBackendConnected ? 'Online' : 'Standby',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _isBackendConnected
                              ? AppTheme.lime300
                              : AppTheme.amber,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            drawer: Drawer(
              child: AppSideNav(
                selectedIndex: _currentIndex,
                onSelectPage: _navigateTo,
                isBackendConnected: _isBackendConnected,
                preferencesService: _preferencesService,
                historyCount: _historyService.records.length,
                isDrawer: true,
              ),
            ),
            body: IndexedStack(index: _currentIndex, children: screens),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: _navigateTo,
              height: 64,
              backgroundColor: AppTheme.darkSidebar,
              indicatorColor: AppTheme.lime300.withValues(alpha: 0.15),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(
                    Icons.dashboard_rounded,
                    color: AppTheme.lime300,
                  ),
                  label: 'Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history_outlined),
                  selectedIcon: Icon(
                    Icons.history_rounded,
                    color: AppTheme.lime300,
                  ),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(
                    Icons.settings_rounded,
                    color: AppTheme.lime300,
                  ),
                  label: 'Settings',
                ),
                NavigationDestination(
                  icon: Icon(Icons.bar_chart_outlined),
                  selectedIcon: Icon(
                    Icons.bar_chart_rounded,
                    color: AppTheme.lime300,
                  ),
                  label: 'Model Metrics',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(
                    Icons.person_rounded,
                    color: AppTheme.lime300,
                  ),
                  label: 'Profile',
                ),
              ],
            ),
          );
        }
      },
    );
  }
}
