import 'package:flutter/material.dart';

import 'signal_panel.dart';
import 'signal_status.dart';

class SignalRecord {
  const SignalRecord({
    required this.title,
    required this.reference,
    required this.status,
    required this.tone,
  });

  final String title;
  final String reference;
  final String status;
  final SignalTone tone;
}

/// A small, bounded record list. Large datasets should use server pagination.
class SignalRegister extends StatelessWidget {
  const SignalRegister({
    super.key,
    required this.records,
    required this.titleLabel,
    required this.referenceLabel,
    required this.statusLabel,
    required this.emptyLabel,
  });

  final List<SignalRecord> records;
  final String titleLabel;
  final String referenceLabel;
  final String statusLabel;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (records.isEmpty) {
      return SignalPanel(child: Text(emptyLabel));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(children: [
                    Expanded(flex: 3, child: Text(titleLabel)),
                    Expanded(flex: 2, child: Text(referenceLabel)),
                    Expanded(flex: 2, child: Text(statusLabel)),
                  ]),
                ),
              for (var index = 0; index < records.length; index++) ...[
                if (!compact || index > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: compact
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(records[index].title, style: theme.textTheme.titleSmall),
                            const SizedBox(height: 6),
                            Text(records[index].reference, textDirection: TextDirection.ltr),
                            const SizedBox(height: 8),
                            SignalStatus(label: records[index].status, tone: records[index].tone),
                          ],
                        )
                      : Row(children: [
                          Expanded(flex: 3, child: Text(records[index].title)),
                          Expanded(flex: 2, child: Text(records[index].reference, textDirection: TextDirection.ltr)),
                          Expanded(flex: 2, child: SignalStatus(label: records[index].status, tone: records[index].tone)),
                        ]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
