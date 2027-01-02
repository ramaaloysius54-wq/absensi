import 'dart:convert';
import 'dart:io';
import 'package:dio/io.dart';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/config.dart';
import '../../core/network/security.dart';
import '../models/models.dart';
import 'repository.dart';

class ApiRepository implements Repository {
  ApiRepository(
    String root,
    Session? Function() current,
    Future<void> Function(Session) save,
    Future<void> Function() expire,
    int Function() generation,
  ) : raw = Dio(options(root)),
      dio = Dio(options(root)) {
    // Trust the dedicated VPS CA only for the endpoint bound into this build.
    const anchor = String.fromEnvironment('RHRIS_TRUST');
    if (anchor.isNotEmpty) {
      require(
        Uri.parse(root).origin == Uri.parse(apiBase).origin,
        'Server tidak sesuai dengan APK.',
      );
      final tls = SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificatesBytes(base64Decode(anchor));
      for (final client in [raw, dio]) {
        client.httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => HttpClient(context: tls),
        );
      }
    }
    raw.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          r.headers['X-Request-ID'] = const Uuid().v4();
          h.next(r);
        },
      ),
    );
    dio.interceptors.add(
      SecurityInterceptor(
        dio,
        current,
        (previous) => _auth('refresh', {'refresh': previous.refresh}),
        save,
        expire,
        generation,
      ),
    );
  }
  final Dio raw, dio;
  Workspace? _cached;
  String? _etag;
  Session? _owner;
  int _readVersion = 0;
  Future<Session> _auth(String action, Json input) async {
    final res = await raw.post<Json>('auth/$action', data: input);
    if (res.statusCode == 202 && res.data?['status'] == 'pending') {
      throw PendingHrd(
        res.data!['id'] as String,
        first: res.data!['first'] == true,
      );
    }
    final s = Session.fromJson(res.data!);
    require(
      ['hrd', 'employee'].contains(s.role) &&
          s.access.isNotEmpty &&
          s.refresh.isNotEmpty,
      'Respons sesi tidak valid.',
    );
    return s;
  }

  @override
  Future<Session> register(Json input) => _auth('register-hrd', input);
  @override
  Future<List<Json>> hrdRequests() async {
    final res = await dio.get<Json>('hrd/requests');
    return (res.data!['items'] as List).cast<Json>();
  }

  @override
  Future<void> reviewHrd(String id, bool approve) async {
    await dio.post<void>(
      'hrd/requests/review',
      data: {'id': id, 'approve': approve},
    );
  }

  @override
  Future<Json> report(String month) async =>
      (await dio.get<Json>('reports', queryParameters: {'month': month})).data!;
  @override
  Future<Session> login(String username, String password) =>
      _auth('login', {'username': username, 'password': password});
  @override
  Future<void> logout(Session session) async {
    clear();
    await raw
        .post<void>(
          'auth/logout',
          data: {'refresh': session.refresh},
          options: Options(
            headers: {'Authorization': 'Bearer ${session.access}'},
          ),
        )
        .timeout(const Duration(seconds: 5));
  }

  void clear() {
    _cached = null;
    _etag = null;
    _owner = null;
  }

  @override
  Future<Workspace> load(Session s) async {
    if (_owner?.id != s.id || _owner?.role != s.role) clear();
    _owner = s;
    final readVersion = ++_readVersion;
    final r = await dio.get<Json>(
      'workspace',
      options: Options(
        headers: {if (_etag != null) 'If-None-Match': _etag},
        validateStatus: (c) => c == 200 || c == 304,
      ),
    );
    if (!identical(s, _owner)) throw const Problem('Sesi berubah.');
    if (r.statusCode == 304 && _cached != null) return _cached!;
    final value = Workspace.fromJson(r.data!);
    if (readVersion != _readVersion) return value;
    _cached = value;
    _etag = r.headers.value('etag');
    return value;
  }

  @override
  Future<void> execute(
    Session session,
    String action,
    Json input,
    Evidence? file,
  ) async {
    const allowed = {
      'employees/save',
      'shifts/save',
      'shifts/assign',
      'attendance/in',
      'attendance/out',
      'sick/request',
      'sick/review',
      'announcements/create',
      'announcements/read',
      'payroll/publish',
      'office/save',
      'kpi/save',
    };
    require(allowed.contains(action), 'Operasi tidak dikenal.');
    if (file != null) {
      require(
        file.bytes.length <= (file.pdf ? maxPdf : maxImage),
        'Berkas terlalu besar.',
      );
    }
    final body = file == null
        ? input
        : FormData.fromMap({
            'payload': jsonEncode(input),
            'file': MultipartFile.fromBytes(
              file.bytes,
              filename: file.pdf ? 'document.pdf' : 'photo.jpg',
              contentType: DioMediaType.parse(
                file.pdf ? 'application/pdf' : 'image/jpeg',
              ),
            ),
          });
    await dio.post<dynamic>(
      action,
      data: body,
      options: Options(headers: {'Idempotency-Key': const Uuid().v4()}),
    );
    _etag = null;
  }

  @override
  Future<Evidence> evidence(Session session, String key) async {
    require(
      RegExp(r'^[a-zA-Z0-9_-]+(?:\.(?:pdf|jpg))?$').hasMatch(key),
      'Lampiran tidak valid.',
    );
    final res = await dio.get<ResponseBody>(
      'files/$key',
      options: Options(responseType: ResponseType.stream),
    );
    final pdf =
        res.headers.value('content-type')?.startsWith('application/pdf') ==
        true;
    final data = BytesBuilder(copy: false);
    await for (final part in res.data!.stream) {
      require(
        data.length + part.length <= (pdf ? maxPdf : maxImage),
        'Berkas terlalu besar.',
      );
      data.add(part);
    }
    return Evidence(data.takeBytes(), pdf);
  }
}
