import 'package:uuid/uuid.dart';
import '../../shared/widgets/ui.dart';
import '../../core/security/validation.dart';
import 'rules.dart';

class ShiftsPage extends ConsumerStatefulWidget {
  const ShiftsPage({super.key});
  @override
  ConsumerState<ShiftsPage> createState() => _ShiftsState();
}

class _ShiftsState extends ConsumerState<ShiftsPage> {
  DateTime cursor = wall(day(wib()));
  String? person;
  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final w = a.data;
    final e = a.hr ? w.people[person] ?? w.active.firstOrNull : a.me;
    final start = cursor.subtract(Duration(days: cursor.weekday - 1));
    return PageViewBody(a.hr ? 'Kelola shift' : 'Jadwal saya', [
      if (a.hr) ...[
        FilledButton.icon(
          onPressed: e == null ? null : () => context.push('/assign'),
          icon: const Icon(Icons.edit_calendar_outlined),
          label: const Text('Atur jadwal karyawan'),
        ),
        gap,
        Section(
          'Master shift',
          link: '+ Shift baru',
          action: () => context.push('/shift/new'),
        ),
        for (final shift in w.shifts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Panel(
              Row(
                children: [
                  const Mark(Icons.schedule),
                  hgap,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${shift.name} · ${shift.hours}',
                          style: tileTitle,
                        ),
                        Text('Toleransi ${shift.grace} menit', style: subtle),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_outlined, color: muted, size: 19),
                ],
              ),
              onTap: () => context.push('/shift/edit/${shift.id}'),
            ),
          ),
        gap,
        if (e != null)
          Choose('Jadwal karyawan', e.id, {
            for (final p in w.active) p.id: p.name,
          }, (v) => setState(() => person = v)),
      ],
      if (e == null)
        const Empty('Belum ada karyawan aktif.')
      else ...[
        Panel(
          Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Pekan sebelumnya',
                    onPressed: () => setState(
                      () => cursor = cursor.subtract(const Duration(days: 7)),
                    ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${dateLabel(day(start), 'd MMM')} – ${dateLabel(day(start.add(const Duration(days: 6))))}',
                      textAlign: TextAlign.center,
                      style: tileTitle,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Pekan berikutnya',
                    onPressed: () => setState(
                      () => cursor = cursor.add(const Duration(days: 7)),
                    ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              for (final d in days(
                day(start),
                day(start.add(const Duration(days: 6))),
              ))
                _row(w, e, d),
            ],
          ),
        ),
        gap,
        const Text(
          'Waktu Indonesia Barat. Tanda (+1) berarti shift berakhir pada hari berikutnya.',
          style: subtle,
        ),
      ],
    ], tab: a.hr ? 2 : 1);
  }

  Widget _row(Workspace w, Employee e, String d) {
    final s = w.shiftFor(e, d),
        today = d == day(wib()),
        active = scheduled(w, e, d);
    return Column(
      children: [
        const Divider(),
        Row(
          children: [
            Container(
              width: 44,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: today ? deep : canvas,
                borderRadius: radius(12),
              ),
              child: Column(
                children: [
                  Text(
                    dateLabel(d, 'EEE'),
                    style: label.copyWith(color: today ? Colors.white : muted),
                  ),
                  Text(
                    d.split('-').last,
                    style: titleStyle.copyWith(
                      color: today ? Colors.white : ink,
                    ),
                  ),
                ],
              ),
            ),
            hgap,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w.onLeave(e.id, d)
                        ? 'Izin sakit'
                        : active
                        ? s.name
                        : 'Libur',
                    style: tileTitle,
                  ),
                  if (active) Text(s.hours, style: subtle),
                ],
              ),
            ),
            if (today) const Flag('Hari ini'),
          ],
        ),
      ],
    );
  }
}

class EditShiftPage extends ConsumerStatefulWidget {
  const EditShiftPage({super.key, this.id});
  final String? id;
  @override
  ConsumerState<EditShiftPage> createState() => _EditShiftState();
}

class _EditShiftState extends ConsumerState<EditShiftPage> {
  final name = TextEditingController(),
      grace = TextEditingController(text: '10');
  int start = 480, end = 960;
  @override
  void initState() {
    super.initState();
    final s = ref.read(appProvider).data.patterns[widget.id];
    if (s != null) {
      start = s.start;
      end = s.end;
      name.text = s.name;
      grace.text = s.grace.toString();
    }
  }

  @override
  void dispose() {
    name.dispose();
    grace.dispose();
    super.dispose();
  }

  Widget picker(bool first) {
    final value = first ? start : end;
    return OutlinedButton(
      onPressed: () async {
        final t = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: value ~/ 60, minute: value % 60),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (t != null && mounted) {
          setState(() {
            final v = t.hour * 60 + t.minute;
            if (first) {
              start = v;
            } else {
              end = v;
            }
          });
        }
      },
      child: Text('${first ? 'Mulai' : 'Selesai'}  ${hm(value)}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    return PageViewBody(widget.id == null ? 'Shift baru' : 'Edit shift', [
      Field('Nama shift', name, max: 50),
      Row(
        children: [
          Expanded(child: picker(true)),
          hgap,
          Expanded(child: picker(false)),
        ],
      ),
      gap,
      Field('Toleransi (menit)', grace, numeric: true, max: 3),
      if (end < start)
        const Text('Shift berakhir pada hari berikutnya.', style: subtle),
      space,
      FilledButton(
        onPressed: a.busy
            ? null
            : () => commit(
                context,
                () {
                  final s = Shift(
                    id: widget.id ?? const Uuid().v4(),
                    name: clean(name.text),
                    start: start,
                    end: end,
                    grace: int.tryParse(grace.text) ?? -1,
                  )..validate();
                  return a.run('shifts/save', s.toJson());
                },
                pop: true,
                success: 'Shift tersimpan.',
              ),
        child: const Text('Simpan shift'),
      ),
    ]);
  }
}

class AssignPage extends ConsumerStatefulWidget {
  const AssignPage({super.key});
  @override
  ConsumerState<AssignPage> createState() => _AssignState();
}

class _AssignState extends ConsumerState<AssignPage> {
  String? person, shift;
  String from = day(wib()), type = 'day';
  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final w = a.data;
    final e = w.people[person] ?? w.active.firstOrNull;
    if (e == null) {
      return const PageViewBody('Atur jadwal', [
        Empty('Tidak ada karyawan aktif.'),
      ]);
    }
    final sid = shift ?? e.shift;
    final first = type == 'month' ? '${from.substring(0, 7)}-01' : from;
    final last = type == 'week'
        ? day(wall(from).add(const Duration(days: 6)))
        : type == 'month'
        ? lastDay(from.substring(0, 7))
        : from;
    return PageViewBody('Atur jadwal', [
      Choose(
        'Karyawan',
        e.id,
        {for (final p in w.active) p.id: '${p.name} · ${p.nik}'},
        (v) => setState(() {
          person = v;
          shift = null;
        }),
      ),
      Choose('Shift', sid, {
        for (final s in w.shifts) s.id: '${s.name} · ${s.hours}',
      }, (v) => setState(() => shift = v)),
      Choose('Rentang', type, const {
        'day': 'Harian',
        'week': 'Mingguan (7 hari)',
        'month': 'Bulanan (1 bulan kalender)',
      }, (v) => setState(() => type = v)),
      DateField('Tanggal acuan', from, (v) => setState(() => from = v)),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${dateLabel(first)} – ${dateLabel(last)}', style: tileTitle),
            gap,
            const Text(
              'Semua tanggal termasuk akhir pekan akan menjadi hari kerja. Jadwal pada rentang ini akan diganti.',
              style: subtle,
            ),
          ],
        ),
      ),
      space,
      FilledButton(
        onPressed: a.busy
            ? null
            : () => commit(
                context,
                () {
                  validateRoster(w, e, first, last, w.patterns[sid]!);
                  return a.run('shifts/assign', {
                    'employee': e.id,
                    'shift': sid,
                    'start': first,
                    'end': last,
                  });
                },
                pop: true,
                success: 'Jadwal diperbarui.',
              ),
        child: const Text('Tetapkan shift'),
      ),
    ]);
  }
}
