import 'package:flutter/foundation.dart';

Uri apiBaseUri() {
  const configured = String.fromEnvironment('ORDIX_API_URL');
  final fallback = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:8000'
      : 'http://127.0.0.1:8000';
  return Uri.parse(configured.isEmpty ? fallback : configured);
}
