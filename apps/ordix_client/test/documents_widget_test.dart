import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ordix_client/features/contracts/data/contracts_api.dart';
import 'package:ordix_client/features/contracts/presentation/contracts_page.dart' show contractsApiProvider;
import 'package:ordix_client/app/ordix_app.dart';
import 'package:ordix_client/features/identity/domain/session.dart';
import 'package:ordix_client/features/identity/presentation/session_controller.dart';
import 'package:ordix_client/features/organizations/domain/workspace.dart';
import 'package:ordix_client/features/organizations/presentation/workspace_providers.dart';
import 'package:ordix_client/features/settings/presentation/preferences_controller.dart';
import 'package:ordix_client/features/system/presentation/health_providers.dart';
import 'package:ordix_client/features/documents/domain/document.dart';
import 'package:ordix_client/features/documents/data/document_picker.dart';
import 'package:ordix_client/features/documents/presentation/document_providers.dart';
import 'widget_test.dart' show FakePreferences, FakeHealthRepository;

class FakeDocuments implements DocumentsRepository {
  final records = <DocumentRecord>[];
  int reads = 0;
  final folderList = <DocumentFolder>[];
  @override
  Future<List<DocumentFolder>> folders(String token, String org) async => List.of(folderList);
  @override
  Future<void> createFolder(String token, String org, String name, String? parent) async {
    folderList.add(DocumentFolder('folder-${folderList.length}', name, parent));
  }
  @override
  Future<void> move(String token, String org, String id, String? folder) async {
    final i = records.indexWhere((r) => r.id == id);
    final r = records[i];
    records[i] = DocumentRecord(id: r.id, name: r.name, mediaType: r.mediaType, size: r.size, createdAt: r.createdAt, archived: r.archived, folderId: folder, version: r.version);
  }
  @override
  Future<List<DocumentVersion>> versions(String token, String org, String id) async => [];
  @override
  Future<void> addVersion(String token, String org, String id, String name, Uint8List bytes) async {
    final i = records.indexWhere((r) => r.id == id);
    final r = records[i];
    records[i] = DocumentRecord(id: r.id, name: r.name, mediaType: r.mediaType, size: bytes.length, createdAt: r.createdAt, archived: r.archived, folderId: r.folderId, version: r.version + 1);
  }
  @override
  Future<Uint8List> versionContent(String token, String org, String id, DocumentVersion version) async => Uint8List(0);

  @override
  Future<List<DocumentRecord>> list(String token, String org, int offset, {String query = '', String media = '', bool archived = false, String sort = 'newest', String? folder}) async {
    reads++;
    return records.where((r) => r.archived == archived && r.name.contains(query) && (folder == null || (r.folderId ?? '') == folder)).toList();
  }

  @override
  Future<void> setArchived(String token, String org, String id, bool archived) async {
    final i = records.indexWhere((r) => r.id == id);
    final r = records[i];
    records[i] = DocumentRecord(id: r.id, name: r.name, mediaType: r.mediaType,
      size: r.size, createdAt: r.createdAt, archived: archived, folderId: r.folderId, version: r.version);
  }

  @override
  Future<void> upload(String token, String org, String name, Uint8List bytes, {String? folder}) async {
    records.add(DocumentRecord(id: 'test-${records.length}', name: name, mediaType: 'application/pdf',
      size: bytes.length, createdAt: DateTime.utc(2026, 1, 1), folderId: folder));
  }

  @override
  Future<Uint8List> preview(String token, String org, DocumentRecord document) async => Uint8List(0);

  @override
  Future<Uint8List> download(String token, String org, DocumentRecord document) async =>
      Uint8List.fromList([1, 2, 3]);
}

class FakePicker extends DocumentPicker {
  bool saved = false;
  @override
  Future<List<BatchFile>> pickBatch() async => [
    BatchFile('first.pdf', () async => PickedDocument('first.pdf', Uint8List.fromList([1, 2, 3]))),
    BatchFile('too-big.pdf', () async => throw const DocumentFailure(413)),
    BatchFile('last.pdf', () async => PickedDocument('last.pdf', Uint8List.fromList([1, 2, 3]))),
  ];
  @override
  Future<PickedDocument?> pick() async =>
      PickedDocument('sample.pdf', Uint8List.fromList([1, 2, 3]));

  @override
  Future<void> save(String name, Uint8List bytes) async { saved = true; }
}

void main() {
  Future<void> openDocuments(WidgetTester tester, FakeDocuments repo, FakePicker picker, String role, double width) async {
    await tester.binding.setSurfaceSize(Size(width, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
        initialSessionProvider.overrideWithValue(const Session(token: 'test', displayName: 'Test', email: 'test@example.test')),
        selectedWorkspaceProvider.overrideWith((ref) => Workspace(id: 'org', name: 'Synthetic', role: role)),
        // The initial owner overview is unrelated to this document test.
        // Simulate an unavailable commercial API without actual HTTP calls.
        contractsApiProvider.overrideWith((ref) {
          final client = MockClient((_) async => http.Response('{}', 503));
          ref.onDispose(client.close);
          return ContractsApi(client, Uri.parse('https://example.test'));
        }),
        documentsRepositoryProvider.overrideWithValue(repo),
        documentPickerProvider.overrideWithValue(picker),
      ],
      child: const OrdixApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
  }

  for (final width in [390.0, 1366.0]) {
    testWidgets('owner uploads and downloads at $width', (tester) async {
      final repo = FakeDocuments();
      final picker = FakePicker();
      await openDocuments(tester, repo, picker, 'owner', width);
      expect(repo.reads, greaterThan(0));
      final scrollable = find.descendant(of: find.byKey(const Key('document-register-scroll')), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.text('No documents yet'), 120, scrollable: scrollable);
      expect(find.text('No documents yet'), findsOneWidget);
      await tester.scrollUntilVisible(find.widgetWithText(FilledButton, 'Upload file'), -120, scrollable: scrollable);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Upload file'));
      await tester.tap(find.widgetWithText(FilledButton, 'Upload file'));
      await tester.pumpAndSettle();
      expect(repo.records.single.name, 'sample.pdf');
      await tester.scrollUntilVisible(find.text('sample.pdf'), 120, scrollable: scrollable);
      expect(find.text('sample.pdf'), findsOneWidget);
      final download = find.byTooltip('Download file');
      await tester.ensureVisible(download);
      await tester.tap(download);
      await tester.pumpAndSettle();
      expect(picker.saved, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('member cannot load documents', (tester) async {
    final repo = FakeDocuments();
    await openDocuments(tester, repo, FakePicker(), 'member', 390);
    expect(repo.reads, 0);
    expect(find.text('Document access is currently limited to the owner.'), findsOneWidget);
  });

  testWidgets('search archive and restore use the repository', (tester) async {
    final repo = FakeDocuments();
    repo.records.add(DocumentRecord(id: 'test', name: 'sample.pdf', mediaType: 'application/pdf',
      size: 3, createdAt: DateTime.utc(2026, 1, 1)));
    await openDocuments(tester, repo, FakePicker(), 'owner', 1366);
    await tester.enterText(find.byType(TextField), 'absent');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Search'));
    await tester.pumpAndSettle();
    expect(find.text('No matching documents'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('document-menu-test'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive file'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();
    expect(repo.records.single.archived, isTrue);
    expect(find.text('sample.pdf'), findsNothing);
    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('sample.pdf'), findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore file'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();
    expect(repo.records.single.archived, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creates a folder and uploads another version', (tester) async {
    final repo = FakeDocuments();
    repo.records.add(DocumentRecord(id: 'test', name: 'sample.pdf', mediaType: 'application/pdf',
      size: 3, createdAt: DateTime.utc(2026, 1, 1)));
    await openDocuments(tester, repo, FakePicker(), 'owner', 1366);
    await tester.tap(find.widgetWithText(OutlinedButton, 'New folder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Drawings');
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();
    expect(repo.folderList.single.name, 'Drawings');
    final menu = find.byKey(const ValueKey('document-menu-test'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload new version'));
    await tester.pumpAndSettle();
    expect(repo.records.single.version, 2);
    expect(find.text('V2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('batch continues after a rejected file', (tester) async {
    final repo = FakeDocuments();
    await openDocuments(tester, repo, FakePicker(), 'owner', 1366);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Upload multiple'));
    await tester.pumpAndSettle();
    expect(repo.records.map((r) => r.name), ['first.pdf', 'last.pdf']);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
