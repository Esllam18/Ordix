import '../domain/session.dart';

bool get googleBrowserSupported => false;
String? takeGoogleResult() => null;
void beginGoogleLogin() {}
Future<Session> completeGoogleLogin() =>
    Future.error(UnsupportedError('Google web sign-in only'));
