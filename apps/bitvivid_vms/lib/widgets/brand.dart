import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 36});

  final double height;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: height + 8,
        maxWidth: height * 4.4,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Image.asset(
            'assets/brand/weblogo.png',
            height: height,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}

class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandLogo(height: compact ? 36 : 56),
        SizedBox(height: compact ? 10 : 14),
        Text(
          'VMS',
          style: TextStyle(
            color: Midnight.text,
            fontSize: compact ? 18 : 28,
            fontWeight: FontWeight.w700,
            letterSpacing: 3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'The Ultimate Video management solution',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Midnight.muted,
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
