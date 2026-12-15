enum Flavor { dev, staging, prod }

abstract final class AppConfig {
  static Flavor get flavor =>
      switch (const String.fromEnvironment('FLAVOR', defaultValue: 'dev')) {
        'prod' => Flavor.prod,
        'staging' => Flavor.staging,
        _ => Flavor.dev,
      };

  static String get apiBaseUrl => const String.fromEnvironment('API_BASE_URL');
  static const int apiTimeoutMs = int.fromEnvironment(
    'API_TIMEOUT_MS',
    defaultValue: 15000,
  );

  static bool get isProd => flavor == Flavor.prod;

  static bool _isDevHost(String host) {
    if (const {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(host)) {
      return true;
    }
    final parts = host.split('.');
    if (parts.length != 4) return false;
    final octets = parts.map(int.tryParse).toList(growable: false);
    if (octets.any((octet) => octet == null || octet < 0 || octet > 255)) {
      return false;
    }
    final a = octets[0]!;
    final b = octets[1]!;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168);
  }

  static Uri get apiOrigin {
    final value = Uri.tryParse(apiBaseUrl);
    final local =
        flavor == Flavor.dev &&
        value != null &&
        value.scheme == 'http' &&
        _isDevHost(value.host);
    if (value == null ||
        value.host.isEmpty ||
        value.userInfo.isNotEmpty ||
        value.hasQuery ||
        value.hasFragment ||
        (value.path.isNotEmpty && value.path != '/') ||
        (value.scheme != 'https' && !local)) {
      throw const FormatException('Configure a valid API origin.');
    }
    return value;
  }
}
