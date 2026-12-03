import 'package:flutter/material.dart';

class SignalPanel extends StatelessWidget {
  const SignalPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }
}

class SignalPageHeading extends StatelessWidget {
  const SignalPageHeading({
    super.key,
    required this.path,
    required this.title,
    required this.subtitle,
  });

  final String path;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(path, style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1)),
        const SizedBox(height: 12),
        Text(title, style: theme.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(subtitle, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        const Divider(height: 48),
      ],
    );
  }
}
