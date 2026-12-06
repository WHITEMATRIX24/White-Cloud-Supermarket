import 'package:dio/dio.dart';
import 'package:white_cloud_customer/core/config/app_config.dart';

abstract final class DioClient {
  static Dio create() => Dio(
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
    ),
  );
}
