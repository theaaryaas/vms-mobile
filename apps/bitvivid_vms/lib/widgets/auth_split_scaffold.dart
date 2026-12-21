import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'brand.dart';

const loginLottieAsset = 'assets/login.json';
const loginWebsite = 'bitvividsolutions.com';
const loginProductName = 'Video Management System';

/// Shared split login card: illustration from [loginLottieAsset] plus a form pane.
class AuthSplitScaffold extends StatelessWidget {
  const AuthSplitScaffold({super.key, required this.form, this.cardMaxHeight});

  final Widget form;
  final double? cardMaxHeight;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Scaffold(
      backgroundColor: Midnight.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final maxW = wide ? 920.0 : 440.0;
            final maxH = (cardMaxHeight ?? (wide ? 560.0 : box.maxHeight)).clamp(360.0, 720.0);
            final fill = cardMaxHeight != null && wide;
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxW,
                    minHeight: fill ? maxH : 0,
                    maxHeight: maxH,
                  ),
                  child: Material(
                    color: Midnight.card,
                    elevation: 8,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Expanded(child: _LoginIllustration()),
                              Expanded(child: form),
                            ],
                          )
                        : form,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LoginIllustration extends StatelessWidget {
  const _LoginIllustration();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Midnight.primaryContainer.withValues(alpha: Midnight.dark ? 0.35 : 0.55),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Lottie.asset(
          loginLottieAsset,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) => Icon(Icons.lock_outline, size: 72, color: Midnight.primary),
        ),
      ),
    );
  }
}

class AuthFormHeader extends StatelessWidget {
  const AuthFormHeader({super.key, required this.subtitle});

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BrandLogo(height: 44),
        const SizedBox(height: 8),
        Text(loginWebsite, style: TextStyle(color: Midnight.muted, fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        Text(loginProductName, style: TextStyle(color: Midnight.text, fontSize: 20, fontWeight: FontWeight.w800, height: 1.2)),
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(color: Midnight.muted, fontSize: 13)),
      ],
    );
  }
}

class AuthLabeledField extends StatelessWidget {
  const AuthLabeledField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.obscure = false,
    this.enabled = true,
    this.suffix,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.dense = false,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final bool enabled;
  final Widget? suffix;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(10);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: Midnight.text, fontSize: 12, fontWeight: FontWeight.w600)),
        SizedBox(height: dense ? 4 : 6),
        TextField(
          controller: controller,
          enabled: enabled,
          obscureText: obscure,
          autofillHints: autofillHints,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Midnight.muted, fontSize: 13),
            filled: true,
            fillColor: Midnight.lowest,
            suffixIcon: suffix,
            isDense: dense,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 10 : 12),
            border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: Midnight.line)),
            enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: Midnight.line)),
            focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: Midnight.primary, width: 1.4)),
          ),
        ),
      ],
    );
  }
}

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: Midnight.primary,
          foregroundColor: Midnight.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_forward, size: 18),
        iconAlignment: IconAlignment.end,
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}
