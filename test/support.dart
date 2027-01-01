import 'dart:typed_data';

import 'package:rhris/shared/data/repository.dart';

const demoPassword = 'DemoRhris!26';
const demoHR = 'hrd@rhris.test';
const demoEmployee = 'EMP001';

class MemoryVault {
  final Map<String, Uint8List> files = {};
  Future<Uint8List?> get(String name) async => files[name];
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
