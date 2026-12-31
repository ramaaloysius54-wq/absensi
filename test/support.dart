import 'dart:typed_data';
import 'package:rhris/core/security/storage.dart';
import 'package:rhris/shared/data/repository.dart';

class MemoryVault implements Vault {
  final Map<String, Uint8List> files = {};
  @override
  Future<Uint8List?> get(String name) async => files[name];
  @override
  Future<void> put(String name, Uint8List bytes) async {
    files[name] = bytes;
  }
}

class Preferences implements Storage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
