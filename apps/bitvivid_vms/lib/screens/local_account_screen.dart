import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/local_account.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/auth_split_scaffold.dart';

class LocalAccountScreen extends StatefulWidget {
  const LocalAccountScreen({super.key});

  @override
  State<LocalAccountScreen> createState() => _LocalAccountScreenState();
}

class _LocalAccountScreenState extends State<LocalAccountScreen> {
  final user = TextEditingController();
  final pass = TextEditingController();
  final confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    user.dispose();
    pass.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> _confirmReset(BuildContext context, AppState s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset this PC?'),
        content: const Text(
          'This removes the local operator account and stored VMS passwords and tokens on this client. Saved site names stay, but you must create a new local account and sign in to each site again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset this PC')),
        ],
      ),
    );
    if (ok == true) await s.resetLocalPc();
  }

  void _submit(AppState s, bool create) {
    if (create) {
      s.createLocalOperator(user: user.text, password: pass.text, confirm: confirm.text);
    } else {
      s.loginLocal(user: user.text, password: pass.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final create = !s.hasLocalAccount;
    return AuthSplitScaffold(
      form: AutofillGroup(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
          child: LayoutBuilder(
            builder: (context, box) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AuthFormHeader(subtitle: create ? 'Create an account to continue' : 'Sign in to continue'),
                      const SizedBox(height: 22),
                      AuthLabeledField(
                        label: 'Username',
                        hint: 'Enter username',
                        controller: user,
                        enabled: !s.localBusy,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 14),
                      AuthLabeledField(
                        label: 'Password',
                        hint: 'Enter password',
                        controller: pass,
                        enabled: !s.localBusy,
                        obscure: _obscure,
                        autofillHints: create ? const [AutofillHints.newPassword] : const [AutofillHints.password],
                        textInputAction: create ? TextInputAction.next : TextInputAction.done,
                        onSubmitted: (_) {
                          if (!create) _submit(s, false);
                        },
                        suffix: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: Midnight.muted),
                        ),
                      ),
                      if (create) ...[
                        const SizedBox(height: 14),
                        AuthLabeledField(
                          label: 'Confirm password',
                          hint: 'Re-enter password',
                          controller: confirm,
                          enabled: !s.localBusy,
                          obscure: _obscure,
                          autofillHints: const [AutofillHints.newPassword],
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(s, true),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Minimum $localAccountMinPasswordLength characters. Stored as an Argon2id hash on this PC.',
                          style: TextStyle(color: Midnight.muted, fontSize: 11),
                        ),
                      ],
                      const SizedBox(height: 20),
                      AuthPrimaryButton(
                        label: create ? 'Create account' : 'Sign in',
                        onPressed: s.localBusy ? null : () => _submit(s, create),
                      ),
                      if (s.localBusy) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                      ],
                      if (s.localStatus.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(s.localStatus, style: TextStyle(color: Midnight.muted, fontSize: 12)),
                      ],
                      if (!create) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: s.localBusy ? null : () => _confirmReset(context, s),
                            child: const Text('Forgot password? Reset this PC'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
