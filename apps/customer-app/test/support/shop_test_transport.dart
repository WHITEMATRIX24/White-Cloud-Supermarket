import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:white_cloud_customer/core/storage/key_value_store.dart';
import 'package:white_cloud_customer/core/storage/secure_store.dart';

class RecordingAdapter implements HttpClientAdapter {
  RecordingAdapter(this.respond);
  final Future<ResponseBody> Function(RequestOptions) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(
      options.copyWith(
        headers: {...options.headers},
        extra: {...options.extra},
      ),
    );
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody response(Object? content, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(content),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class TestSecureStore implements SecureStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<void> deleteAll() async => values.clear();
}

class TestPreferences implements KeyValueStore {
  final values = <String, Object>{};
  @override
  Future<bool> clear() async {
    values.clear();
    return true;
  }

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;
  @override
  Future<String?> getString(String key) async => values[key] as String?;
  @override
  Future<bool> remove(String key) async => values.remove(key) != null;
  @override
  Future<bool> setBool(String key, {required bool value}) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    return true;
  }
}
