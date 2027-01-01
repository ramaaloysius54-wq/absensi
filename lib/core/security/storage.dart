import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import '../../shared/data/repository.dart';

/// Remove only temporary copies made by the Android PDF sharing plugin.
Future<void> clearSharedSlips() async {
  try {
    final dir = Directory('${(await getTemporaryDirectory()).path}/share');
    if (!await dir.exists()) return;
    await for (final item in dir.list(followLinks: false)) {
      if (item is File &&
          RegExp(
            r'^RHRIS-[A-Za-z0-9_-]+[.]pdf$',
          ).hasMatch(item.uri.pathSegments.last)) {
        await item.delete();
      }
    }
  } on FileSystemException {
    // The platform can remove a cache entry before we reach it.
  }
}

class SecureStore implements Storage {
  const SecureStore();
  static const _secure = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _secure.read(key: key);
  @override
  Future<void> write(String key, String? value) => value == null
      ? _secure.delete(key: key)
      : _secure.write(key: key, value: value);
}
