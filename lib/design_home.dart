import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/models/app.dart';
import 'package:flauncher/providers/apps_service.dart';

/// Weather for the village of Gorokhovo, Irkutsk region.
const double _kLatitude = 52.8065;
const double _kLongitude = 104.0286;
const String _kPlaceName = 'Горохово';

class DesignHome extends StatefulWidget {
  const DesignHome({super.key});

  @override
  State<DesignHome> createState() => _DesignHomeState();
}

class _DesignHomeState extends State<DesignHome> {
  final FLauncherChannel _channel = FLauncherChannel();

  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  Timer? _weatherTimer;
  int _selected = 0;

  _Weather? _weather;
  bool _weatherLoading = true;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _loadWeather();
    _weatherTimer = Timer.periodic(const Duration(minutes: 30), (_) => _loadWeather());
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _weatherTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadWeather() async {
    final updated = await _Weather.fetch();
    if (!mounted) return;
    setState(() {
      _weatherLoading = false;
      if (updated != null) _weather = updated;
    });
  }

  void _launch(App app) {
    context.read<AppsService>().launchApp(app);
  }

  void _launchPackage(String packageName) {
    final service = context.read<AppsService>();
    final match = service.applications.where((app) => app.packageName == packageName);
    if (match.isNotEmpty) {
      service.launchApp(match.first);
    } else {
      _channel.launchApp(packageName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appsService = context.watch<AppsService>();
    final apps = _filterApps(appsService.applications);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/wallpaper.jpg', fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x4D020407), Color(0xA6020407)],
              ),
            ),
          ),
          SafeArea(
            child: Row(
              children: [
                _Sidebar(
                  selected: _selected,
                  onSelect: (index) => setState(() => _selected = index),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TopBar(now: _now),
                        const SizedBox(height: 12),
                        _WeatherCard(
                          weather: _weather,
                          loading: _weatherLoading,
                          onRetry: _loadWeather,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _kCategories[_selected].title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: _Content(
                            apps: apps,
                            emptyHint: _selected == 4
                                ? 'Входы HDMI будут здесь (следующая итерация)'
                                : 'Приложения не найдены',
                            onLaunch: _launch,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _Dock(onLaunchPackage: _launchPackage),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<App> _filterApps(List<App> apps) {
    if (_selected == 4) return const [];
    final category = _kCategories[_selected];
    final visible = apps.where((app) => !app.hidden).toList();
    if (category.packages == null) return visible;
    final wanted = category.packages!;
    final byPackage = visible.where((app) => wanted.contains(app.packageName)).toList();
    if (byPackage.isNotEmpty) return byPackage;
    // Fallback by name for vendors that ship different package ids.
    return visible.where((app) => category.matchesName(app.name)).toList();
  }
}

const List<_CategorySpec> _kCategories = [
  _CategorySpec(
    title: 'Видео и Кино',
    icon: Icons.movie_outlined,
    packages: {
      'com.yandex.tv.ytplayer',
      'free.zona',
      'io.hittv.android',
      'com.lazycatsoftware.lmd',
      'com.vk.tv',
      'ru.pro100tehnika.pro100tv',
      'com.yandex.tv.videoplayer',
    },
    nameHints: ['youtube', 'zona', 'hittv', 'lazy', 'lmd', 'vk видео', 'pro100', 'видео', 'кино'],
  ),
  _CategorySpec(
    title: 'Инструменты и VPN',
    icon: Icons.vpn_key_outlined,
    packages: {
      'com.free.vpn.planet.tv',
      'com.surfshark.vpnclient.android',
      'com.v2ray.ang',
      'net.openvpn.openvpn',
      'online.vpnnaruzhu.client.android',
      'com.alphainventor.filemanager',
    },
    nameHints: ['vpn', 'surfshark', 'v2ray', 'openvpn', 'планет', 'planet', 'файл', 'file', 'naruzhu'],
  ),
  _CategorySpec(
    title: 'Настройки и Система',
    icon: Icons.settings_outlined,
    packages: {
      'com.com.android.tv.settings',
      'com.android.tv.settings',
      'com.yandex.tv.settings',
      'com.android.wallpaperpicker',
      'ru.yandex.androidkeyboard.tv',
    },
    nameHints: ['настройк', 'settings', 'wi-fi', 'wifi', 'клавиатур', 'keyboard', 'обои', 'wallpaper'],
  ),
  _CategorySpec(
    title: 'Все приложения',
    icon: Icons.apps,
    packages: null,
    nameHints: [],
  ),
  _CategorySpec(
    title: 'Входы',
    icon: Icons.input,
    packages: null,
    nameHints: [],
  ),
];

class _CategorySpec {
  const _CategorySpec({
    required this.title,
    required this.icon,
    required this.packages,
    required this.nameHints,
  });

  final String title;
  final IconData icon;
  final Set<String>? packages;
  final List<String> nameHints;

  bool matchesName(String name) {
    final lower = name.toLowerCase();
    return nameHints.any(lower.contains);
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 108,
      color: Colors.black.withOpacity(0.22),
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Column(
        children: [
          for (var i = 0; i < _kCategories.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _RailButton(
                icon: _kCategories[i].icon,
                label: _kCategories[i].title,
                selected: selected == i,
                autofocus: i == 0,
                onActivate: () => onSelect(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onActivate,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onActivate;
  final bool autofocus;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final highlight = _focused || widget.selected;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: highlight ? const Color(0x33FFB84D) : Colors.black.withOpacity(0.35),
              border: Border.all(
                color: highlight ? const Color(0xFFFFB84D) : Colors.white24,
                width: highlight ? 2 : 1,
              ),
              boxShadow: highlight
                  ? [const BoxShadow(color: Color(0x66FFB84D), blurRadius: 18)]
                  : null,
            ),
            child: Icon(widget.icon, color: Colors.white, size: 27),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 24,
            width: 104,
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: highlight ? const Color(0xFFFFD79A) : Colors.white70,
                fontSize: 9.5,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Row(
      children: [
        const Text(
          'Дом',
          style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600),
        ),
        const Spacer(),
        const Icon(Icons.wifi, color: Colors.white70, size: 18),
        const SizedBox(width: 8),
        const Icon(Icons.settings_outlined, color: Colors.white70, size: 18),
        const SizedBox(width: 16),
        Text(
          time,
          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.weather, required this.loading, required this.onRetry});

  final _Weather? weather;
  final bool loading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final weather = this.weather;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 600,
        height: 152,
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xE61B2430), Color(0xE60C1118)],
          ),
          border: Border.all(color: Colors.white12),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: weather == null
            ? _placeholder()
            : _content(weather),
      ),
    );
  }

  Widget _placeholder() {
    return Row(
      children: [
        Icon(
          loading ? Icons.cloud_sync_outlined : Icons.cloud_off,
          color: loading ? const Color(0xFFFFC46B) : Colors.white38,
          size: 38,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                _kPlaceName,
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                loading ? 'Погода загружается...' : 'Нет данных о погоде (проверьте интернет)',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
        if (!loading)
          IconButton(
            focusColor: const Color(0x33FFB84D),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, color: Colors.white70),
            tooltip: 'Обновить',
          ),
      ],
    );
  }

  Widget _content(_Weather weather) {
    return Row(
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(weather.currentEmoji, style: const TextStyle(fontSize: 40)),
            const SizedBox(height: 2),
            Text(
              weather.description,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _kPlaceName,
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'ощущается ${weather.apparent}  ·  ветер ${weather.wind} м/с  ·  влажн. ${weather.humidity}%',
                style: const TextStyle(color: Colors.white60, fontSize: 11.5),
              ),
            ],
          ),
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              weather.temperature,
              style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w300),
            ),
            const SizedBox(height: 2),
            Text(
              'сейчас',
              style: const TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(width: 16),
        Container(width: 1, height: 96, color: Colors.white12),
        const SizedBox(width: 12),
        Row(
          children: [
            for (var i = 0; i < weather.days.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      weather.days[i].label,
                      style: const TextStyle(color: Colors.white54, fontSize: 10),
                    ),
                    const SizedBox(height: 2),
                    Text(weather.days[i].emoji, style: const TextStyle(fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(
                      weather.days[i].max,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                    Text(
                      weather.days[i].min,
                      style: const TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.apps, required this.emptyHint, required this.onLaunch});

  final List<App> apps;
  final String emptyHint;
  final ValueChanged<App> onLaunch;

  @override
  Widget build(BuildContext context) {
    if (apps.isEmpty) {
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Colors.black.withOpacity(0.25),
          border: Border.all(color: Colors.white12),
        ),
        child: Text(emptyHint, style: const TextStyle(color: Colors.white54, fontSize: 14)),
      );
    }
    return GridView.builder(
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.75,
      ),
      itemCount: apps.length,
      itemBuilder: (context, index) => _AppTile(
        key: ValueKey<String>(apps[index].packageName),
        app: apps[index],
        onActivate: () => onLaunch(apps[index]),
      ),
    );
  }
}

class _AppTile extends StatefulWidget {
  const _AppTile({required this.app, required this.onActivate});

  final App app;
  final VoidCallback onActivate;

  @override
  State<_AppTile> createState() => _AppTileState();
}

class _AppTileState extends State<_AppTile> {
  bool _focused = false;
  late Future<Uint8List?> _icon;

  @override
  void initState() {
    super.initState();
    _loadIcon();
  }

  @override
  void didUpdateWidget(covariant _AppTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app.packageName != widget.app.packageName) {
      _loadIcon();
    }
  }

  void _loadIcon() {
    _icon = Provider.of<AppsService>(context, listen: false)
        .getAppIcon(widget.app.packageName)
        .then<Uint8List?>((bytes) => bytes, onError: (_, __) => null);
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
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
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.black.withOpacity(_focused ? 0.55 : 0.38),
          border: Border.all(
            color: _focused ? const Color(0xFFFFB84D) : Colors.white24,
            width: _focused ? 2 : 1,
          ),
          boxShadow: _focused
              ? [const BoxShadow(color: Color(0x66FFB84D), blurRadius: 20)]
              : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 42,
              height: 42,
              child: FutureBuilder<Uint8List?>(
                future: _icon,
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (bytes != null && bytes.isNotEmpty) {
                    return Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true);
                  }
                  return const Icon(Icons.apps, color: Colors.white54, size: 30);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.app.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.onLaunchPackage});

  final ValueChanged<String> onLaunchPackage;

  static const _apps = <(String, String, IconData, Color)>[
    ('com.yandex.tv.ytplayer', 'YouTube', Icons.play_circle_fill, Color(0xFFE53935)),
    ('free.zona', 'FreeZona', Icons.live_tv, Color(0xFF2E9BD6)),
    ('com.lazycatsoftware.lmd', 'LM Deluxe', Icons.movie_filter, Color(0xFF2FA65A)),
    ('com.vk.tv', 'VK Видео', Icons.videocam, Color(0xFF2787F5)),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 102,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.black.withOpacity(0.34),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (final app in _apps)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: _DockTile(
                  label: app.$2,
                  icon: app.$3,
                  accent: app.$4,
                  onActivate: () => onLaunchPackage(app.$1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DockTile extends StatefulWidget {
  const _DockTile({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onActivate,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final VoidCallback onActivate;

  @override
  State<_DockTile> createState() => _DockTileState();
}

class _DockTileState extends State<_DockTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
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
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              widget.accent.withOpacity(_focused ? 0.6 : 0.28),
              Colors.black.withOpacity(0.5),
            ],
          ),
          border: Border.all(
            color: _focused ? Colors.white : Colors.white24,
            width: _focused ? 2 : 1,
          ),
          boxShadow: _focused
              ? [BoxShadow(color: widget.accent.withOpacity(0.55), blurRadius: 22)]
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            Icon(widget.icon, color: Colors.white, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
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
    required this.wind,
    required this.humidity,
    required this.code,
    required this.description,
    required this.currentEmoji,
    required this.days,
  });

  final String temperature;
  final String apparent;
  final String wind;
  final int humidity;
  final int code;
  final String description;
  final String currentEmoji;
  final List<_WeatherDay> days;

  static Future<_Weather?> fetch() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=$_kLatitude&longitude=$_kLongitude'
        '&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m'
        '&daily=weather_code,temperature_2m_max,temperature_2m_min'
        '&timezone=Asia%2FIrkutsk&forecast_days=5',
      );
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final current = json['current'] as Map<String, dynamic>;
      final daily = json['daily'] as Map<String, dynamic>;
      final days = <_WeatherDay>[];
      final labels = <String>['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
      final times = (daily['time'] as List<dynamic>).cast<String>();
      final codes = (daily['weather_code'] as List<dynamic>).cast<num>();
      final maxes = (daily['temperature_2m_max'] as List<dynamic>).cast<num>();
      final mins = (daily['temperature_2m_min'] as List<dynamic>).cast<num>();
      for (var i = 0; i < times.length; i++) {
        final date = DateTime.tryParse(times[i]);
        final label = date == null ? '--' : labels[(date.weekday - 1) % 7];
        days.add(_WeatherDay(
          label: label,
          emoji: _emoji(codes[i].toInt()),
          max: _degrees(maxes[i].toInt()),
          min: _degrees(mins[i].toInt()),
        ));
      }
      final code = (current['weather_code'] as num).toInt();
      return _Weather(
        temperature: _degrees((current['temperature_2m'] as num).toInt()),
        apparent: _degrees((current['apparent_temperature'] as num).toInt()),
        wind: ((current['wind_speed_10m'] as num).round()).toString(),
        humidity: (current['relative_humidity_2m'] as num).round(),
        code: code,
        description: _description(code),
        currentEmoji: _emoji(code),
        days: days,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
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

class _WeatherDay {
  const _WeatherDay({required this.label, required this.emoji, required this.max, required this.min});

  final String label;
  final String emoji;
  final String max;
  final String min;
}
