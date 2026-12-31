import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import '../../shared/data/repository.dart';
import '../../shared/models/models.dart';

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

abstract interface class Vault {
  Future<Uint8List?> get(String name);
  Future<void> put(String name, Uint8List bytes);
}

/// The offline demo database survives logout. No employee attachments in preferences.
class DeviceVault implements Vault {
  DeviceVault(this.storage);
  final Storage storage;
  final cipher = AesGcm.with256bits();
  Future<SecretKey> _key() async {
    final raw = await storage.read('demo.aes.v1');
    if (raw != null) return SecretKey(base64Decode(raw));
    final key = await cipher.newSecretKey();
    await storage.write('demo.aes.v1', base64Encode(await key.extractBytes()));
    return key;
  }

  Future<File> _file(String name) async {
    require(RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(name), 'Berkas tidak valid.');
    final root = await getApplicationSupportDirectory();
    return File('${root.path}/offline-$name.enc');
  }

  @override
  Future<Uint8List?> get(String name) async {
    final file = await _file(name);
    if (!await file.exists()) return null;
    final box = SecretBox.fromConcatenation(
      await file.readAsBytes(),
      nonceLength: 12,
      macLength: 16,
    );
    return Uint8List.fromList(
      await cipher.decrypt(
        box,
        secretKey: await _key(),
        aad: utf8.encode(name),
      ),
    );
  }

  @override
  Future<void> put(String name, Uint8List bytes) async {
    final file = await _file(name);
    final box = await cipher.encrypt(
      bytes,
      secretKey: await _key(),
      aad: utf8.encode(name),
    );
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(box.concatenation(), flush: true);
    await temp.rename(file.path);
  }
}
