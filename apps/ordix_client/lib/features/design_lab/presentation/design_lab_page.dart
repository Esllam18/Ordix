import 'package:flutter/material.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

import '../../../core/localization/ordix_copy.dart';

class DesignLabPage extends StatefulWidget {
  const DesignLabPage({super.key});

  @override
  State<DesignLabPage> createState() => _DesignLabPageState();
}

class _DesignLabPageState extends State<DesignLabPage> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final records = [
      SignalRecord(title: Copy.sampleOne.of(context), reference: 'LAB-001',
        status: Copy.approved.of(context), tone: SignalTone.success),
      SignalRecord(title: Copy.sampleTwo.of(context), reference: 'LAB-002',
        status: Copy.inReview.of(context), tone: SignalTone.warning),
      SignalRecord(title: Copy.sampleThree.of(context), reference: 'LAB-003',
        status: Copy.draft.of(context), tone: SignalTone.neutral),
    ];
    final query = search.text.trim().toLowerCase();
    final filtered = records.where((record) =>
        '${record.title} ${record.reference} ${record.status}'.toLowerCase().contains(query)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(Copy.designLab.of(context))),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          return ListView(
            padding: EdgeInsets.all(constraints.maxWidth < 600 ? 16 : 32),
            children: [
              SignalPageHeading(
                path: 'ORDIX / SIGNAL',
                title: Copy.designLab.of(context),
                subtitle: Copy.labHint.of(context),
              ),
              TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: Copy.searchSamples.of(context),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: search.text.isEmpty ? null : IconButton(
                    tooltip: Copy.clearSearch.of(context),
                    onPressed: () => setState(search.clear),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SignalRegister(
                records: filtered,
                titleLabel: Copy.nameColumn.of(context),
                referenceLabel: Copy.referenceColumn.of(context),
                statusLabel: Copy.statusColumn.of(context),
                emptyLabel: Copy.noSamples.of(context),
              ),
              const SizedBox(height: 24),
              SignalPanel(
                child: Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    SignalStatus(label: Copy.approved.of(context), tone: SignalTone.success),
                    SignalStatus(label: Copy.inReview.of(context), tone: SignalTone.warning),
                    SignalStatus(label: Copy.draft.of(context), tone: SignalTone.neutral),
                    SignalStatus(label: Copy.errorSample.of(context), tone: SignalTone.error),
                    SignalStatus(label: Copy.infoSample.of(context), tone: SignalTone.info),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
