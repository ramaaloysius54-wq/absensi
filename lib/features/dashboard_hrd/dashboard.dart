import 'dart:async';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import '../../shared/widgets/ui.dart';
import '../payroll/calculator.dart';
import '../shift/rules.dart';
import '../sick_leave/pages.dart';

class HrdDashboard extends ConsumerStatefulWidget {
  const HrdDashboard({super.key});
  @override
  ConsumerState<HrdDashboard> createState() => _HrdState();
}

class _HrdState extends ConsumerState<HrdDashboard>
    with WidgetsBindingObserver {
  Timer? timer;
  String scale = 'Harian', group = 'Departemen';
  int? selected;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true) {
        ref.read(appProvider).reload();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true) {
      ref.read(appProvider).reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready || !a.hr) return const SizedBox.shrink();
    final w = a.data, now = wib(), today = day(wib());
    final staff = w.active.toList();
    final planned = staff.where((e) => scheduled(w, e, today)).toList();
    final present = staff
        .map((e) => w.punch(e.id, today))
        .whereType<Attendance>()
        .toList();
    final late = present.where((p) => p.late > 0).length;
    final sick = planned.where((e) => w.onLeave(e.id, today)).length;
    final absent = planned
        .where(
          (e) =>
              !w.onLeave(e.id, today) &&
              w.punch(e.id, today) == null &&
              !w.shiftFor(e, today).finishes(today).isAfter(now),
        )
        .length;
    final shifts = planned.map((e) => w.shiftFor(e, today).id).toSet().length;
    final pending = w.sick.where((l) => l.state == 'pending').toList()
      ..sort((a, b) => b.created.compareTo(a.created));
    final activities = w.attendance.toList()
      ..sort(
        (a, b) =>
            (b.open ? b.inAt : b.outAt).compareTo(a.open ? a.inAt : a.outAt),
      );
    final counts = [present.length - late, late, sick, absent];
    final sum = counts.reduce((a, b) => a + b);
    const keys = ['Tepat waktu', 'Terlambat', 'Sakit', 'Alpha'];
    const hues = [
      teal,
      Color(0xffF2AC43),
      Color(0xff5175CC),
      Color(0xffD86871),
    ];
    final cost = <String, int>{};
    for (final s in ledger(w, period(now), now)) {
      final k = group == 'Departemen' ? s.department : s.shift;
      cost[k] = (cost[k] ?? 0) + s.gross;
    }
    final groups = cost.keys.toList()
      ..sort((a, b) => cost[b]!.compareTo(cost[a]!));
    final stats = [
      ('Karyawan', staff.length, ink),
      ('Terlambat', late, amber),
      ('Sakit', sick, blue),
      ('Shift aktif', shifts, deep),
    ];
    final trend = trendData(w, now, scale);
    return PageViewBody('Beranda', [
      Text(
        w.name.isEmpty ? 'Ringkasan HRD' : 'Halo, ${w.name.split(' ').first}',
        style: heading,
      ),
      const SizedBox(height: 4),
      Text('HRD   /   ${dateLabel(today, 'EEEE, d MMMM yyyy')}', style: subtle),
      const SizedBox(height: 18),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Hadir hari ini', style: tileTitle),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(
                          TextSpan(
                            text: '${present.length}',
                            style: heading.copyWith(fontSize: 44),
                            children: [
                              TextSpan(
                                text: '   /   ${planned.length} terjadwal',
                                style: label,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 68,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CircularProgressIndicator(
                          value: planned.isEmpty
                              ? 0
                              : (present.length / planned.length).clamp(0, 1),
                          strokeWidth: 7,
                          strokeCap: StrokeCap.round,
                          color: teal,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      FittedBox(
                        child: Text(
                          '${planned.isEmpty ? 0 : (present.length * 100 / planned.length).round()}%',
                          style: titleStyle.copyWith(fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(color: Color(0x29082421), height: 30),
            LayoutBuilder(
              builder: (context, b) {
                final n =
                    b.maxWidth < 275 ||
                        MediaQuery.textScalerOf(context).scale(12) > 14
                    ? 2
                    : 4;
                return Wrap(
                  runSpacing: 10,
                  children: [
                    for (final (k, v, _) in stats)
                      SizedBox(
                        width: b.maxWidth / n,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$v',
                              style: titleStyle.copyWith(fontSize: 22),
                            ),
                            Text(
                              k,
                              style: label.copyWith(
                                fontSize: 11,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
        pad: 20,
        color: mint,
        onTap: () => context.push('/history'),
      ),
      gap,
      InsightLinks(a),
      space,
      const Section('Kelola tim'),
      const QuickLinks([
        (Icons.person_add_alt, 'Tambah staf', '/employees/new'),
        (Icons.calendar_month_outlined, 'Atur shift', '/shift'),
        (Icons.campaign_outlined, 'Buat info', '/announcements/new'),
        (Icons.account_balance_wallet_outlined, 'Payroll', '/payroll'),
      ]),
      if (w.office.radius <= 0) ...[
        gap,
        const Menu(Icons.location_on_outlined, 'Atur lokasi kantor', '/office'),
      ],
      space,
      Section(
        'Izin menunggu (${pending.length})',
        action: () => context.push('/sick'),
      ),
      if (pending.isEmpty)
        const Empty('Semua pengajuan telah ditinjau.')
      else
        for (final l in pending.take(2)) LeaveTile(l),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Section('Tren kehadiran'),
            _switch(
              ['Harian', 'Mingguan', 'Bulanan'],
              scale,
              (v) => setState(() => scale = v),
            ),
            gap,
            Text(
              scale == 'Harian'
                  ? 'Jumlah karyawan hadir'
                  : 'Jumlah hari hadir seluruh karyawan',
              style: subtle,
            ),
            gap,
            _bars(trend, showRp: false),
          ],
        ),
      ),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Section('Komposisi hari ini'),
            if (sum == 0)
              const Text('Belum ada status yang tercatat.', style: subtle)
            else
              LayoutBuilder(
                builder: (c, b) {
                  final chart = SizedBox(
                    width: 128,
                    height: 138,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          '${selected == null ? sum : counts[selected!]}',
                          style: heading,
                        ),
                        PieChart(
                          PieChartData(
                            centerSpaceRadius: 38,
                            sectionsSpace: 3,
                            startDegreeOffset: -90,
                            pieTouchData: PieTouchData(
                              touchCallback: (event, response) {
                                if (event is FlTapUpEvent) {
                                  final index =
                                      response
                                          ?.touchedSection
                                          ?.touchedSectionIndex ??
                                      -1;
                                  setState(
                                    () => selected =
                                        index < 0 || index == selected
                                        ? null
                                        : index,
                                  );
                                }
                              },
                            ),
                            sections: [
                              for (int i = 0; i < 4; i++)
                                PieChartSectionData(
                                  value: counts[i].toDouble(),
                                  showTitle: false,
                                  color: hues[i],
                                  radius: selected == i ? 25 : 18,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                  final legend = Column(
                    children: [
                      for (int i = 0; i < 4; i++)
                        InkWell(
                          onTap: () => setState(
                            () => selected = selected == i ? null : i,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 5,
                                  backgroundColor: hues[i],
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    keys[i],
                                    style: selected == i ? tileTitle : subtle,
                                  ),
                                ),
                                Text('${counts[i]}', style: tileTitle),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                  if (b.maxWidth < 290) {
                    return Column(children: [chart, legend]);
                  }
                  return Row(
                    children: [
                      chart,
                      hgap,
                      Expanded(child: legend),
                    ],
                  );
                },
              ),
            gap,
            Text(
              '${math.max(0, planned.length - sum)} belum check-in. Alpha dihitung setelah shift berakhir.',
              style: subtle,
            ),
          ],
        ),
      ),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Section('Beban payroll'),
            _switch(
              ['Departemen', 'Shift'],
              group,
              (v) => setState(() => group = v),
            ),
            gap,
            Text(
              'Estimasi bruto · ${dateLabel(today, 'MMMM yyyy')}',
              style: subtle,
            ),
            gap,
            if (groups.isEmpty)
              const Text('Belum ada komponen gaji.')
            else
              _bars([
                for (int i = 0; i < groups.length; i++)
                  ('${i + 1}', cost[groups[i]]!),
              ], showRp: true),
            for (int i = 0; i < groups.length; i++)
              Detail('${i + 1}. ${groups[i]}', money(cost[groups[i]]!)),
          ],
        ),
      ),
      space,
      Section('Aktivitas presensi', action: () => context.push('/history')),
      if (activities.isEmpty)
        const Empty('Belum ada aktivitas.')
      else
        Panel(
          Column(
            children: [
              for (final r in activities.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Mark(
                        r.open ? Icons.login_rounded : Icons.logout_rounded,
                        color: r.open ? deep : blue,
                        size: 38,
                      ),
                      hgap,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(w.who(r.employee), style: tileTitle),
                            Text(
                              '${r.open ? 'Check-in' : 'Check-out'} · ${r.name}',
                              style: subtle,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            clock(r.open ? r.inAt : r.outAt),
                            style: tileTitle,
                          ),
                          Text(dateLabel(r.date, 'd MMM'), style: label),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ], tab: 0);
  }

  Widget _switch(
    List<String> items,
    String current,
    ValueChanged<String> change,
  ) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: canvas, borderRadius: radius(12)),
    child: Row(
      children: [
        for (final x in items)
          Expanded(
            child: Material(
              color: x == current ? mint : canvas,
              borderRadius: radius(10),
              child: InkWell(
                borderRadius: radius(10),
                onTap: () => change(x),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    x,
                    textAlign: TextAlign.center,
                    style: label.copyWith(color: ink, fontSize: 11),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
  Widget _bars(List<(String, int)> series, {required bool showRp}) {
    final peak = series.fold<int>(1, (m, s) => math.max(m, s.$2));
    const hide = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return LayoutBuilder(
      builder: (c, b) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(b.maxWidth, series.length * 39.0),
          height: 178,
          child: BarChart(
            BarChartData(
              maxY: peak * 1.22,
              minY: 0,
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: peak / 3,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: line, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles: hide,
                rightTitles: hide,
                topTitles: hide,
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 29,
                    interval: 1,
                    getTitlesWidget: (v, m) => Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text(
                        series[v.toInt()].$1,
                        style: label.copyWith(fontSize: 10),
                      ),
                    ),
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => mint,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItem: (g, i, r, k) => BarTooltipItem(
                    showRp ? money(series[i].$2) : '${series[i].$2} hadir',
                    const TextStyle(color: ink, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              barGroups: [
                for (int i = 0; i < series.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: series[i].$2.toDouble(),
                        color: i == series.length - 1 || showRp
                            ? deep
                            : const Color(0xff7DCCC1),
                        width: 20,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

List<(String, int)> trendData(Workspace w, DateTime now, String scale) {
  final base = wall(day(now));
  return [
    for (
      int i = scale == 'Harian'
          ? 6
          : scale == 'Mingguan'
          ? 3
          : 2;
      i >= 0;
      i--
    )
      (() {
        final start = switch (scale) {
          'Harian' => base.subtract(Duration(days: i)),
          'Mingguan' => base.subtract(Duration(days: base.weekday - 1 + i * 7)),
          _ => DateTime.utc(now.year, now.month - i),
        };
        final next = scale == 'Bulanan'
            ? DateTime.utc(start.year, start.month + 1)
            : start.add(Duration(days: scale == 'Harian' ? 1 : 7));
        final first = day(start), last = day(next);
        final count = w.attendance
            .where(
              (r) => r.date.compareTo(first) >= 0 && r.date.compareTo(last) < 0,
            )
            .length;
        return (
          dateLabel(
            first,
            scale == 'Harian'
                ? 'EEE'
                : scale == 'Mingguan'
                ? 'd/M'
                : 'MMM',
          ),
          count,
        );
      })(),
  ];
}
