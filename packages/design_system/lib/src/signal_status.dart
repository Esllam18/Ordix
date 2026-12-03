import 'package:flutter/material.dart';

enum SignalTone { neutral, success, warning, error, info }

@immutable
class SignalSemanticColors extends ThemeExtension<SignalSemanticColors> {
  const SignalSemanticColors({
    required this.success,
    required this.warning,
    required this.info,
  });

  final Color success;
  final Color warning;
  final Color info;

  @override
  SignalSemanticColors copyWith({Color? success, Color? warning, Color? info}) =>
      SignalSemanticColors(
        success: success ?? this.success,
        warning: warning ?? this.warning,
        info: info ?? this.info,
      );

  @override
  SignalSemanticColors lerp(covariant SignalSemanticColors? other, double t) {
    if (other == null) return this;
    return SignalSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
    );
  }
}

class SignalStatus extends StatelessWidget {
  const SignalStatus({super.key, required this.label, required this.tone});

  final String label;
  final SignalTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = theme.extension<SignalSemanticColors>()!;
    final color = switch (tone) {
      SignalTone.neutral => theme.colorScheme.onSurfaceVariant,
      SignalTone.success => semantic.success,
      SignalTone.warning => semantic.warning,
      SignalTone.error => theme.colorScheme.error,
      SignalTone.info => semantic.info,
    };
    final icon = switch (tone) {
      SignalTone.neutral => Icons.remove_circle_outline,
      SignalTone.success => Icons.check_circle_outline,
      SignalTone.warning => Icons.schedule_outlined,
      SignalTone.error => Icons.error_outline,
      SignalTone.info => Icons.info_outline,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Flexible(child: Text(label, style: TextStyle(color: color))),
      ],
    );
  }
}
