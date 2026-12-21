import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

class SiteToastOverlay extends StatelessWidget {
  const SiteToastOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!s.hasSiteToast) return const SizedBox.shrink();
    final error = s.siteToastError;
    return Positioned(
      right: 20,
      bottom: 20,
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            decoration: BoxDecoration(
              color: Midnight.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: error ? Midnight.error.withValues(alpha: 0.45) : Midnight.line),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  error ? Icons.error_outline : Icons.info_outline,
                  size: 20,
                  color: error ? Midnight.error : Midnight.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.siteToastTitle,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.siteToastBody,
                        style: TextStyle(color: Midnight.muted, fontSize: 12, height: 1.35),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  onPressed: s.dismissSiteToast,
                  icon: Icon(Icons.close, size: 16, color: Midnight.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
