import 'dart:math';

import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/utils/result.dart';

typedef Json = Map<String, Object?>;

Json jsonObject(Object? value) => value as Json;
List<Object?> jsonList(Object? value) => value as List<Object?>;

/// Generate a UUID per deliberate command. The screen keeps it on a retry.
String commandKey() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

Failure apiFailure(DioException error) {
  final response = error.response;
  if (response == null) return const NetworkFailure();
  final body = response.data;
  final detail = body is Json ? body['detail'] : null;
  final code = detail is Json ? detail['code'] : null;
  final retry = int.tryParse(response.headers.value('retry-after') ?? '');
  return ServerFailure(
    statusCode: response.statusCode,
    code: code is String ? code : null,
    retryAfter: retry == null ? null : Duration(seconds: retry),
  );
}

class StaffApi {
  StaffApi(this.dio);
  final Dio dio;

  static const protected = 'staffSessionRequired';
  static const retried = 'staffSessionRetried';
  static const expectedStaff = 'staffExpectedIdentity';

  Future<Result<T>> request<T>(
    String method,
    String path,
    T Function(Object?) decode, {
    Object? body,
    Json? query,
    String? key,
    String? staffId,
    bool signedIn = true,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        cancelToken: cancelToken,
        options: Options(
          method: method,
          followRedirects: false,
          contentType: body is FormData
              ? Headers.multipartFormDataContentType
              : null,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
          extra: {protected: signedIn, expectedStaff: ?staffId},
          headers: {'Idempotency-Key': ?key},
        ),
      );
      return Result.ok(decode(response.data));
    } on DioException catch (error) {
      return Result.err(apiFailure(error));
    } on FormatException {
      return const Result.err(DataFailure());
    } on TypeError {
      return const Result.err(DataFailure());
    }
  }
}
