import 'package:flutter/foundation.dart';

Uri apiBaseUri() {
  const configured = String.fromEnvironment('ORDIX_API_URL');
  final fallback = kIsWeb
      ? 'http://localhost:8010'
      : defaultTargetPlatform == TargetPlatform.android
          ? 'http://10.0.2.2:8010'
          : 'http://127.0.0.1:8010';
  return Uri.parse(configured.isEmpty ? fallback : configured);
}
