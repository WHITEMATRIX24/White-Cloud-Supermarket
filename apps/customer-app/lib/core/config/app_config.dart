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

  static Uri get apiOrigin {
    final value = Uri.tryParse(apiBaseUrl);
    final local =
        flavor == Flavor.dev &&
        value != null &&
        value.scheme == 'http' &&
        const {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(value.host);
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
