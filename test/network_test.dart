import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rhris/core/network/security.dart';
import 'package:rhris/shared/models/models.dart';

class Transport implements HttpClientAdapter {
  Transport(this.respond);
  final int Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{}',
    respond(options),
    headers: {
      'content-type': ['application/json'],
    },
  );
  @override
  void close({bool force = false}) {}
}

void main() {
  const old = Session(id: '1', role: 'employee', access: 'old', refresh: 'r');
  const renewed = Session(
    id: '1',
    role: 'employee',
    access: 'new',
    refresh: 'n',
  );
  late Session? current;
  late Dio dio;
  int exchanges = 0, expired = 0;
  setUp(() {
    exchanges = expired = 0;
    current = old;
    dio = Dio(options('https://example.test/v1/'));
    dio.interceptors.add(
      SecurityInterceptor(
        dio,
        () => current,
        (s) async {
          exchanges++;
          await Future<void>.delayed(const Duration(milliseconds: 15));
          return renewed;
        },
        (s) async {
          current = s;
        },
        () async {
          expired++;
          current = null;
        },
        () => expired,
      ),
    );
  });
  test(
    'concurrent 401 responses share one refresh and keep request IDs',
    () async {
      final ids = <String>{};
      dio.httpClientAdapter = Transport((r) {
        ids.add(r.headers['X-Request-ID']);
        return r.headers['Authorization'] == 'Bearer new' ? 200 : 401;
      });
      final results = await Future.wait(
        List.generate(6, (_) => dio.get('workspace')),
      );
      expect(results.length, 6);
      expect(exchanges, 1);
      expect(expired, 0);
      expect(ids.length, 6);
    },
  );
  test('403 clears session', () async {
    dio.httpClientAdapter = Transport((_) => 403);
    await expectLater(dio.get('payroll'), throwsA(isA<DioException>()));
    expect(expired, 1);
    expect(current, isNull);
  });
  test(
    'no retry on transient mutation or bearer forwarded to another origin',
    () async {
      int calls = 0;
      dio.httpClientAdapter = Transport((_) {
        calls++;
        return 503;
      });
      await expectLater(
        dio.post('attendance/in'),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        dio.get('https://other.test/'),
        throwsA(isA<DioException>()),
      );
      expect(calls, 1);
    },
  );
  test('GET limited to two retries', () async {
    int calls = 0;
    dio.httpClientAdapter = Transport((_) {
      calls++;
      return 503;
    });
    await expectLater(dio.get('workspace'), throwsA(isA<DioException>()));
    expect(calls, 3);
  });
}
