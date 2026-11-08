import 'dart:async';

import 'package:flutter/material.dart';

/// Design skeleton for the custom BBK TV Home.
///
/// Layout (1280x720):
///   [ sidebar 104 ][ top bar / weather / content ][ ]
///                                          [ dock ]
class DesignHome extends StatefulWidget {
  const DesignHome({super.key});

  @override
  State<DesignHome> createState() => _DesignHomeState();
}

class _DesignHomeState extends State<DesignHome> {
  late Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          decoration: TextDecoration.none,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
        Image.asset('assets/wallpaper.jpg', fit: BoxFit.cover),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xB3050A10), Color(0xDD020407)],
            ),
          ),
        ),
        SafeArea(
          child: Row(
            children: [
              const _Sidebar(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                  child: Column(
                    children: [
                      _TopBar(now: _now),
                      const SizedBox(height: 14),
                      const _WeatherCard(),
                      const SizedBox(height: 16),
                      const Expanded(child: _ContentPlaceholder()),
                      const SizedBox(height: 16),
                      const _Dock(),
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
}

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  static const _items = <(IconData, String)>[
    (Icons.movie_outlined, 'Видео и Кино'),
    (Icons.vpn_key_outlined, 'Инструменты и VPN'),
    (Icons.settings_outlined, 'Настройки и Система'),
    (Icons.apps, 'Все приложения'),
    (Icons.input, 'Входы'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 104,
      color: Colors.black.withOpacity(0.18),
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          for (var i = 0; i < _items.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: _RailButton(
                icon: _items[i].$1,
                label: _items[i].$2,
                autofocus: i == 0,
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
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final bool autofocus;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _focused
                  ? const Color(0x33FFB84D)
                  : Colors.black.withOpacity(0.35),
              border: Border.all(
                color: _focused ? const Color(0xFFFFB84D) : Colors.white24,
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused
                  ? [const BoxShadow(color: Color(0x66FFB84D), blurRadius: 18)]
                  : null,
            ),
            child: Icon(widget.icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 14,
            child: Text(
              _focused ? widget.label : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 10),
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
          style: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        const Icon(Icons.wifi, color: Colors.white70, size: 18),
        const SizedBox(width: 8),
        const Icon(Icons.settings_outlined, color: Colors.white70, size: 18),
        const SizedBox(width: 16),
        Text(
          time,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 520,
        height: 150,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xE61B2430), Color(0xE60C1118)],
          ),
          border: Border.all(color: Colors.white12),
          boxShadow: const [
            BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10)),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.wb_sunny_outlined, color: Color(0xFFFFC46B), size: 40),
            const SizedBox(width: 18),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Горохово',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Погода подключается...',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ],
            ),
            const Spacer(),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Text(
                  '—°',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w300,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'ожидание данных',
                  style: TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ContentPlaceholder extends StatelessWidget {
  const _ContentPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Видео и Кино',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: GridView.count(
            crossAxisCount: 4,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.65,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < 8; i++)
                _TilePlaceholder(index: i, autofocus: i == 0),
            ],
          ),
        ),
      ],
    );
  }
}

class _TilePlaceholder extends StatefulWidget {
  const _TilePlaceholder({required this.index, this.autofocus = false});

  final int index;
  final bool autofocus;

  @override
  State<_TilePlaceholder> createState() => _TilePlaceholderState();
}

class _TilePlaceholderState extends State<_TilePlaceholder> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.black.withOpacity(0.38),
          border: Border.all(
            color: _focused ? const Color(0xFFFFB84D) : Colors.white24,
            width: _focused ? 2 : 1,
          ),
          boxShadow: _focused
              ? [const BoxShadow(color: Color(0x66FFB84D), blurRadius: 20)]
              : null,
        ),
        child: Center(
          child: Text(
            'app ${widget.index + 1}',
            style: const TextStyle(color: Colors.white38, fontSize: 13),
          ),
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock();

  static const _apps = <(IconData, String, Color)>[
    (Icons.play_circle_fill, 'YouTube', Color(0xFFE53935)),
    (Icons.live_tv, 'FreeZona', Color(0xFF2E9BD6)),
    (Icons.movie_filter, 'LM Deluxe', Color(0xFF2FA65A)),
    (Icons.videocam, 'VK Видео', Color(0xFF2787F5)),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 112,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.black.withOpacity(0.32),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          for (var i = 0; i < _apps.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _DockTile(
                  icon: _apps[i].$1,
                  label: _apps[i].$2,
                  accent: _apps[i].$3,
                  autofocus: i == 0 && false,
                ),
              ),
            ),
          const SizedBox(width: 6),
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white10,
            ),
            child: const Icon(Icons.add, color: Colors.white54),
          ),
        ],
      ),
    );
  }
}

class _DockTile extends StatefulWidget {
  const _DockTile({
    required this.icon,
    required this.label,
    required this.accent,
    this.autofocus = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool autofocus;

  @override
  State<_DockTile> createState() => _DockTileState();
}

class _DockTileState extends State<_DockTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              widget.accent.withOpacity(_focused ? 0.55 : 0.25),
              Colors.black.withOpacity(0.5),
            ],
          ),
          border: Border.all(
            color: _focused ? Colors.white : Colors.white24,
            width: _focused ? 2 : 1,
          ),
          boxShadow: _focused
              ? [
                  BoxShadow(
                    color: widget.accent.withOpacity(0.55),
                    blurRadius: 22,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            const SizedBox(width: 10),
            Icon(widget.icon, color: Colors.white, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
