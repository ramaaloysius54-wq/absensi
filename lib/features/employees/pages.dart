import 'dart:async';
import 'package:uuid/uuid.dart';
import '../../shared/widgets/ui.dart';
import '../../core/security/validation.dart';

class EmployeesPage extends ConsumerStatefulWidget {
  const EmployeesPage({super.key});
  @override
  ConsumerState<EmployeesPage> createState() => _EmployeesState();
}

class _EmployeesState extends ConsumerState<EmployeesPage> {
  String search = '', dept = '', shift = '', active = '';
  Timer? debounce;
  int limit = 25;
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final w = a.data;
    final departments = w.employees.map((p) => p.department).toSet();
    final items =
        w.employees
            .where(
              (p) =>
                  ('${p.name} ${p.email} ${p.nik}').toLowerCase().contains(
                    search,
                  ) &&
                  (dept.isEmpty || p.department == dept) &&
                  (shift.isEmpty || p.shift == shift) &&
                  (active.isEmpty || active == p.active.toString()),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return PageViewBody('Karyawan', [
      FilledButton.icon(
        onPressed: () => context.push('/employees/new'),
        icon: const Icon(Icons.person_add_alt_rounded),
        label: const Text('Tambah karyawan'),
      ),
      gap,
      TextField(
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search_rounded),
          hintText: 'Nama, NIK, atau email',
        ),
        onChanged: (v) {
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 320), () {
            if (mounted) {
              setState(() {
                search = v.trim().toLowerCase();
                limit = 25;
              });
            }
          });
        },
      ),
      gap,
      Choose('Departemen', dept, {
        '': 'Semua departemen',
        for (final d in departments) d: d,
      }, (v) => setState(() => dept = v)),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Choose('Shift awal', shift, {
              '': 'Semua',
              for (final s in w.shifts) s.id: s.name,
            }, (v) => setState(() => shift = v)),
          ),
          hgap,
          Expanded(
            child: Choose('Status', active, const {
              '': 'Semua',
              'true': 'Aktif',
              'false': 'Nonaktif',
            }, (v) => setState(() => active = v)),
          ),
        ],
      ),
      Section('${items.length} karyawan'),
      if (items.isEmpty) const Empty('Tidak ada karyawan yang cocok.'),
      for (final e in items.take(limit))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: e.active ? mint : canvas,
                  foregroundColor: deep,
                  child: Text(
                    e.name.characters.first.toUpperCase(),
                    style: tileTitle,
                  ),
                ),
                hgap,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.name, style: tileTitle),
                      Text('${e.nik} · ${e.department}', style: subtle),
                      Text(
                        '${e.title} · ${w.patterns[e.shift]?.name}',
                        style: subtle,
                      ),
                    ],
                  ),
                ),
                if (!e.active) const Flag('Nonaktif', color: rose),
                const Icon(Icons.chevron_right, color: muted),
              ],
            ),
            onTap: () => context.push('/employees/${e.id}'),
          ),
        ),
      if (limit < items.length)
        OutlinedButton(
          onPressed: () => setState(() => limit += 25),
          child: const Text('Muat lagi'),
        ),
    ], tab: 1);
  }
}

const identity = {
  'name': 'Nama lengkap',
  'nik': 'NIK',
  'email': 'Email',
  'phone': 'Nomor HP',
  'department': 'Departemen',
  'title': 'Jabatan',
};
const components = {
  'salary': 'Gaji pokok',
  'allowance': 'Tunjangan tetap',
  'overtimeRate': 'Tarif lembur per jam',
  'lateFine': 'Potongan per keterlambatan',
  'absentFine': 'Potongan per hari alpha',
  'bpjs': 'Potongan BPJS per bulan',
  'tax': 'Pajak per bulan',
};

class EmployeeForm extends ConsumerStatefulWidget {
  const EmployeeForm({super.key, this.id});
  final String? id;
  @override
  ConsumerState<EmployeeForm> createState() => _EmployeeFormState();
}

class _EmployeeFormState extends ConsumerState<EmployeeForm> {
  final fields = <String, TextEditingController>{},
      password = TextEditingController();
  late String shift, joined, id;
  bool enabled = true, initial = true;
  @override
  void initState() {
    super.initState();
    final data = ref.read(appProvider).data, e = data.people[widget.id];
    final json = e?.toJson();
    shift = e?.shift ?? data.shifts.first.id;
    id = e?.id ?? const Uuid().v4();
    joined = e?.joined ?? day(wib());
    initial = enabled = e?.active ?? true;
    for (final key in [...identity.keys, ...components.keys]) {
      fields[key] = TextEditingController(
        text:
            json?[key]?.toString() ?? (components.containsKey(key) ? '0' : ''),
      );
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    password.dispose();
    super.dispose();
  }

  Future<void> save(AppController a) async {
    final p = Employee.fromJson({
      'id': id,
      for (final k in identity.keys) k: clean(fields[k]!.text),
      for (final k in components.keys)
        k: int.tryParse(fields[k]!.text.trim()) ?? -1,
      'shift': shift,
      'joined': joined,
      'active': enabled,
    });
    validateEmployee(p, password.text, create: widget.id == null);
    if (initial && !enabled) {
      final ok = await ask(
        context,
        'Nonaktifkan akun?',
        '${p.name} tidak akan bisa masuk lagi. Riwayat tetap tersimpan.',
        'Nonaktifkan',
      );
      if (!ok || !mounted) return;
    }
    await a.run('employees/save', {
      'employee': p.toJson(),
      if (password.text.isNotEmpty) 'password': password.text,
    });
    if (mounted) {
      toast(context, 'Profil karyawan tersimpan.');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    return PageViewBody(
      widget.id == null ? 'Tambah karyawan' : 'Edit karyawan',
      [
        const Section('Data diri'),
        for (final k in identity.keys)
          Field(
            identity[k]!,
            fields[k]!,
            keyboard: k == 'email'
                ? TextInputType.emailAddress
                : k == 'phone'
                ? TextInputType.phone
                : null,
          ),
        Field(
          widget.id == null
              ? 'Password awal (min. 10 karakter)'
              : 'Password baru (opsional)',
          password,
          secret: true,
          max: 128,
        ),
        Choose('Shift default', shift, {
          for (final s in a.data.shifts) s.id: s.name,
        }, (v) => setState(() => shift = v)),
        DateField('Tanggal masuk', joined, (v) => setState(() => joined = v)),
        if (widget.id != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: enabled,
            title: const Text('Akun aktif'),
            onChanged: (v) => setState(() => enabled = v),
          ),
        gap,
        const Section('Penggajian · Rupiah'),
        for (final k in components.keys)
          Field(components[k]!, fields[k]!, numeric: true, max: 11),
        FilledButton(
          onPressed: a.busy ? null : () => commit(context, () => save(a)),
          child: const Text('Simpan karyawan'),
        ),
      ],
    );
  }
}
