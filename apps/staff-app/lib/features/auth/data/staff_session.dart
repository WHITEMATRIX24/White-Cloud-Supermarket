import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:white_cloud_staff/core/error/failure.dart';
import 'package:white_cloud_staff/core/network/staff_api.dart';
import 'package:white_cloud_staff/core/storage/secure_store.dart';
import 'package:white_cloud_staff/core/utils/result.dart';
import 'package:white_cloud_staff/features/auth/domain/staff_auth.dart';
import 'package:white_cloud_staff/features/notifications/push_client.dart';

class StaffSession extends Interceptor implements StaffAuth {
  StaffSession(this._api, this._store, this._origin);

  final StaffApi _api;
  final SecureStore _store;
  final Uri? _origin;
  final _expiration = StreamController<void>.broadcast(sync: true);
  final _identity = '/v1/staff/auth/me';
  _Tokens? _tokens;
  String? _staffId;
  Future<Result<_Tokens>>? _refresh;
  Future<void> _storageWrites = Future<void>.value();
  int _generation = 0;
  String get _storageKey => 'white-cloud.staff.session.${_origin?.origin}';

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
    final expected = options.extra[StaffApi.expectedStaff];
    if (!_trusted(options) || expected != null && expected != _staffId) {
      handler.reject(
        DioException(requestOptions: options, type: DioExceptionType.cancel),
      );
      return;
    }
    final tokens = _tokens;
    if (options.extra[StaffApi.protected] == true && tokens != null) {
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
        options.extra[StaffApi.protected] != true ||
        options.extra[StaffApi.retried] == true ||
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
    options.extra[StaffApi.retried] = true;
    if (options.data case final FormData formData) {
      options.data = formData.clone();
    }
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
        '/v1/staff/auth/refresh',
        _Tokens.fromResponse,
        body: {'refresh_token': current.refresh},
        signedIn: false,
      );
      if (_generation != generation) {
        return const Result.err(ServerFailure(statusCode: 401));
      }
      final error = updated.failureOrNull;
      // An indeterminate refresh may have consumed the previous token.
      // Require sign-in instead of replaying that token.
      if (error != null) {
        final cacheFailure = await _clear();
        if (cacheFailure != null) return Result.err(cacheFailure);
      } else if (updated case Ok(:final value)) {
        await _save(value, generation);
      }
      return updated;
    } on Exception {
      if (_generation == generation) await _clear();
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

  Future<Failure?> _clear() async {
    _generation++;
    _refresh = null;
    _tokens = null;
    _staffId = null;
    if (!_expiration.isClosed) _expiration.add(null);
    try {
      await _writeStorage(() => _store.delete(_storageKey));
      return null;
    } on Exception {
      return const CacheFailure();
    }
  }

  @override
  Future<Result<StaffIdentity>> identity() async {
    final generation = _generation;
    final result = await _api.request('GET', _identity, _decodeIdentity);
    if (result case Ok(:final value) when generation == _generation) {
      _staffId = value.id;
    }
    return result;
  }

  @override
  Future<Result<StaffIdentity?>> restore() async {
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
    final identity = await this.identity();
    final failure = identity.failureOrNull;
    if (failure is ServerFailure && failure.statusCode == 401) {
      return const Result.ok(null);
    }
    return identity.map<StaffIdentity?>((staff) => staff);
  }

  @override
  Future<Result<StaffIdentity>> login(
    String loginName,
    String password,
    String? code,
  ) async {
    if (_origin == null) {
      return const Result.err(ServerFailure(code: 'API_ORIGIN_REQUIRED'));
    }
    final generation = _generation;
    final result = await _api.request(
      'POST',
      '/v1/staff/auth/login',
      _Tokens.fromResponse,
      body: {'login_name': loginName, 'password': password, 'totp_code': ?code},
      signedIn: false,
    );
    if (result case Err(:final failure)) return Result.err(failure);
    final tokens = result.valueOrNull!;
    try {
      if (_generation == generation) _staffId = null;
      await _save(tokens, generation);
      if (_generation != generation) {
        return const Result.err(ServerFailure(statusCode: 401));
      }
    } on Exception {
      _tokens = null;
      return const Result.err(CacheFailure());
    }
    final identity = await this.identity();
    if (identity.isErr && _generation == generation) {
      await _clear();
    }
    return identity;
  }

  @override
  Future<Result<void>> logout() async {
    await clearPushRegistration();
    final result = await _api.request('POST', '/v1/staff/auth/logout', (_) {});
    final cacheFailure = await _clear();
    return cacheFailure == null ? result : Result.err(cacheFailure);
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

StaffIdentity _decodeIdentity(Object? body) {
  final json = jsonObject(body);
  final mfa = json['mfa_verified'] as bool;
  final grants = <StaffGrant>[];
  final stores = <String, StaffStore>{};
  for (final entry in jsonList(json['roles'])) {
    final role = jsonObject(entry);
    final code = role['role_code'] as String;
    final store = role['store_id'] as String?;
    for (final match in StaffRole.values.where((value) => value.code == code)) {
      if (match.privileged && !mfa) continue;
      if ((match == StaffRole.superAdmin) != (store == null)) continue;
      grants.add((role: match, storeId: store));
      if (store != null && role['store'] != null) {
        final details = jsonObject(role['store']);
        stores[store] = (
          name: details['name'] as String,
          code: details['code'] as String,
          active: details['is_active'] as bool,
        );
      }
    }
  }
  return StaffIdentity(
    id: json['user_id'] as String,
    name: json['display_name'] as String,
    mfaVerified: mfa,
    grants: List.unmodifiable(grants),
    stores: Map.unmodifiable(stores),
  );
}
