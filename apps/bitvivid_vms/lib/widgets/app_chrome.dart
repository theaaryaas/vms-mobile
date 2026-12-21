import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../theme.dart';
import 'brand.dart';
import 'hover_tip.dart';

bool get isDesktopWindow =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

class AppChrome extends StatefulWidget {
  const AppChrome({super.key, required this.child, this.titleContent});

  final Widget child;
  final Widget? titleContent;

  @override
  State<AppChrome> createState() => _AppChromeState();
}

class _AppChromeState extends State<AppChrome> with WindowListener {
  bool _maximized = false;
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    if (!isDesktopWindow) return;
    windowManager.addListener(this);
    _sync();
  }

  Future<void> _sync() async {
    final max = await windowManager.isMaximized();
    final full = await windowManager.isFullScreen();
    if (!mounted) return;
    setState(() {
      _maximized = max;
      _fullscreen = full;
    });
  }

  @override
  void dispose() {
    if (isDesktopWindow) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  void onWindowEnterFullScreen() => setState(() => _fullscreen = true);

  @override
  void onWindowLeaveFullScreen() => setState(() => _fullscreen = false);

  Future<void> _toggleMax() async {
    if (_fullscreen) {
      await windowManager.setFullScreen(false);
      return;
    }
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  Future<void> _toggleFull() async {
    final full = await windowManager.isFullScreen();
    await windowManager.setFullScreen(!full);
  }

  @override
  Widget build(BuildContext context) {
    Widget body = widget.child;
    if (isDesktopWindow) {
      body = Column(
        children: [
          _TitleBar(
            maximized: _maximized,
            fullscreen: _fullscreen,
            titleContent: widget.titleContent,
            onMinimize: windowManager.minimize,
            onMaximize: _toggleMax,
            onFullscreen: _toggleFull,
            onClose: windowManager.close,
          ),
          Expanded(child: widget.child),
        ],
      );
    }
    if (!isDesktopWindow) return body;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f11): _toggleFull,
        const SingleActivator(LogicalKeyboardKey.escape): () async {
          if (await windowManager.isFullScreen()) {
            await windowManager.setFullScreen(false);
          }
        },
      },
      child: Focus(autofocus: true, child: body),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({
    required this.maximized,
    required this.fullscreen,
    required this.onMinimize,
    required this.onMaximize,
    required this.onFullscreen,
    required this.onClose,
    this.titleContent,
  });

  final bool maximized;
  final bool fullscreen;
  final Widget? titleContent;
  final VoidCallback onMinimize;
  final VoidCallback onMaximize;
  final VoidCallback onFullscreen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tall = titleContent != null;
    return Material(
      color: Midnight.chrome,
      child: SizedBox(
        height: tall ? 52 : 36,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Midnight.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(tall ? 10 : 10, 0, 6, 0),
                  child: ClipRect(
                    child: titleContent ??
                      DragToMoveArea(
                        child: GestureDetector(
                          onDoubleTap: fullscreen ? onFullscreen : onMaximize,
                          behavior: HitTestBehavior.opaque,
                          child: SizedBox.expand(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [
                                  BrandLogo(height: 16),
                                  const SizedBox(width: 10),
                                  Text(
                                    'BitVivid VMS',
                                    style: TextStyle(
                                      color: Midnight.text,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ),
                ),
              ),
              _CaptionButtons(
                barHeight: tall ? 52 : 36,
                maximized: maximized,
                fullscreen: fullscreen,
                onMinimize: onMinimize,
                onMaximize: onMaximize,
                onFullscreen: onFullscreen,
                onClose: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CaptionButtons extends StatelessWidget {
  const _CaptionButtons({
    required this.barHeight,
    required this.maximized,
    required this.fullscreen,
    required this.onMinimize,
    required this.onMaximize,
    required this.onFullscreen,
    required this.onClose,
  });

  final double barHeight;
  final bool maximized;
  final bool fullscreen;
  final VoidCallback onMinimize;
  final VoidCallback onMaximize;
  final VoidCallback onFullscreen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!fullscreen)
          _CaptionHit(
            height: barHeight,
            tooltip: 'Minimize',
            onTap: onMinimize,
            child: const Icon(Icons.horizontal_rule, size: 14),
          ),
        if (!fullscreen)
          _CaptionHit(
            height: barHeight,
            tooltip: maximized ? 'Restore' : 'Maximize',
            onTap: onMaximize,
            child: Icon(maximized ? Icons.filter_none : Icons.crop_square, size: maximized ? 13 : 15),
          ),
        _CaptionHit(
          height: barHeight,
          tooltip: fullscreen ? 'Exit full screen (Esc)' : 'Full screen (F11)',
          onTap: onFullscreen,
          child: Icon(fullscreen ? Icons.fullscreen_exit : Icons.fullscreen, size: 18),
        ),
        _CaptionHit(
          height: barHeight,
          tooltip: 'Close',
          hover: ThemeTokens.captionCloseHover,
          hoverIcon: Colors.white,
          onTap: onClose,
          child: const Icon(Icons.close, size: 18),
        ),
      ],
    );
  }
}

class _CaptionHit extends StatefulWidget {
  const _CaptionHit({
    required this.height,
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.hover,
    this.hoverIcon,
  });

  final double height;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  final Color? hover;
  final Color? hoverIcon;

  @override
  State<_CaptionHit> createState() => _CaptionHitState();
}

class _CaptionHitState extends State<_CaptionHit> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    return HoverTip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ColoredBox(
            color: _over ? (widget.hover ?? Midnight.cardHighest) : Colors.transparent,
            child: SizedBox(
              width: 46,
              height: widget.height,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: _over && widget.hoverIcon != null ? widget.hoverIcon : Midnight.text,
                    size: 16,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

