import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/brand.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.message});

  final String? message;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().markSplashPainted();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final current = widget.message ?? s.bootMessage;
    return Scaffold(
      backgroundColor: Midnight.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: _BrandBackdrop()),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandLockup(),
                    const SizedBox(height: 8),
                    Text(
                      'Version ${s.appVersion}',
                      style: mono(color: Midnight.muted, size: 11),
                    ),
                    const SizedBox(height: 36),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                      decoration: BoxDecoration(
                        color: Midnight.card.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Midnight.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Starting BitVivid VMS',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 14),
                          for (var i = 0; i < s.bootSteps.length; i++)
                            _BootRow(
                              label: s.bootSteps[i],
                              state: i < s.bootStep
                                  ? _BootState.done
                                  : i == s.bootStep
                                      ? _BootState.active
                                      : _BootState.pending,
                            ),
                          const SizedBox(height: 16),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              minHeight: 4,
                              value: s.bootProgress,
                              color: Midnight.primary,
                              backgroundColor: Midnight.cardHighest,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            current,
                            style: TextStyle(color: Midnight.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      '© BitVivid Solutions · The Ultimate Video management solution',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Midnight.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _BootState { pending, active, done }

class _BootRow extends StatelessWidget {
  const _BootRow({required this.label, required this.state});

  final String label;
  final _BootState state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      _BootState.done => Midnight.green,
      _BootState.active => Midnight.primary,
      _BootState.pending => Midnight.muted.withValues(alpha: 0.45),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: switch (state) {
              _BootState.done => Icon(Icons.check_circle, size: 16, color: color),
              _BootState.active => Padding(
                  padding: const EdgeInsets.all(2),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                ),
              _BootState.pending => Icon(Icons.circle_outlined, size: 14, color: color),
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: state == _BootState.active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandBackdrop extends StatelessWidget {
  const _BrandBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.35),
          radius: 1.15,
          colors: [Midnight.cardHighest, Midnight.bg],
        ),
      ),
      child: CustomPaint(painter: _GridPainter()),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Midnight.text.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    const step = 28.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
