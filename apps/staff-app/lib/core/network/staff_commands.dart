import 'dart:convert';

import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/utils/result.dart';

/// Owns retry identity for one active workspace. The backend is authoritative.
class StaffCommands {
  StaffCommands(this.api);

  final StaffApi api;
  final _uncertain = <String, String>{};

  Future<Result<T>> send<T>(
    String path,
    T Function(Object?) decode, {
    Json? body,
    String method = 'POST',
    Json? query,
    String? durableKey,
    String? staffId,
  }) async {
    final signature = jsonEncode((<Object?>[method, path, query, body]));
    final key = durableKey ?? _uncertain.putIfAbsent(signature, commandKey);
    final result = await api.request(
      method,
      path,
      decode,
      body: body,
      query: query,
      key: key,
      staffId: staffId,
    );
    final failure = result.failureOrNull;
    if (result.isOk ||
        failure is ServerFailure &&
            (failure.statusCode ?? 500) < 500 &&
            failure.statusCode != 429) {
      _uncertain.remove(signature);
    }
    return result;
  }
}
