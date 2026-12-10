import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';
import '../../settings/domain/workspace_preferences.dart';
import '../../settings/presentation/preferences_controller.dart';
import 'session_controller.dart';
import '../data/google_browser.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !googleBrowserSupported) return;
      final result = takeGoogleResult();
      if (result != null) ref.read(sessionProvider.notifier).finishGoogle(result);
    });
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    final secret = password.text;
    password.clear();
    ref.read(sessionProvider.notifier).login(email.text.trim(), secret);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sessionProvider);
    final prefs = ref.watch(preferencesProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const OrdixWordmark(),
        actions: [
          TextButton(
            onPressed: prefs.saving ? null : () => ref.read(preferencesProvider.notifier).update(
              language: prefs.value.language == WorkspaceLanguage.en ? WorkspaceLanguage.ar : WorkspaceLanguage.en,
            ),
            child: Text(prefs.value.language == WorkspaceLanguage.en ? 'العربية' : 'English'),
          ),
          IconButton(
            tooltip: Copy.appearance.of(context),
            onPressed: prefs.saving ? null : () => ref.read(preferencesProvider.notifier).update(
              appearance: theme.brightness == Brightness.dark ? AppearanceMode.light : AppearanceMode.dark,
            ),
            icon: const Icon(Icons.contrast_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 960 && constraints.maxHeight >= 560;
          return Row(children: [
            if (wide) const Expanded(flex: 5, child: _AccessBrandPanel()),
            Expanded(
              flex: 6,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!wide) ...[
                            const Align(alignment: AlignmentDirectional.centerStart, child: OrdixMark(size: 48)),
                            const SizedBox(height: 12),
                          ],
                          SignalPageHeading(
                            path: Copy.accessLabel.of(context),
                            title: Copy.signIn.of(context),
                            subtitle: Copy.loginHint.of(context),
                          ),
                          if (googleBrowserSupported) ...[
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              ),
                              onPressed: state.busy ? null : beginGoogleLogin,
                              child: Text(Copy.googleSignIn.of(context)),
                            ),
                            const SizedBox(height: 16),
                            Text(Copy.orUseEmail.of(context), style: theme.textTheme.bodySmall),
                            const SizedBox(height: 12),
                          ],
                    TextFormField(
                      key: const Key('login-email'),
                      controller: email,
                      enabled: !state.busy,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.username],
                      decoration: InputDecoration(labelText: Copy.email.of(context)),
                      validator: (value) => value == null || value.trim().isEmpty ? Copy.requiredField.of(context) : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('login-password'),
                      controller: password,
                      enabled: !state.busy,
                      obscureText: obscure,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: Copy.password.of(context),
                        suffixIcon: IconButton(
                          tooltip: (obscure ? Copy.showPassword : Copy.hidePassword).of(context),
                          onPressed: () => setState(() => obscure = !obscure),
                          icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        ),
                      ),
                      validator: (value) => value == null || value.isEmpty ? Copy.requiredField.of(context) : null,
                      onFieldSubmitted: (_) { if (!state.busy) submit(); },
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: state.busy ? null : submit,
                      child: Text((state.busy ? Copy.signingIn : Copy.signIn).of(context)),
                    ),
                    if (state.error != null) ...[
                      const SizedBox(height: 16),
                      SignalStatus(
                        label: (switch (state.error!) {
                          SessionError.invalid => Copy.invalidLogin,
                          SessionError.unavailable => Copy.sessionUnavailable,
                          SessionError.googleFailed => Copy.googleFailed,
                          SessionError.googleUnconfigured => Copy.googleUnconfigured,
                          SessionError.googleConflict => Copy.googleConflict,
                        }).of(context),
                        tone: SignalTone.error,
                      ),
                    ],
                    if (prefs.failed) Text(Copy.saveFailed.of(context)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

class _AccessBrandPanel extends StatelessWidget {
  const _AccessBrandPanel();

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF181C1A);
    const paper = Color(0xFFEDF0E6);
    const muted = Color(0xFFAEB7AA);
    const signal = Color(0xFFD0E87A);
    return ColoredBox(
      color: ink,
      child: LayoutBuilder(builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(40),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: (constraints.maxHeight - 80).clamp(0.0, double.infinity).toDouble()),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const OrdixMark(size: 76, inverse: true),
                const SizedBox(height: 28),
                Text(Copy.workspaceLabel.of(context), style: const TextStyle(
                  color: signal, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1.4)),
                const SizedBox(height: 12),
                Text(Copy.brandHeadline.of(context), style: const TextStyle(
                  color: paper, fontSize: 46, fontWeight: FontWeight.w800, height: 1.12)),
                const SizedBox(height: 16),
                Text(Copy.brandDescription.of(context), style: const TextStyle(
                  color: muted, fontSize: 16, height: 1.5)),
                const SizedBox(height: 32),
                const SizedBox(width: double.infinity, height: 160, child: SignalBlueprint()),
                const SizedBox(height: 24),
                Text(Copy.brandTagline.of(context), style: const TextStyle(color: muted, fontSize: 13)),
              ],
            ),
          ),
        );
      }),
    );
  }
}
