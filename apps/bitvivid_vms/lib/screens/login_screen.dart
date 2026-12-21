import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/site_store.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_seg_bar.dart';
import '../widgets/auth_split_scaffold.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final name = TextEditingController();
  final api = TextEditingController();
  final user = TextEditingController();
  final pass = TextEditingController();
  bool _appliedLast = false;
  bool _obscure = true;
  int _tab = 0;

  @override
  void dispose() {
    name.dispose();
    api.dispose();
    user.dispose();
    pass.dispose();
    super.dispose();
  }

  void _apply(SavedSite site) {
    name.text = site.name;
    api.text = site.api;
    user.text = site.user;
    pass.text = site.password;
    setState(() => _tab = 1);
  }

  void _submit(AppState s) {
    s.login(
      name: name.text,
      api: api.text,
      keycloak: '',
      realm: '',
      clientId: 'vmsfe',
      user: user.text,
      pass: pass.text,
    );
  }

  Future<void> _confirmDelete(BuildContext context, SavedSite site) async {
    final s = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Midnight.chrome,
        title: Text('Delete ${site.name}?'),
        content: Text(
          '${site.api}\n\nThis site is removed from this client. You can add it again later.',
          style: TextStyle(color: Midnight.muted, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await s.removeSite(site.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!s.booting && !_appliedLast && s.store.last != null) {
      _appliedLast = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final last = s.store.last!;
        name.text = last.name;
        api.text = last.api;
        user.text = last.user;
        pass.text = last.password;
      });
    }

    return AuthSplitScaffold(
      cardMaxHeight: 620,
      form: Padding(
        padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthFormHeader(subtitle: 'Connect a VMS site to continue'),
            const SizedBox(height: 8),
            Text(
              'Each site keeps its own credentials on this client. Auth config is read from the API.',
              style: TextStyle(color: Midnight.muted, fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 14),
            AppSegBar(
              labels: const ['Saved Sites', 'Add New Site'],
              selectedIndex: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: _tab == 0
                    ? _SavedSitesPane(
                        key: const ValueKey('saved'),
                        sites: s.savedSites,
                        status: s.status,
                        onConnect: s.connectSite,
                        onEdit: _apply,
                        onDelete: (site) => _confirmDelete(context, site),
                        onAdd: () => setState(() => _tab = 1),
                      )
                    : _AddSitePane(
                        key: const ValueKey('add'),
                        name: name,
                        api: api,
                        user: user,
                        pass: pass,
                        obscure: _obscure,
                        status: s.status,
                        onToggleObscure: () => setState(() => _obscure = !_obscure),
                        onSubmit: () => _submit(s),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedSitesPane extends StatelessWidget {
  const _SavedSitesPane({
    super.key,
    required this.sites,
    required this.status,
    required this.onConnect,
    required this.onEdit,
    required this.onDelete,
    required this.onAdd,
  });

  final List<SavedSite> sites;
  final String status;
  final ValueChanged<SavedSite> onConnect;
  final ValueChanged<SavedSite> onEdit;
  final ValueChanged<SavedSite> onDelete;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    if (sites.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.dns_outlined, size: 36, color: Midnight.muted),
                  const SizedBox(height: 10),
                  Text('No saved sites yet', style: TextStyle(color: Midnight.text, fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(
                    'Add a VMS site to connect from this client.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Midnight.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextButton(onPressed: onAdd, child: const Text('Add New Site')),
                ],
              ),
            ),
          ),
          if (status.isNotEmpty) Text(status, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Midnight.muted, fontSize: 12)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: sites.length,
            itemBuilder: (context, i) {
              final site = sites[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: Midnight.side,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    hoverColor: Midnight.hoverFill,
                    dense: true,
                    title: Text(site.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${site.user} · ${site.api}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Midnight.muted, fontSize: 11),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => onConnect(site),
                          child: const Text('Connect'),
                        ),
                        IconButton(
                          tooltip: 'Delete site',
                          onPressed: () => onDelete(site),
                          icon: Icon(Icons.delete_outline, size: 18, color: Midnight.muted),
                        ),
                      ],
                    ),
                    onTap: () => onEdit(site),
                  ),
                ),
              );
            },
          ),
        ),
        if (status.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(status, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Midnight.muted, fontSize: 12)),
        ],
      ],
    );
  }
}

class _AddSitePane extends StatelessWidget {
  const _AddSitePane({
    super.key,
    required this.name,
    required this.api,
    required this.user,
    required this.pass,
    required this.obscure,
    required this.status,
    required this.onToggleObscure,
    required this.onSubmit,
  });

  final TextEditingController name;
  final TextEditingController api;
  final TextEditingController user;
  final TextEditingController pass;
  final bool obscure;
  final String status;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthLabeledField(label: 'Site name', hint: 'Plant or office name', controller: name, textInputAction: TextInputAction.next, dense: true),
        const SizedBox(height: 8),
        AuthLabeledField(label: 'VMS API URL', hint: 'https://…', controller: api, textInputAction: TextInputAction.next, dense: true),
        const SizedBox(height: 8),
        AuthLabeledField(
          label: 'Username',
          hint: 'Enter username',
          controller: user,
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          dense: true,
        ),
        const SizedBox(height: 8),
        AuthLabeledField(
          label: 'Password',
          hint: 'Enter password',
          controller: pass,
          obscure: obscure,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => onSubmit(),
          dense: true,
          suffix: IconButton(
            onPressed: onToggleObscure,
            icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: Midnight.muted),
          ),
        ),
        const Spacer(),
        AuthPrimaryButton(label: 'Sign in', onPressed: onSubmit),
        if (status.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(status, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Midnight.muted, fontSize: 12)),
        ],
      ],
    );
  }
}
