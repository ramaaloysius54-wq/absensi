import 'dart:async';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';
import '../../shared/models/models.dart';

BaseOptions options(String root) {
  final uri = Uri.tryParse(root);
  require(
    uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment,
    'API_URL harus berupa URL HTTPS.',
  );
  return BaseOptions(
    baseUrl: root.endsWith('/') ? root : '$root/',
    connectTimeout: const Duration(seconds: 8),
    sendTimeout: const Duration(seconds: 25),
    receiveTimeout: const Duration(seconds: 15),
    followRedirects: false,
    headers: {'Accept': 'application/json'},
  );
}

/// Retries share one token exchange. A request cannot cross a login boundary.
class SecurityInterceptor extends Interceptor {
  SecurityInterceptor(
    this.dio,
    this.current,
    this.exchange,
    this.save,
    this.expire,
    this.generation,
  );
  final Dio dio;
  final Session? Function() current;
  final Future<Session> Function(Session) exchange;
  final Future<void> Function(Session) save;
  final Future<void> Function() expire;
  final int Function() generation;
  Future<void>? _refresh;
  int _generation = -1;
  Future<void> _renew(Session before, int epoch) async {
    final after = await exchange(before);
    if (epoch != generation()) return;
    require(
      before.id == after.id && before.role == after.role,
      'Peran akun berubah.',
    );
    await save(after);
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final o = options;
    final s = current();
    o.extra.putIfAbsent('epoch', generation);
    if (s == null ||
        o.extra['epoch'] != generation() ||
        o.uri.origin != Uri.parse(dio.options.baseUrl).origin) {
      handler.reject(
        DioException(requestOptions: o, type: DioExceptionType.cancel),
      );
      return;
    }
    o.headers['Authorization'] = 'Bearer ${s.access}';
    o.headers.putIfAbsent('X-Request-ID', () => const Uuid().v4());
    handler.next(o);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final o = err.requestOptions, code = err.response?.statusCode;
    final epoch = o.extra['epoch'];
    bool live() => epoch == generation() && current() != null;
    if (!live()) {
      handler.next(err);
      return;
    }
    try {
      if (code == 403 || (code == 401 && o.extra['renewed'] == true)) {
        await expire();
        handler.next(err);
        return;
      }
      if (code == 401) {
        o.extra['renewed'] = true;
        final s = current()!;
        if (o.headers['Authorization'] == 'Bearer ${s.access}') {
          if (_generation != epoch) {
            _generation = epoch;
            _refresh = null;
          }
          final flight = _refresh ??= _renew(s, epoch);
          try {
            await flight;
          } catch (e) {
            if (live()) await expire();
            handler.next(err);
            return;
          } finally {
            if (identical(_refresh, flight)) _refresh = null;
          }
        }
      } else {
        final n = o.extra['attempt'] as int? ?? 0;
        final transient =
            [502, 503, 504, 408].contains(code) ||
            [
              DioExceptionType.connectionTimeout,
              DioExceptionType.connectionError,
              DioExceptionType.receiveTimeout,
            ].contains(err.type);
        if (o.method != 'GET' || n >= 2 || !transient) {
          handler.next(err);
          return;
        }
        o.extra['attempt'] = n + 1;
        await Future<void>.delayed(Duration(milliseconds: 300 * (1 << n)));
      }
      if (!live()) {
        handler.next(err);
        return;
      }
      final body = o.data;
      if (body is FormData) o.data = body.clone();
      final retry = await dio.fetch<dynamic>(o);
      handler.resolve(retry);
    } on DioException catch (e) {
      handler.next(e);
    } catch (_) {
      handler.next(err);
    }
  }
}
