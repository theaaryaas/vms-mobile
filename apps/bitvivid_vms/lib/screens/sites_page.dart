import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/site_store.dart';
import '../state/app_state.dart';
import '../theme.dart';

class SitesPage extends StatelessWidget {
  const SitesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return ColoredBox(
      color: Midnight.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sites', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(
                        'Manage connected VMS servers and active operator sessions.',
                        style: TextStyle(color: Midnight.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _siteForm(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add site'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: s.signOut,
                  icon: const Icon(Icons.logout, size: 16),
                  label: const Text('Sign out all'),
                ),
              ],
            ),
            if (s.connecting) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 20),
            Expanded(
              child: ListView(
                children: [
                  for (final site in s.savedSites) _SiteCard(site: site),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _siteForm(BuildContext context, {SavedSite? existing}) async {
    final s = context.read<AppState>();
    final name = TextEditingController(text: existing?.name ?? '');
    final api = TextEditingController(text: existing?.api ?? '');
    final user = TextEditingController(text: existing?.user ?? '');
    final pass = TextEditingController();
    final editing = existing != null;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Midnight.chrome,
        title: Text(editing ? 'Edit site' : 'Add site'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                editing
                    ? 'Change the display name without reconnecting. URL, username, or a new password signs in again.'
                    : 'Only this site’s API and operator credentials. Auth endpoints are loaded from the server.',
                style: TextStyle(color: Midnight.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Site name')),
              TextField(controller: api, decoration: const InputDecoration(labelText: 'VMS API URL')),
              TextField(controller: user, decoration: const InputDecoration(labelText: 'Username')),
              TextField(
                controller: pass,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Password',
                  hintText: editing ? 'Leave blank to keep current' : null,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final n = name.text.trim();
              final a = api.text.trim();
              final u = user.text.trim();
              final p = pass.text;
              Navigator.pop(ctx);
              if (editing) {
                await s.updateSite(
                  site: existing,
                  name: n,
                  api: a,
                  user: u,
                  pass: p,
                );
              } else {
                await s.login(
                  name: n,
                  api: a,
                  keycloak: '',
                  realm: '',
                  clientId: 'vmsfe',
                  user: u,
                  pass: p,
                );
              }
            },
            child: Text(editing ? 'Save' : 'Sign in and save'),
          ),
        ],
      ),
    );
    name.dispose();
    api.dispose();
    user.dispose();
    pass.dispose();
  }

  static Future<void> _confirmDelete(BuildContext context, SavedSite site, {required bool onWall}) async {
    final s = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Midnight.chrome,
        title: Text('Delete ${site.name}?'),
        content: Text(
          onWall
              ? '${site.api}\n\nThis site is removed from this client and taken off the wall. Cameras from ${site.name} leave the grid.'
              : '${site.api}\n\nThis site is removed from this client. You can add it again later.',
          style: TextStyle(color: Midnight.muted, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await s.removeSite(site.id);
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({required this.site});
  final SavedSite site;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final label = s.siteStatusLabel(site);
    final ok = s.siteStatusOk(site);
    final onWall = s.isWallSite(site.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Midnight.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(site.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  '${site.api}  ·  ${site.user}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Midnight.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: ok ? Midnight.successContainer : Midnight.errorContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: ok ? Midnight.green : Midnight.error,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: ok ? Midnight.onSuccessContainer : Midnight.onErrorContainer,
                ),
              ),
            ]),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Edit site',
            onPressed: () => SitesPage._siteForm(context, existing: site),
            icon: Icon(Icons.edit_outlined, size: 18, color: Midnight.muted),
          ),
          IconButton(
            tooltip: 'Delete site',
            onPressed: () => SitesPage._confirmDelete(context, site, onWall: onWall),
            icon: Icon(Icons.delete_outline, size: 18, color: Midnight.muted),
          ),
          const SizedBox(width: 4),
          OutlinedButton(
            onPressed: () async {
              if (onWall) {
                s.setPage(AppState.pageMonitor);
                return;
              }
              await s.connectSite(site);
              if (s.isWallSite(site.id)) s.setPage(AppState.pageMonitor);
            },
            child: Text(onWall ? 'On wall' : 'Add to wall'),
          ),
        ],
      ),
    );
  }
}
