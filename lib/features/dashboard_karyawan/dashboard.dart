import 'dart:async';
import 'dart:math' as math;
import '../../shared/widgets/ui.dart';
import '../announcements/pages.dart';
import '../shift/rules.dart';
import '../payroll/calculator.dart';

class EmployeeDashboard extends ConsumerStatefulWidget {
  const EmployeeDashboard({super.key});
  @override
  ConsumerState<EmployeeDashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<EmployeeDashboard> {
  late final Timer ticker;
  final time = ValueNotifier<DateTime>(wib());
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = wib(), prev = time.value;
      time.value = next;
      if (prev.minute != next.minute && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker.cancel();
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready || a.hr) return const SizedBox.shrink();
    final w = a.data, e = a.me, now = time.value;
    final date = activeDay(w, e, now),
        greeting = now.hour < 11
            ? 'pagi'
            : now.hour < 15
            ? 'siang'
            : now.hour < 18
            ? 'sore'
            : 'malam';
    final record = w.punch(e.id, date),
        off = w.onLeave(e.id, date),
        work = scheduled(w, e, date);
    final shift = w.shiftFor(e, date),
        summary = calculate(w, e, period(now), now);
    final status = off
        ? 'Izin sakit'
        : record == null
        ? work
              ? 'Belum check-in'
              : 'Hari libur'
        : record.open
        ? 'Sudah check-in'
        : 'Sudah check-out';
    final posts = news(a);
    return PageViewBody('Beranda', [
      Text('Selamat $greeting, ${e.name.split(' ').first}', style: heading),
      const SizedBox(height: 6),
      Text('${e.title}  ·  ${e.department}', style: subtle),
      const SizedBox(height: 20),
      Panel(
        Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            const Positioned(
              top: -58,
              right: -55,
              child: CustomPaint(size: Size(214, 214), painter: _Dial()),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Flag(
                      status,
                      color: const Color(0xff81E5D5),
                      dark: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    dateLabel(day(now), 'EEEE, d MMMM yyyy'),
                    style: label.copyWith(color: const Color(0xffC2CDD9)),
                  ),
                  ValueListenableBuilder<DateTime>(
                    valueListenable: time,
                    builder: (context, d, _) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          text: '${hm(minutes(d))}:${two(d.second)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 41,
                            color: Colors.white,
                            letterSpacing: -1.7,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          children: [
                            TextSpan(
                              text: '  WIB',
                              style: label.copyWith(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    work
                        ? 'Shift ${shift.name}  ·  ${shift.hours}'
                        : 'Tidak ada shift hari ini',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  if (record != null)
                    Text(
                      'Masuk ${clock(record.inAt)}  ·  Keluar ${clock(record.outAt)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xff82E9D4),
                      foregroundColor: ink,
                    ),
                    onPressed: () => context.push(
                      off
                          ? '/sick'
                          : work && (record == null || record.open)
                          ? '/punch'
                          : '/history',
                    ),
                    icon: Icon(
                      off
                          ? Icons.health_and_safety_outlined
                          : record == null
                          ? Icons.fingerprint
                          : record.open
                          ? Icons.logout
                          : Icons.check_circle_outline,
                    ),
                    label: Text(
                      off
                          ? 'Lihat izin sakit'
                          : !work
                          ? 'Lihat riwayat'
                          : record == null
                          ? 'Check-in'
                          : record.open
                          ? 'Check-out'
                          : 'Lihat riwayat',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        pad: 0,
        color: ink,
      ),
      space,
      const QuickLinks([
        (Icons.add_box_outlined, 'Izin sakit', '/sick/new'),
        (Icons.receipt_long_outlined, 'Slip gaji', '/slips'),
        (Icons.calendar_today_outlined, 'Jadwal', '/shift'),
        (Icons.history_rounded, 'Riwayat', '/history'),
      ]),
      space,
      Section('Ringkasan ${dateLabel(day(now), 'MMMM')}'),
      Panel(
        LayoutBuilder(
          builder: (c, b) {
            final cols =
                b.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(12) > 14
                ? 2
                : 4;
            return Wrap(
              runSpacing: 14,
              children: [
                for (final (name, v, color) in [
                  ('Hadir', '${summary.attended}', deep),
                  ('Terlambat', '${summary.lateCount}', amber),
                  ('Sakit', '${summary.sick}', blue),
                  ('Lembur', durationLabel(summary.overtimeMinutes), ink),
                ])
                  SizedBox(
                    width: b.maxWidth / cols,
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            v,
                            style: titleStyle.copyWith(
                              color: color,
                              fontSize: 21,
                            ),
                          ),
                        ),
                        Text(name, style: label.copyWith(fontSize: 11)),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      space,
      Section('Pengumuman', action: () => context.push('/announcements')),
      if (posts.isEmpty)
        const Empty('Belum ada pengumuman.')
      else
        for (final n in posts.take(3)) NewsTile(n),
    ], tab: 0);
  }
}

class _Dial extends CustomPainter {
  const _Dial();
  @override
  void paint(Canvas c, Size size) {
    final center = size.center(Offset.zero);
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi / 30;
      final v = Offset(math.cos(angle), math.sin(angle));
      c.drawLine(
        center + v * (i % 5 == 0 ? 67 : 79),
        center + v * 86,
        Paint()
          ..strokeWidth = i % 5 == 0 ? 2 : 1
          ..color = const Color(0x487CDFD0),
      );
    }
    c.drawCircle(
      center,
      59,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0x237CDFD0),
    );
  }

  @override
  bool shouldRepaint(covariant _Dial oldDelegate) => false;
}
