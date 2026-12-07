import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/config/app_config.dart';

/// Builds a configured [Dio] instance for the app.
///
/// Centralizing Dio construction keeps timeouts, base URL, headers and
/// interceptors consistent, and makes the client trivial to override in
/// tests (see `test/` for examples that inject a mock adapter).
abstract final class DioClient {
  static Dio create({List<Interceptor>? interceptors}) {
    final dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(milliseconds: AppConfig.apiTimeoutMs),
        receiveTimeout: const Duration(milliseconds: AppConfig.apiTimeoutMs),
        sendTimeout: const Duration(milliseconds: AppConfig.apiTimeoutMs),
        followRedirects: false,
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        // Let us handle non-2xx responses ourselves instead of throwing
        // opaque DioExceptions for every status code.
        validateStatus: (status) => status != null && status < 500,
      ),
    );

    if (interceptors != null) dio.interceptors.addAll(interceptors);

    return dio;
  }
}
