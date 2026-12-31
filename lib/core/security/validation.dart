import '../../shared/models/models.dart';

String clean(String text) =>
    text.replaceAll(RegExp(r'[\x00-\x09\x0b-\x1f\x7f]'), '').trim();
bool emailOk(String text) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text);
bool nikOk(String text) => RegExp(r'^[A-Za-z0-9_-]{3,32}$').hasMatch(text);
void validateEmployee(Employee e, String password, {required bool create}) {
  require(
    e.name.length >= 2 && e.department.isNotEmpty && e.title.isNotEmpty,
    'Lengkapi data karyawan.',
  );
  require(nikOk(e.nik) && emailOk(e.email), 'Periksa NIK dan email.');
  require(
    RegExp(r'^\+?\d{8,16}$').hasMatch(e.phone),
    'Nomor HP harus 8–16 digit.',
  );
  require(
    !create && password.isEmpty ||
        password.length >= 10 && password.length <= 128,
    'Password awal minimal 10 karakter.',
  );
  for (final v in e.toJson().values.whereType<int>()) {
    require(v >= 0 && v <= 10000000000, 'Nominal di luar batas.');
  }
}
