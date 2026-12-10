import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/api_config.dart';
import '../data/document_picker.dart';
import '../data/http_documents_repository.dart';
import '../domain/document.dart';

final documentsRepositoryProvider = Provider<DocumentsRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpDocumentsRepository(client, apiBaseUri());
});

final documentPickerProvider = Provider<DocumentPicker>((ref) => DocumentPicker());
