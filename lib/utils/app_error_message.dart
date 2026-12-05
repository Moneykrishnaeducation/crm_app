/// Shared user-facing error message normalization for API and page errors.
class AppErrorMessage {
  AppErrorMessage._();

  static const String temporarilyUnavailable = 'Temporarily unavailable';

  static final RegExp _infrastructureError = RegExp(
    r'cloudflare|origin web server|invalid or incomplete response|'
    r'web server is down|error\s*52[0-9]|attention required|'
    r'cf-ray|<html|<!doctype|bad gateway|gateway timeout',
    caseSensitive: false,
  );

  static bool isInfrastructureError(String? value) =>
      value != null && _infrastructureError.hasMatch(value);

  static String sanitize(
    String? value, {
    String fallback = temporarilyUnavailable,
  }) {
    final message = value?.trim() ?? '';
    if (message.isEmpty || isInfrastructureError(message)) return fallback;
    return message;
  }
}
