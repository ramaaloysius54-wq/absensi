import 'dart:typed_data';
import '../models/models.dart';

class PendingHrd implements Exception {
  const PendingHrd(this.id, {required this.first});
  final String id;
  final bool first;
}

class Evidence {
  const Evidence(this.bytes, this.pdf);
  final Uint8List bytes;
  final bool pdf;
}

abstract interface class Repository {
  Future<Session> register(Json input);
  Future<List<Json>> hrdRequests();
  Future<void> reviewHrd(String id, bool approve);
  Future<Json> report(String month);
  Future<Session> login(String username, String password);
  Future<Workspace> load(Session session);
  Future<void> execute(
    Session session,
    String action,
    Json input,
    Evidence? file,
  );
  Future<Evidence> evidence(Session session, String key);
  Future<void> logout(Session session);
}

abstract interface class Storage {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}
