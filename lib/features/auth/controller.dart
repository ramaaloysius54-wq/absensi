import 'dart:convert';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/config.dart';
import '../../core/security/storage.dart';
import '../../core/security/validation.dart';
import '../../shared/data/api_repository.dart';
import '../../shared/data/repository.dart';

import '../../shared/models/models.dart';

final appProvider = ChangeNotifierProvider<AppController>((ref) {
  const store = SecureStore();
  return AppController(store, null)..restore();
});

String explain(Object error) {
  if (error is Problem) return error.message;
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Json &&
        data['message'] is String &&
        (data['message'] as String).length <= 200) {
      return data['message'];
    }
    return switch (error.response?.statusCode) {
      401 => 'Sesi berakhir atau kredensial salah.',
      403 => 'Akses ditolak. Silakan masuk kembali.',
      409 => 'Data berubah. Muat ulang sebelum melanjutkan.',
      422 => 'Periksa data yang dimasukkan.',
      429 => 'Terlalu banyak permintaan. Coba lagi nanti.',
      _ => 'Tidak dapat menghubungi server. Periksa koneksi.',
    };
  }
  return 'Proses belum berhasil. Coba lagi.';
}

class AppController extends ChangeNotifier {
  AppController(this.storage, Repository? dataSource)
    : _repo = dataSource,
      supplied = dataSource != null;
  final Storage storage;
  final bool supplied;
  Repository? _repo;
  Repository get repo =>
      _repo ?? (throw const Problem('Atur alamat server HTTPS.'));
  String server = apiBase;
  static const serverKey = 'rhris.server.v2';
  String get key => 'rhris.session.v2.$server';
  bool get configurable => !supplied && apiBase.isEmpty;
  Future<void> configure(String value) async {
    if (supplied) return;
    var root = (apiBase.isEmpty ? value : apiBase).trim().replaceFirst(
      RegExp(r'/+$'),
      '',
    );
    final uri = Uri.tryParse(root);
    require(
      uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          (uri.path.isEmpty || uri.path == '/v1') &&
          uri.userInfo.isEmpty &&
          !uri.hasQuery &&
          !uri.hasFragment,
      'Masukkan alamat HTTPS dari pengelola RHRIS.',
    );
    if (uri!.path.isEmpty) root += '/v1';
    if (server == root && _repo != null) return;
    require(session == null, 'Keluar sebelum mengganti server.');
    final next = ApiRepository(root, () => session, _save, expire, () => epoch);
    if (configurable) await storage.write(serverKey, root);
    server = root;
    _repo = next;
  }

  Session? session;
  PendingHrd? pendingHrd;
  Workspace? _data;
  Workspace get data => _data!;
  bool get ready => session != null && _data != null;
  bool get hr => session?.hrd == true;
  Employee get me => data.people[session!.id]!;
  bool loading = true, busy = false, _reading = false;
  int epoch = 0;
  int _loadVersion = 0;
  String? message;
  Future<void> _save(Session s) async {
    final request = epoch;
    await storage.write(key, jsonEncode(s.toJson()));
    if (request == epoch) {
      session = s;
    } else if (session == null) {
      await storage.write(key, null);
    }
  }

  Future<void> restore() async {
    try {
      if (!supplied) {
        final url = configurable ? await storage.read(serverKey) : apiBase;
        if (url == null || url.isEmpty) return;
        await configure(url);
      }
      final raw = await storage.read(key);
      if (raw != null) {
        session = Session.fromJson(jsonDecode(raw));
        await _fetch();
      }
    } catch (e) {
      await expire();
      message = explain(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> login(
    String username,
    String password, {
    String url = apiBase,
    Json? registration,
  }) async {
    if (busy) return;
    busy = true;
    pendingHrd = null;
    message = null;
    notifyListeners();
    try {
      final u = clean(username);
      require(
        (nikOk(u) || emailOk(u)) && password.isNotEmpty,
        'Periksa email/NIK dan password.',
      );
      if (registration != null) {
        require(
          emailOk(u) &&
              nikOk(registration['nik']) &&
              registration['name'].length >= 2,
          'Lengkapi nama, email dan NIK.',
        );
        require(
          password.length >= 10 && password.length <= 128,
          'Gunakan password 10–128 karakter.',
        );
      }
      await configure(url);
      epoch++;
      await _save(
        registration == null
            ? await repo.login(u, password)
            : await repo.register({
                'nik': registration['nik'],
                'name': registration['name'],
                'email': u,
                'password': password,
              }),
      );
      await _fetch();
    } on PendingHrd catch (pending) {
      pendingHrd = pending;
    } catch (e) {
      if (session != null) await expire();
      message = explain(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _fetch() async {
    final g = epoch;
    final s = session!;
    final loadVersion = ++_loadVersion;
    final response = await repo.load(s);
    if (g != epoch || loadVersion != _loadVersion) return;
    require(
      s.hrd || response.people[s.id]?.active == true,
      'Akun nonaktif atau data belum lengkap.',
    );
    _data = response;
  }

  Future<void> reload() async {
    if (!ready || busy || _reading) return;
    _reading = true;
    try {
      await _fetch();
      message = null;
    } catch (e) {
      message = explain(e);
    } finally {
      _reading = false;
      notifyListeners();
    }
  }

  Future<void> run(String action, Json values, [Evidence? file]) async {
    require(!busy && ready, 'Tunggu proses yang sedang berjalan.');
    final g = epoch;
    busy = true;
    notifyListeners();
    try {
      await repo.execute(session!, action, values, file);
      if (g == epoch) {
        try {
          await _fetch();
          message = null;
        } catch (_) {
          message = 'Tersimpan. Tarik layar untuk memuat ulang.';
        }
      }
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> expire() async {
    epoch++;
    session = null;
    _data = null;
    if (repo case final ApiRepository api) {
      api.clear();
    }
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    message = 'Silakan masuk kembali.';
    try {
      await storage.write(key, null);
      if (storage is SecureStore) await clearSharedSlips();
    } finally {
      notifyListeners();
    }
  }

  Future<void> logout() async {
    final old = session;
    await expire();
    message = null;
    notifyListeners();
    if (old != null) {
      try {
        await repo.logout(old);
      } catch (_) {
        if (session == null) {
          message =
              'Sudah keluar dari perangkat. Pencabutan sesi server belum terkonfirmasi.';
          notifyListeners();
        }
      }
    }
  }
}
