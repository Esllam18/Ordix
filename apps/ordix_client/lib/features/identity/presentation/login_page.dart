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
        title: const Text('ordix.', textDirection: TextDirection.ltr),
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
                    SignalPageHeading(
                      path: 'ORDIX / ACCESS',
                      title: Copy.signIn.of(context),
                      subtitle: Copy.loginHint.of(context),
                    ),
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
                      onPressed: state.busy ? null : submit,
                      child: Text((state.busy ? Copy.signingIn : Copy.signIn).of(context)),
                    ),
                    if (googleBrowserSupported) ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: state.busy ? null : beginGoogleLogin,
                        child: Text(Copy.googleSignIn.of(context)),
                      ),
                    ],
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
    );
  }
}
