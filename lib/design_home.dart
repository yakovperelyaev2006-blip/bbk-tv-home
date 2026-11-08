import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/models/app.dart';
import 'package:flauncher/providers/apps_service.dart';

/// Gorokhovo village, Irkutsk region.
const double _kLatitude = 52.8065;
const double _kLongitude = 104.0286;
const String _kPlaceName = 'Горохово';

const Duration _kIdleTimeout = Duration(minutes: 1, seconds: 30);
const int _kAccent = 0xFFFFB84D;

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

enum _Mode { clean, panel, menu }

class _DesignHomeState extends State<DesignHome> {
  final FLauncherChannel _channel = FLauncherChannel();

  DateTime _now = DateTime.now();
  late DateTime _lastActivity;
  bool _idle = false;
  _Mode _mode = _Mode.clean;
  int _menuCategory = 0;

  _Weather? _weather;
  bool _weatherLoading = true;

  late final Timer _clockTimer;
  late final Timer _weatherTimer;
  late final Timer _idleTimer;
  Timer? _weatherRetryTimer;

  final List<FocusNode> _dockNodes = List.generate(4, (_) => FocusNode());
  final FocusNode _panelHomeNode = FocusNode();
  final FocusNode _menuFirstNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _lastActivity = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _weatherTimer = Timer.periodic(const Duration(minutes: 25), (_) => _loadWeather());
    _idleTimer = Timer.periodic(const Duration(seconds: 4), (_) => _checkIdle());
    _loadWeather();
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _dockNodes[0].requestFocus();
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _clockTimer.cancel();
    _weatherTimer.cancel();
    _idleTimer.cancel();
    _weatherRetryTimer?.cancel();
    for (final node in _dockNodes) {
      node.dispose();
    }
    _panelHomeNode.dispose();
    _menuFirstNode.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    _lastActivity = DateTime.now();
    if (_idle) {
      setState(() => _idle = false);
      return true;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (_mode == _Mode.clean) {
        _openPanel();
        return true;
      }
      if (_mode == _Mode.panel) {
        _closeAll();
        return true;
      }
    }
    return false;
  }

  void _checkIdle() {
    if (_idle || !mounted) return;
    if (DateTime.now().difference(_lastActivity) > _kIdleTimeout) {
      setState(() => _idle = true);
    }
  }

  void _openPanel() {
    setState(() => _mode = _Mode.panel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _panelHomeNode.requestFocus();
    });
  }

  void _closeAll() {
    setState(() => _mode = _Mode.clean);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _dockNodes[0].requestFocus();
    });
  }

  void _openMenu(int category) {
    setState(() {
      _mode = _Mode.menu;
      _menuCategory = category;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _menuFirstNode.requestFocus();
    });
  }

  void _backToPanel() {
    setState(() => _mode = _Mode.panel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _panelHomeNode.requestFocus();
    });
  }

  void _launch(App app) => context.read<AppsService>().launchApp(app);

  void _launchPackage(String packageName) {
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
    if (updated == null) {
      _weatherRetryTimer?.cancel();
      _weatherRetryTimer = Timer(const Duration(seconds: 45), _loadWeather);
    }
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
        if (_mode == _Mode.menu) {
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
            const _AnimatedWallpaper(),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 500),
              opacity: _idle ? 0 : 1,
              child: IgnorePointer(
                ignoring: _idle,
                child: Stack(
                  children: [
                    _ClockCluster(
                      now: _now,
                      weather: _weather,
                      loading: _weatherLoading,
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 22),
                        child: _Dock(
                          nodes: _dockNodes,
                          onLaunch: _launchPackage,
                        ),
                      ),
                    ),
                    _Panel(
                      visible: _mode != _Mode.clean,
                      homeNode: _panelHomeNode,
                      onHome: _closeAll,
                      onCategory: _openMenu,
                    ),
                    _CategoryMenu(
                      visible: _mode == _Mode.menu,
                      title: _menuTitle(_menuCategory),
                      apps: _appsForCategory(_menuCategory),
                      firstNode: _menuFirstNode,
                      onLaunch: (app) {
                        _launch(app);
                        _closeAll();
                      },
                    ),
                  ],
                ),
              ),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 700),
              opacity: _idle ? 1 : 0,
              child: IgnorePointer(
                ignoring: !_idle,
                child: _IdleScreen(now: _now),
              ),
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

class _AnimatedWallpaper extends StatefulWidget {
  const _AnimatedWallpaper();

  @override
  State<_AnimatedWallpaper> createState() => _AnimatedWallpaperState();
}

class _AnimatedWallpaperState extends State<_AnimatedWallpaper> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 50),
      lowerBound: 1.0,
      upperBound: 1.07,
      vsync: this,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.scale(
          scale: _controller.value,
          child: child,
        ),
        child: Image.asset(
          'assets/wallpaper.jpg',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({
    required this.child,
    this.borderRadius = 24,
    this.blur = 26,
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

class _ClockCluster extends StatelessWidget {
  const _ClockCluster({required this.now, required this.weather, required this.loading});

  final DateTime now;
  final _Weather? weather;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 26, right: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              time,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 52,
                fontWeight: FontWeight.w200,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _formatDate(now),
              style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 14),
            ),
            const SizedBox(height: 14),
            _WeatherPill(weather: weather, loading: loading),
          ],
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    const weekdays = ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'];
    const months = [
      'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
      'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
    ];
    return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}';
  }
}

class _WeatherPill extends StatelessWidget {
  const _WeatherPill({required this.weather, required this.loading});

  final _Weather? weather;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final weather = this.weather;
    final text = weather == null
        ? (loading ? 'погода загружается…' : 'погода недоступна')
        : '${weather.currentEmoji}  ${weather.temperature}   $_kPlaceName';
    return _Glass(
      borderRadius: 18,
      blur: 18,
      opacity: 0.10,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white.withOpacity(0.92),
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.nodes, required this.onLaunch});

  final List<FocusNode> nodes;
  final ValueChanged<String> onLaunch;

  @override
  Widget build(BuildContext context) {
    return _Glass(
      borderRadius: 30,
      blur: 30,
      opacity: 0.10,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _kDockApps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: _DockTile(
                app: _kDockApps[i],
                focusNode: nodes[i],
                onActivate: () => onLaunch(_kDockApps[i].packageName),
              ),
            ),
        ],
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
    Provider.of<AppsService>(context, listen: false)
        .getAppIcon(widget.app.packageName)
        .then((bytes) {
      if (mounted) setState(() => _iconBytes = bytes);
    }, onError: (_) {});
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
      child: AnimatedScale(
        scale: _focused ? 1.06 : 1.0,
        duration: const Duration(milliseconds: 140),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 132,
          height: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.white.withOpacity(_focused ? 0.16 : 0.06),
            border: Border.all(
              color: _focused ? accent.withOpacity(0.95) : Colors.white.withOpacity(0.12),
              width: _focused ? 2 : 1,
            ),
            boxShadow: _focused
                ? [
                    BoxShadow(color: accent.withOpacity(0.65), blurRadius: 26, spreadRadius: 2),
                  ]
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
      duration: const Duration(milliseconds: 260),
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
              blur: 28,
              opacity: 0.10,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              child: SizedBox(
                width: 176,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PanelItem(
                      icon: Icons.home_rounded,
                      label: 'Домик',
                      focusNode: homeNode,
                      onActivate: onHome,
                    ),
                    const SizedBox(height: 8),
                    Container(height: 1, color: Colors.white.withOpacity(0.12)),
                    const SizedBox(height: 8),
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
        duration: const Duration(milliseconds: 130),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: _focused ? Colors.white.withOpacity(0.16) : Colors.transparent,
          border: Border.all(
            color: _focused ? const Color(_kAccent).withOpacity(0.9) : Colors.transparent,
            width: _focused ? 1.5 : 1,
          ),
          boxShadow: _focused
              ? [BoxShadow(color: const Color(_kAccent).withOpacity(0.4), blurRadius: 18)]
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
        duration: const Duration(milliseconds: 220),
        opacity: visible ? 1 : 0,
        child: ColoredBox(
          color: Colors.black.withOpacity(0.35),
          child: Center(
            child: _Glass(
              borderRadius: 30,
              blur: 30,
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
        duration: const Duration(milliseconds: 130),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Colors.white.withOpacity(_focused ? 0.16 : 0.05),
          border: Border.all(
            color: _focused ? accent : Colors.white.withOpacity(0.10),
            width: _focused ? 2 : 1,
          ),
          boxShadow: _focused
              ? [BoxShadow(color: accent.withOpacity(0.55), blurRadius: 24, spreadRadius: 1)]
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

class _IdleScreen extends StatelessWidget {
  const _IdleScreen({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withOpacity(0.12), Colors.black.withOpacity(0.42)],
        ),
      ),
      child: Align(
        alignment: const Alignment(0, -0.18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              time,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 116,
                fontWeight: FontWeight.w200,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _ClockCluster._formatDate(now),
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
    required this.description,
    required this.currentEmoji,
  });

  final String temperature;
  final String description;
  final String currentEmoji;

  static Future<_Weather?> fetch() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=$_kLatitude&longitude=$_kLongitude'
        '&current=temperature_2m,weather_code,apparent_temperature,wind_speed_10m,relative_humidity_2m'
        '&timezone=Asia%2FIrkutsk&forecast_days=1',
      );
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final current = json['current'] as Map<String, dynamic>;
      final code = (current['weather_code'] as num).toInt();
      final temp = (current['temperature_2m'] as num).round();
      return _Weather(
        temperature: temp > 0 ? '+$temp°' : '$temp°',
        description: _description(code),
        currentEmoji: _emoji(code),
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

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
