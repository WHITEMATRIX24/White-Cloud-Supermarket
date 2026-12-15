import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:white_cloud_customer/core/error/failure.dart';
import 'package:white_cloud_customer/core/network/customer_api.dart';
import 'package:white_cloud_customer/core/storage/secure_store.dart';
import 'package:white_cloud_customer/core/utils/result.dart';
import 'package:white_cloud_customer/features/auth/domain/customer_auth.dart';
import 'package:white_cloud_customer/features/notifications/push_client.dart';

class CustomerSession extends Interceptor implements CustomerAuth {
  CustomerSession(this._api, this._store, this._origin);

  final CustomerApi _api;
  final SecureStore _store;
  final Uri? _origin;
  final _expiration = StreamController<void>.broadcast(sync: true);
  final _identity = '/v1/customer/auth/me';
  _Tokens? _tokens;
  Future<Result<_Tokens>>? _refresh;
  Future<void> _storageWrites = Future<void>.value();
  int _generation = 0;
  String get _storageKey => 'white-cloud.customer.session.${_origin?.origin}';

  @override
  Stream<void> get expiration => _expiration.stream;

  Future<void> dispose() => _expiration.close();

  bool _trusted(RequestOptions options) {
    return _origin != null &&
        const {'http', 'https'}.contains(options.uri.scheme) &&
        options.uri.origin == _origin.origin &&
        options.uri.path.startsWith('/v1/');
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_trusted(options)) {
      handler.reject(
        DioException(requestOptions: options, type: DioExceptionType.cancel),
      );
      return;
    }
    final tokens = _tokens;
    if (options.extra[CustomerApi.protected] == true && tokens != null) {
      options.headers['Authorization'] = 'Bearer ${tokens.access}';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    unawaited(_handleError(err, handler));
  }

  Future<void> _handleError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) async {
    final options = error.requestOptions;
    final tokens = _tokens;
    if (error.response?.statusCode != 401 ||
        options.extra[CustomerApi.protected] != true ||
        options.extra[CustomerApi.retried] == true ||
        tokens == null ||
        !_trusted(options)) {
      handler.next(error);
      return;
    }
    final generation = _generation;
    final result = options.headers['Authorization'] == 'Bearer ${tokens.access}'
        ? await (_refresh ??= _rotate(tokens, generation))
        : Result.ok(tokens);
    if (generation != _generation || result.isErr) {
      final failure = result.failureOrNull;
      if (failure is NetworkFailure ||
          failure is ServerFailure && (failure.statusCode ?? 0) >= 500 ||
          failure is CacheFailure) {
        handler.reject(
          DioException.connectionError(
            requestOptions: options,
            reason: 'Refresh unavailable',
          ),
        );
      } else {
        handler.next(error);
      }
      return;
    }
    if (options.cancelToken?.isCancelled ?? false) {
      handler.next(error);
      return;
    }
    options.extra[CustomerApi.retried] = true;
    try {
      handler.resolve(await _api.dio.fetch<Object?>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  Future<Result<_Tokens>> _rotate(_Tokens current, int generation) async {
    try {
      final updated = await _api.request(
        'POST',
        '/v1/customer/auth/refresh',
        _Tokens.fromResponse,
        body: {'refresh_token': current.refresh},
        signedIn: false,
      );
      if (_generation != generation) {
        return const Result.err(ServerFailure(statusCode: 401));
      }
      final error = updated.failureOrNull;
      if (error is ServerFailure && error.statusCode == 401) {
        await _clear();
      } else if (updated case Ok(:final value)) {
        await _save(value, generation);
      }
      return updated;
    } on Exception {
      return const Result.err(CacheFailure());
    } finally {
      if (_generation == generation) _refresh = null;
    }
  }

  Future<void> _save(_Tokens tokens, int generation) async {
    await _writeStorage(() async {
      if (_generation != generation) return;
      await _store.write(
        _storageKey,
        jsonEncode({'a': tokens.access, 'r': tokens.refresh}),
      );
      if (_generation == generation) _tokens = tokens;
    });
  }

  Future<void> _writeStorage(Future<void> Function() action) {
    final result = _storageWrites.then((_) => action());
    _storageWrites = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> _clear() async {
    _generation++;
    _refresh = null;
    _tokens = null;
    if (!_expiration.isClosed) _expiration.add(null);
    await _writeStorage(() => _store.delete(_storageKey));
  }

  Future<Result<String>> _me() => _api.request(
    'GET',
    _identity,
    (body) => jsonObject(body)['user_id'] as String,
  );

  @override
  Future<Result<String?>> restore() async {
    if (_origin == null) return const Result.ok(null);
    try {
      final content = await _store.read(_storageKey);
      if (content == null) return const Result.ok(null);
      final saved = jsonObject(jsonDecode(content));
      _tokens = _Tokens(saved['a'] as String, saved['r'] as String);
    } on FormatException {
      await _clear();
      return const Result.ok(null);
    } on TypeError {
      await _clear();
      return const Result.ok(null);
    } on Exception {
      return const Result.err(CacheFailure());
    }
    final identity = await _me();
    final failure = identity.failureOrNull;
    if (failure is ServerFailure && failure.statusCode == 401) {
      return const Result.ok(null);
    }
    return identity.map<String?>((id) => id);
  }

  @override
  Future<Result<OtpChallenge>> requestOtp(String phone) => _api.request(
    'POST',
    '/v1/customer/auth/otp',
    (body) {
      final data = jsonObject(body);
      return OtpChallenge(
        data['challenge_id'] as String,
        DateTime.parse(data['expires_at'] as String),
      );
    },
    body: {'phone_e164': phone},
    signedIn: false,
  );

  @override
  Future<Result<String>> confirmOtp(String challenge, String code) async {
    final generation = _generation;
    final result = await _api.request(
      'POST',
      '/v1/customer/auth/otp/confirm',
      _Tokens.fromResponse,
      body: {'challenge_id': challenge, 'code': code},
      signedIn: false,
    );
    if (result case Err(:final failure)) return Result.err(failure);
    final tokens = result.valueOrNull!;
    try {
      await _save(tokens, generation);
      if (_generation != generation) {
        return const Result.err(ServerFailure(statusCode: 401));
      }
    } on Exception {
      _tokens = null;
      return const Result.err(CacheFailure());
    }
    final identity = await _me();
    if (identity.isErr && _generation == generation) {
      await _clear();
    }
    return identity;
  }

  @override
  Future<Result<void>> logout() async {
    await clearPushRegistration();
    try {
      return await _api.request('POST', '/v1/customer/auth/logout', (_) {});
    } finally {
      try {
        await _clear();
      } on Exception {
        // The in-memory session is already cleared.
      }
    }
  }
}

class _Tokens {
  const _Tokens(this.access, this.refresh);
  final String access;
  final String refresh;

  static _Tokens fromResponse(Object? body) {
    final data = jsonObject(body);
    return _Tokens(
      data['access_token'] as String,
      data['refresh_token'] as String,
    );
  }
}
