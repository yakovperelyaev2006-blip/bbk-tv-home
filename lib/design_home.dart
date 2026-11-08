import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/models/app.dart';
import 'package:flauncher/providers/apps_service.dart';

/// Gorokhovo village, Irkutsk region.
const double _kLatitude = 52.8065;
const double _kLongitude = 104.0286;
const String _kPlaceName = 'Горохово';

const Duration _kIdleTimeout = Duration(minutes: 1, seconds: 30);
const Duration _kWallpaperInterval = Duration(minutes: 2);
const int _kAccent = 0xFFFFB84D;

const List<String> _kWallpapers = [
  'assets/wallpapers/wallpaper_01.webp',
  'assets/wallpapers/wallpaper_02.webp',
  'assets/wallpapers/wallpaper_03.webp',
  'assets/wallpapers/wallpaper_04.webp',
  'assets/wallpapers/wallpaper_05.webp',
  'assets/wallpapers/wallpaper_06.webp',
  'assets/wallpapers/wallpaper_07.webp',
  'assets/wallpapers/wallpaper_10.webp',
  'assets/wallpapers/wallpaper_12.webp',
  'assets/wallpapers/wallpaper_13.webp',
  'assets/wallpapers/wallpaper_14.webp',
  'assets/wallpapers/wallpaper_15.webp',
  'assets/wallpapers/wallpaper_16.webp',
  'assets/wallpapers/wallpaper_17.webp',
  'assets/wallpapers/wallpaper_18.webp',
  'assets/wallpapers/wallpaper_19.webp',
  'assets/wallpapers/wallpaper_20.webp',
  'assets/wallpapers/wallpaper_22.webp',
  'assets/wallpapers/wallpaper_23.webp',
  'assets/wallpapers/wallpaper_24.webp',
  'assets/wallpapers/wallpaper_25.webp',
  'assets/wallpapers/wallpaper_26.webp',
  'assets/wallpapers/wallpaper_28.webp',
  'assets/wallpapers/wallpaper_29.webp',
  'assets/wallpapers/wallpaper_30.webp',
  'assets/wallpapers/wallpaper_31.webp',
  'assets/wallpapers/wallpaper_32.webp',
  'assets/wallpapers/wallpaper_33.webp',
  'assets/wallpapers/wallpaper_34.webp',
];

final Map<String, Future<Uint8List?>> _kIconCache = <String, Future<Uint8List?>>{};

Future<Uint8List?> loadAppIcon(BuildContext context, String packageName) {
  return _kIconCache.putIfAbsent(
    packageName,
    () => Provider.of<AppsService>(context, listen: false)
        .getAppIcon(packageName)
        .then<Uint8List?>((bytes) => bytes, onError: (_, __) => null),
  );
}

class _Entrance extends StatelessWidget {
  const _Entrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 16 * (1 - value)), child: child),
      ),
      child: child,
    );
  }
}

class _DockApp {
  const _DockApp(this.packageName, this.label, this.icon, this.color);

  final String packageName;
  final String label;
  final IconData icon;
  final Color color;
}

const List<_DockApp> _kDockApps = [
  _DockApp('com.yandex.tv.ytplayer', 'YouTube', Icons.play_circle_fill, Color(0xFFFF0000)),
  _DockApp('com.vk.tv', 'VK Видео', Icons.videocam, Color(0xFF2787F5)),
  _DockApp('free.zona', 'FreeZona', Icons.live_tv, Color(0xFF2E9BD6)),
  _DockApp('com.lazycatsoftware.lmd', 'LM', Icons.movie_filter, Color(0xFF2FA65A)),
];

class DesignHome extends StatefulWidget {
  const DesignHome({super.key});

  @override
  State<DesignHome> createState() => _DesignHomeState();
}

enum _Mode { clean, panel, menu, details }

class _DesignHomeState extends State<DesignHome> {
  final FLauncherChannel _channel = FLauncherChannel();

  late DateTime _lastActivity;
  DateTime? _suppressUntil;
  bool _idle = false;
  _Mode _mode = _Mode.clean;
  int _menuCategory = 0;

  _Weather? _weather;
  bool _weatherLoading = true;

  late final Timer _weatherTimer;
  late final Timer _idleTimer;
  Timer? _weatherRetryTimer;

  final List<FocusNode> _dockNodes = List.generate(4, (_) => FocusNode());
  final FocusNode _panelHomeNode = FocusNode();
  final FocusNode _menuFirstNode = FocusNode();
  final FocusNode _weatherNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _lastActivity = DateTime.now();
    _weatherTimer = Timer.periodic(const Duration(minutes: 25), (_) => _loadWeather());
    _idleTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkIdle();
      _ensureFocus();
    });
    _loadWeather();
    _loadCachedWeather();
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusDock());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _weatherTimer.cancel();
    _idleTimer.cancel();
    _weatherRetryTimer?.cancel();
    for (final node in _dockNodes) {
      node.dispose();
    }
    _panelHomeNode.dispose();
    _menuFirstNode.dispose();
    _weatherNode.dispose();
    super.dispose();
  }

  /// Global keys: waking the screensaver and closing the weather details.
  bool _activationBlocked() {
    final until = _suppressUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    _lastActivity = DateTime.now();
    if (_idle) {
      // The wake key must never activate the focused dock app.
      _suppressUntil = DateTime.now().add(const Duration(milliseconds: 700));
      setState(() => _idle = false);
      _focusDock();
      return true;
    }
    if (_mode == _Mode.details) {
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.goBack) {
        _closeAll();
        return true;
      }
    }
    return false;
  }

  /// Directional keys are handled in the focus tree so the dock navigation wins.
  KeyEventResult _rootKeyHandler(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight) {
      // «Вправо» closes the side panel and always returns focus to the dock.
      if (_mode == _Mode.panel) {
        _closeAll();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    if (_mode == _Mode.clean) {
      _openPanel();
      return KeyEventResult.handled;
    }
    if (_mode == _Mode.panel) {
      _closeAll();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Keeps the focus on a visible element at all times.
  void _ensureFocus() {
    if (!mounted || _idle) return;
    final primary = FocusManager.instance.primaryFocus;
    if (_mode == _Mode.clean) {
      if (primary == null || (!_dockNodes.any((node) => node.hasFocus) && !_weatherNode.hasFocus)) {
        _dockNodes[0].requestFocus();
      }
    } else if (_mode == _Mode.panel) {
      if (primary == null) _panelHomeNode.requestFocus();
    } else if (_mode == _Mode.menu) {
      if (primary == null) _menuFirstNode.requestFocus();
    }
  }

  void _focusDock() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mode == _Mode.clean) _dockNodes[0].requestFocus();
    });
  }

  void _checkIdle() {
    if (_idle || !mounted) return;
    if (DateTime.now().difference(_lastActivity) > _kIdleTimeout) {
      setState(() => _idle = true);
    }
  }

  void _openPanel() {
    if (_activationBlocked()) return;
    setState(() => _mode = _Mode.panel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _panelHomeNode.requestFocus();
    });
  }

  void _closeAll() {
    setState(() => _mode = _Mode.clean);
    _focusDock();
  }

  void _openMenu(int category) {
    if (_activationBlocked()) return;
    setState(() {
      _mode = _Mode.menu;
      _menuCategory = category;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _menuFirstNode.requestFocus();
    });
  }

  void _openDetails() {
    if (_activationBlocked()) return;
    setState(() => _mode = _Mode.details);
    _lastActivity = DateTime.now();
  }

  void _backToPanel() {
    setState(() => _mode = _Mode.panel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _panelHomeNode.requestFocus();
    });
  }

  void _launch(App app) {
    if (_activationBlocked()) return;
    context.read<AppsService>().launchApp(app);
  }

  void _launchPackage(String packageName) {
    if (_activationBlocked()) return;
    final service = context.read<AppsService>();
    final match = service.applications.where((app) => app.packageName == packageName);
    if (match.isNotEmpty) {
      service.launchApp(match.first);
    } else {
      _channel.launchApp(packageName);
    }
  }

  Future<void> _loadWeather() async {
    final updated = await _Weather.fetch();
    if (!mounted) return;
    setState(() {
      _weatherLoading = false;
      if (updated != null) _weather = updated;
    });
    if (updated != null) _saveWeatherCache(updated);
    if (updated == null) {
      _weatherRetryTimer?.cancel();
      _weatherRetryTimer = Timer(const Duration(seconds: 45), _loadWeather);
    }
  }

  Future<void> _loadCachedWeather() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('weather_cache_v1');
      if (raw == null || _weather != null || !mounted) return;
      final cached = _Weather.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (cached != null) {
        setState(() {
          _weather = cached;
          _weatherLoading = false;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveWeatherCache(_Weather weather) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('weather_cache_v1', jsonEncode(weather.toJson()));
    } catch (_) {}
  }

  List<App> _appsForCategory(int category) {
    final apps = context.read<AppsService>().applications.where((app) => !app.hidden).toList();
    final dockPackages = _kDockApps.map((app) => app.packageName).toSet();
    switch (category) {
      case 0:
        const tools = {
          'com.free.vpn.planet.tv',
          'com.surfshark.vpnclient.android',
          'com.v2ray.ang',
          'net.openvpn.openvpn',
          'online.vpnnaruzhu.client.android',
          'com.alphainventor.filemanager',
        };
        final explicit = apps.where((app) => tools.contains(app.packageName)).toList();
        if (explicit.isNotEmpty) return explicit;
        return apps.where((app) {
          final name = app.name.toLowerCase();
          return ['vpn', 'surfshark', 'v2ray', 'openvpn', 'планет', 'planet', 'файл', 'file'].any(name.contains);
        }).toList();
      case 1:
        const settings = {
          'com.android.tv.settings',
          'com.yandex.tv.settings',
          'com.android.wallpaperpicker',
          'ru.yandex.androidkeyboard.tv',
        };
        final explicit = apps.where((app) => settings.contains(app.packageName)).toList();
        if (explicit.isNotEmpty) return explicit;
        return apps.where((app) {
          final name = app.name.toLowerCase();
          return ['настройк', 'settings', 'wi-fi', 'wifi', 'клавиатур', 'keyboard', 'обои'].any(name.contains);
        }).toList();
      default:
        return apps.where((app) => !dockPackages.contains(app.packageName)).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (didPop) return;
        if (_mode == _Mode.details) {
          _closeAll();
        } else if (_mode == _Mode.menu) {
          _backToPanel();
        } else if (_mode == _Mode.panel) {
          _closeAll();
        }
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const _RotatingWallpaper(),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 450),
              opacity: _idle ? 0 : 1,
              child: IgnorePointer(
                ignoring: _idle,
                child: Focus(
                  onKeyEvent: _rootKeyHandler,
                  child: Stack(
                    children: [
                      ExcludeFocus(
                        excluding: _mode != _Mode.clean,
                        child: Stack(
                          children: [
                            const _ClockCluster(),
                            Align(
                              alignment: Alignment.topLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 24, left: 30),
                                child: _Entrance(
                                  child: _WeatherWidget(
                                    weather: _weather,
                                    loading: _weatherLoading,
                                    focusNode: _weatherNode,
                                    onActivate: _openDetails,
                                    onDown: () => _dockNodes[0].requestFocus(),
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 22),
                                child: _Entrance(
                                  child: RepaintBoundary(
                                    child: _Dock(
                                      nodes: _dockNodes,
                                      weatherNode: _weatherNode,
                                      onLaunch: _launchPackage,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ExcludeFocus(
                        excluding: _mode != _Mode.panel,
                        child: _Panel(
                          visible: _mode == _Mode.panel || _mode == _Mode.menu,
                          homeNode: _panelHomeNode,
                          onHome: _closeAll,
                          onCategory: _openMenu,
                        ),
                      ),
                      ExcludeFocus(
                        excluding: _mode != _Mode.menu,
                        child: _CategoryMenu(
                          visible: _mode == _Mode.menu,
                          title: _menuTitle(_menuCategory),
                          apps: _appsForCategory(_menuCategory),
                          firstNode: _menuFirstNode,
                          onLaunch: (app) {
                            _launch(app);
                            _closeAll();
                          },
                        ),
                      ),
                      ExcludeFocus(
                        excluding: _mode != _Mode.details,
                        child: _DetailsOverlay(
                          visible: _mode == _Mode.details,
                          weather: _weather,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 650),
              opacity: _idle ? 1 : 0,
              child: IgnorePointer(ignoring: !_idle, child: const _IdleScreen()),
            ),
          ],
        ),
      ),
    );
  }

  String _menuTitle(int category) {
    switch (category) {
      case 0:
        return 'Инструменты';
      case 1:
        return 'Настройки';
      default:
        return 'Все приложения';
    }
  }
}

class _RotatingWallpaper extends StatefulWidget {
  const _RotatingWallpaper();

  @override
  State<_RotatingWallpaper> createState() => _RotatingWallpaperState();
}

class _RotatingWallpaperState extends State<_RotatingWallpaper> {
  static const String _prefsKey = 'wallpaper_index_v1';

  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _restoreIndex();
    WidgetsBinding.instance.addPostFrameCallback((_) => _precacheNext());
    _timer = Timer.periodic(_kWallpaperInterval, (_) {
      if (!mounted) return;
      _precacheNext();
      setState(() => _index = (_index + 1) % _kWallpapers.length);
      _persistIndex();
    });
  }

  Future<void> _restoreIndex() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_prefsKey);
      if (saved != null && mounted) {
        setState(() => _index = saved % _kWallpapers.length);
      }
    } catch (_) {}
  }

  Future<void> _persistIndex() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsKey, _index);
    } catch (_) {}
  }

  void _precacheNext() {
    if (!mounted) return;
    precacheImage(AssetImage(_kWallpapers[(_index + 1) % _kWallpapers.length]), context);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 1100),
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            fit: StackFit.expand,
            children: [...previousChildren, if (currentChild != null) currentChild],
          ),
          child: Image.asset(
            _kWallpapers[_index],
            key: ValueKey<int>(_index),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withOpacity(0.18), Colors.black.withOpacity(0.32)],
            ),
          ),
        ),
      ],
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({
    required this.child,
    this.borderRadius = 24,
    this.blur = 16,
    this.opacity = 0.10,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final double borderRadius;
  final double blur;
  final double opacity;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.white.withOpacity(opacity), Colors.white.withOpacity(opacity * 0.35)],
            ),
            border: Border.all(color: Colors.white.withOpacity(0.16), width: 1),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _ClockCluster extends StatefulWidget {
  const _ClockCluster();

  @override
  State<_ClockCluster> createState() => _ClockClusterState();
}

class _ClockClusterState extends State<_ClockCluster> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 26, right: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatTime(_now),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 52,
                fontWeight: FontWeight.w200,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              formatDate(_now),
              style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

String formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

String formatDate(DateTime date) {
  const weekdays = ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'];
  const months = [
    'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
  ];
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}';
}

/// Always visible forecast widget (current conditions + 3 days).
class _WeatherWidget extends StatefulWidget {
  const _WeatherWidget({
    required this.weather,
    required this.loading,
    required this.focusNode,
    required this.onActivate,
    required this.onDown,
  });

  final _Weather? weather;
  final bool loading;
  final FocusNode focusNode;
  final VoidCallback onActivate;
  final VoidCallback onDown;

  @override
  State<_WeatherWidget> createState() => _WeatherWidgetState();
}

class _WeatherWidgetState extends State<_WeatherWidget> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final weather = widget.weather;
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent || event is KeyRepeatEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            widget.onDown();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: FocusableActionDetector(
      focusNode: widget.focusNode,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      child: AnimatedScale(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutBack,
        scale: _focused ? 1.03 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _focused ? const Color(_kAccent) : Colors.transparent,
              width: _focused ? 1.5 : 0,
            ),
            boxShadow: _focused
                ? [BoxShadow(color: const Color(_kAccent).withOpacity(0.45), blurRadius: 20)]
                : null,
          ),
          child: _Glass(
            borderRadius: 22,
            blur: 14,
            opacity: 0.10,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: SizedBox(
              width: 380,
              child: weather == null ? _placeholder() : _content(weather),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _placeholder() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          widget.loading ? Icons.cloud_sync_outlined : Icons.cloud_off,
          color: widget.loading ? const Color(0xFFFFC46B) : Colors.white38,
          size: 30,
        ),
        const SizedBox(width: 12),
        Text(
          widget.loading ? 'Горохово · загрузка…' : 'Горохово · нет данных',
          style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 14),
        ),
      ],
    );
  }

  Widget _content(_Weather weather) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(weather.currentEmoji, style: const TextStyle(fontSize: 30)),
            const SizedBox(width: 10),
            Text(
              weather.temperature,
              style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w300),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  _kPlaceName,
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Text(
                  weather.description,
                  style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11),
                ),
              ],
            ),
            const Spacer(),
            Icon(Icons.expand_more, size: 16, color: Colors.white.withOpacity(0.45)),
          ],
        ),
        const SizedBox(height: 10),
        Container(height: 1, color: Colors.white.withOpacity(0.14)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final day in weather.forecast)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    day.label,
                    style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 10.5),
                  ),
                  const SizedBox(height: 2),
                  Text(day.emoji, style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(
                    '${day.max} / ${day.min}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.nodes, required this.weatherNode, required this.onLaunch});

  final List<FocusNode> nodes;
  final FocusNode weatherNode;
  final ValueChanged<String> onLaunch;

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final current = nodes.indexWhere((node) => node.hasFocus);
    if (current < 0) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowRight) {
      final next = (current + 1).clamp(0, nodes.length - 1);
      if (next != current) nodes[next].requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (current > 0) {
        nodes[current - 1].requestFocus();
        return KeyEventResult.handled;
      }
      // On the first tile let the root handler open the side panel.
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      weatherNode.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _handleKey,
      child: _Glass(
        borderRadius: 30,
        blur: 16,
        opacity: 0.10,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _kDockApps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                child: FocusTraversalOrder(
                  order: NumericFocusOrder(i.toDouble()),
                  child: _DockTile(
                    app: _kDockApps[i],
                    focusNode: nodes[i],
                    onActivate: () => onLaunch(_kDockApps[i].packageName),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DockTile extends StatefulWidget {
  const _DockTile({required this.app, required this.focusNode, required this.onActivate});

  final _DockApp app;
  final FocusNode focusNode;
  final VoidCallback onActivate;

  @override
  State<_DockTile> createState() => _DockTileState();
}

class _DockTileState extends State<_DockTile> {
  bool _focused = false;
  Uint8List? _iconBytes;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
    loadAppIcon(context, widget.app.packageName).then((bytes) {
      if (mounted) setState(() => _iconBytes = bytes);
    });
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.app.color;
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      // Light premium focus animation: slight scale + brand colour glow.
      child: AnimatedScale(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutBack,
        scale: _focused ? 1.12 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          width: 132,
          height: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.white.withOpacity(_focused ? 0.18 : 0.06),
            border: Border.all(
              color: _focused ? accent.withOpacity(0.95) : Colors.white.withOpacity(0.12),
              width: _focused ? 2 : 1,
            ),
            boxShadow: _focused
                ? [BoxShadow(color: accent.withOpacity(0.75), blurRadius: 32, spreadRadius: 2)]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: _iconBytes != null && _iconBytes!.isNotEmpty
                    ? Image.memory(_iconBytes!, fit: BoxFit.contain)
                    : Icon(widget.app.icon, color: accent, size: 34),
              ),
              const SizedBox(height: 6),
              Text(
                widget.app.label,
                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.visible,
    required this.homeNode,
    required this.onHome,
    required this.onCategory,
  });

  final bool visible;
  final FocusNode homeNode;
  final VoidCallback onHome;
  final ValueChanged<int> onCategory;

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      offset: visible ? Offset.zero : const Offset(-1.3, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 14, top: 24, bottom: 24),
          child: IgnorePointer(
            ignoring: !visible,
            child: _Glass(
              borderRadius: 26,
              blur: 16,
              opacity: 0.10,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              child: SizedBox(
                width: 168,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PanelItem(
                      icon: Icons.home_rounded,
                      label: 'Домик',
                      focusNode: homeNode,
                      onActivate: onHome,
                    ),
                    const SizedBox(height: 6),
                    Container(height: 1, color: Colors.white.withOpacity(0.12)),
                    const SizedBox(height: 6),
                    _PanelItem(icon: Icons.build_outlined, label: 'Инструменты', onActivate: () => onCategory(0)),
                    _PanelItem(icon: Icons.settings_outlined, label: 'Настройки', onActivate: () => onCategory(1)),
                    _PanelItem(icon: Icons.apps, label: 'Все приложения', onActivate: () => onCategory(2)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelItem extends StatefulWidget {
  const _PanelItem({
    required this.icon,
    required this.label,
    required this.onActivate,
    this.focusNode,
  });

  final IconData icon;
  final String label;
  final VoidCallback onActivate;
  final FocusNode? focusNode;

  @override
  State<_PanelItem> createState() => _PanelItemState();
}

class _PanelItemState extends State<_PanelItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: _focused ? Colors.white.withOpacity(0.16) : Colors.transparent,
          border: Border.all(
            color: _focused ? const Color(_kAccent).withOpacity(0.9) : Colors.transparent,
            width: _focused ? 1.5 : 1,
          ),
          boxShadow: _focused
              ? [BoxShadow(color: const Color(_kAccent).withOpacity(0.4), blurRadius: 16)]
              : null,
        ),
        child: Row(
          children: [
            Icon(widget.icon, color: _focused ? const Color(_kAccent) : Colors.white70, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.label,
                style: TextStyle(
                  color: _focused ? Colors.white : Colors.white.withOpacity(0.85),
                  fontSize: 13.5,
                  fontWeight: _focused ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryMenu extends StatelessWidget {
  const _CategoryMenu({
    required this.visible,
    required this.title,
    required this.apps,
    required this.firstNode,
    required this.onLaunch,
  });

  final bool visible;
  final String title;
  final List<App> apps;
  final FocusNode firstNode;
  final ValueChanged<App> onLaunch;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: visible ? 1 : 0,
        child: ColoredBox(
          color: Colors.black.withOpacity(0.35),
          child: Center(
            child: _Glass(
              borderRadius: 30,
              blur: 16,
              opacity: 0.12,
              padding: const EdgeInsets.all(22),
              child: SizedBox(
                width: 860,
                height: 470,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: apps.isEmpty
                          ? const Center(
                              child: Text(
                                'Приложения не найдены',
                                style: TextStyle(color: Colors.white54, fontSize: 15),
                              ),
                            )
                          : GridView.builder(
                              padding: EdgeInsets.zero,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 2.4,
                              ),
                              itemCount: apps.length,
                              itemBuilder: (context, index) => _MenuAppTile(
                                key: ValueKey<String>(apps[index].packageName),
                                app: apps[index],
                                focusNode: index == 0 ? firstNode : null,
                                onActivate: () => onLaunch(apps[index]),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuAppTile extends StatefulWidget {
  const _MenuAppTile({
    required this.app,
    required this.onActivate,
    this.focusNode,
    super.key,
  });

  final App app;
  final VoidCallback onActivate;
  final FocusNode? focusNode;

  @override
  State<_MenuAppTile> createState() => _MenuAppTileState();
}

class _MenuAppTileState extends State<_MenuAppTile> {
  bool _focused = false;
  Uint8List? _iconBytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _MenuAppTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app.packageName != widget.app.packageName) _load();
  }

  void _load() {
    Provider.of<AppsService>(context, listen: false).getAppIcon(widget.app.packageName).then((bytes) {
      if (mounted) setState(() => _iconBytes = bytes);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final accent = _colorFor(widget.app.name);
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Colors.white.withOpacity(_focused ? 0.16 : 0.05),
          border: Border.all(
            color: _focused ? accent : Colors.white.withOpacity(0.10),
            width: _focused ? 2 : 1,
          ),
          boxShadow: _focused
              ? [BoxShadow(color: accent.withOpacity(0.55), blurRadius: 20, spreadRadius: 1)]
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: _iconBytes != null && _iconBytes!.isNotEmpty
                  ? Image.memory(_iconBytes!, fit: BoxFit.contain)
                  : const Icon(Icons.apps, color: Colors.white54, size: 30),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.app.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Color _colorFor(String name) {
    const palette = [
      Color(0xFFFF5A5A),
      Color(0xFF4DB6FF),
      Color(0xFF7BD88F),
      Color(0xFFFFB84D),
      Color(0xFFB388FF),
      Color(0xFF4DD0E1),
    ];
    var hash = 0;
    for (final code in name.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }
}

class _DetailsOverlay extends StatelessWidget {
  const _DetailsOverlay({required this.visible, required this.weather});

  final bool visible;
  final _Weather? weather;

  @override
  Widget build(BuildContext context) {
    final weather = this.weather;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: visible ? 1 : 0,
        child: ColoredBox(
          color: Colors.black.withOpacity(0.35),
          child: Center(
            child: _Glass(
              borderRadius: 28,
              blur: 16,
              opacity: 0.12,
              padding: const EdgeInsets.all(22),
              child: SizedBox(
                width: 620,
                child: weather == null
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          'Данные о погоде пока недоступны',
                          style: TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(weather.currentEmoji, style: const TextStyle(fontSize: 30)),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Погода · $_kPlaceName',
                                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    '${weather.temperature}, ${weather.description}',
                                    style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Text(
                                'закрыть — ОК / Back',
                                style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 11),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              _detail('Ощущается', weather.apparent),
                              _detail('Влажность', '${weather.humidity}%'),
                              _detail('Ветер', '${weather.wind} м/с'),
                              _detail('Давление', '${weather.pressure} гПа'),
                              _detail('Восход', weather.sunrise),
                              _detail('Закат', weather.sunset),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Container(height: 1, color: Colors.white.withOpacity(0.14)),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (final day in weather.forecast)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      day.label,
                                      style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Text(day.emoji, style: const TextStyle(fontSize: 16)),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${day.max} / ${day.min}',
                                          style: const TextStyle(color: Colors.white, fontSize: 13),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          day.description,
                                          style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 10.5),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _detail(String label, String value) {
    return SizedBox(
      width: 176,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _IdleScreen extends StatefulWidget {
  const _IdleScreen();

  @override
  State<_IdleScreen> createState() => _IdleScreenState();
}

class _IdleScreenState extends State<_IdleScreen> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withOpacity(0.10), Colors.black.withOpacity(0.38)],
        ),
      ),
      child: Align(
        alignment: const Alignment(0, -0.16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatTime(_now),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 116,
                fontWeight: FontWeight.w200,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formatDate(_now),
              style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _Weather {
  const _Weather({
    required this.temperature,
    required this.apparent,
    required this.humidity,
    required this.wind,
    required this.pressure,
    required this.sunrise,
    required this.sunset,
    required this.description,
    required this.currentEmoji,
    required this.forecast,
  });

  final String temperature;
  final String apparent;
  final int humidity;
  final String wind;
  final String pressure;
  final String sunrise;
  final String sunset;
  final String description;
  final String currentEmoji;
  final List<_ForecastDay> forecast;

  Map<String, dynamic> toJson() => {
        'temperature': temperature,
        'apparent': apparent,
        'humidity': humidity,
        'wind': wind,
        'pressure': pressure,
        'sunrise': sunrise,
        'sunset': sunset,
        'description': description,
        'currentEmoji': currentEmoji,
        'forecast': forecast.map((day) => day.toJson()).toList(),
      };

  static _Weather? fromJson(Map<String, dynamic> json) {
    try {
      final days = <_ForecastDay>[];
      for (final raw in (json['forecast'] as List<dynamic>)) {
        final day = _ForecastDay.fromJson(raw as Map<String, dynamic>);
        if (day != null) days.add(day);
      }
      return _Weather(
        temperature: json['temperature'] as String,
        apparent: json['apparent'] as String,
        humidity: (json['humidity'] as num).toInt(),
        wind: json['wind'] as String,
        pressure: json['pressure'] as String,
        sunrise: json['sunrise'] as String,
        sunset: json['sunset'] as String,
        description: json['description'] as String,
        currentEmoji: json['currentEmoji'] as String,
        forecast: days,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<_Weather?> fetch() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=$_kLatitude&longitude=$_kLongitude'
        '&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m,surface_pressure'
        '&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset'
        '&timezone=Asia%2FIrkutsk&forecast_days=4',
      );
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final current = json['current'] as Map<String, dynamic>;
      final daily = json['daily'] as Map<String, dynamic>;
      final code = (current['weather_code'] as num).toInt();
      final temp = (current['temperature_2m'] as num).round();
      final times = (daily['time'] as List<dynamic>).cast<String>();
      final codes = (daily['weather_code'] as List<dynamic>).cast<num>();
      final maxes = (daily['temperature_2m_max'] as List<dynamic>).cast<num>();
      final mins = (daily['temperature_2m_min'] as List<dynamic>).cast<num>();
      final sunrises = (daily['sunrise'] as List<dynamic>).cast<String>();
      final sunsets = (daily['sunset'] as List<dynamic>).cast<String>();
      final labels = <String>['Завтра', 'Послезавтра', 'Через 3 дня'];
      final days = <_ForecastDay>[];
      for (var i = 1; i < times.length && i < 4; i++) {
        days.add(_ForecastDay(
          label: labels[i - 1],
          emoji: _emoji(codes[i].toInt()),
          description: _description(codes[i].toInt()),
          max: _degrees(maxes[i].round()),
          min: _degrees(mins[i].round()),
        ));
      }
      return _Weather(
        temperature: _degrees(temp),
        apparent: _degrees((current['apparent_temperature'] as num).round()),
        humidity: (current['relative_humidity_2m'] as num).round(),
        wind: ((current['wind_speed_10m'] as num).round()).toString(),
        pressure: ((current['surface_pressure'] as num).round()).toString(),
        sunrise: _shortTime(sunrises.isNotEmpty ? sunrises.first : ''),
        sunset: _shortTime(sunsets.isNotEmpty ? sunsets.first : ''),
        description: _description(code),
        currentEmoji: _emoji(code),
        forecast: days,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String _shortTime(String iso) {
    if (iso.length >= 16) return iso.substring(11, 16);
    return iso;
  }

  static String _degrees(int value) => value > 0 ? '+$value°' : '$value°';

  static String _emoji(int code) {
    if (code == 0) return '☀️';
    if (code == 1 || code == 2) return '🌤️';
    if (code == 3) return '☁️';
    if (code == 45 || code == 48) return '🌫️';
    if (code >= 51 && code <= 57) return '🌦️';
    if (code >= 61 && code <= 67) return '🌧️';
    if (code >= 71 && code <= 77) return '❄️';
    if (code >= 80 && code <= 82) return '🌧️';
    if (code == 85 || code == 86) return '🌨️';
    if (code >= 95) return '⛈️';
    return '🌡️';
  }

  static String _description(int code) {
    if (code == 0) return 'ясно';
    if (code == 1) return 'почти ясно';
    if (code == 2) return 'переменная облачность';
    if (code == 3) return 'облачно';
    if (code == 45 || code == 48) return 'туман';
    if (code >= 51 && code <= 57) return 'морось';
    if (code >= 61 && code <= 67) return 'дождь';
    if (code >= 71 && code <= 77) return 'снег';
    if (code >= 80 && code <= 82) return 'ливни';
    if (code == 85 || code == 86) return 'снегопад';
    if (code >= 95) return 'гроза';
    return 'погода';
  }
}

class _ForecastDay {
  const _ForecastDay({
    required this.label,
    required this.emoji,
    required this.description,
    required this.max,
    required this.min,
  });

  final String label;
  final String emoji;
  final String description;
  final String max;
  final String min;

  Map<String, dynamic> toJson() => {
        'label': label,
        'emoji': emoji,
        'description': description,
        'max': max,
        'min': min,
      };

  static _ForecastDay? fromJson(Map<String, dynamic> json) {
    try {
      return _ForecastDay(
        label: json['label'] as String,
        emoji: json['emoji'] as String,
        description: json['description'] as String,
        max: json['max'] as String,
        min: json['min'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}
