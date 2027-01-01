import 'package:geolocator/geolocator.dart';
import '../../shared/widgets/ui.dart';
import '../../shared/widgets/media.dart';
import '../../shared/data/repository.dart';
import '../shift/rules.dart';

class PunchPage extends ConsumerStatefulWidget {
  const PunchPage({super.key});
  @override
  ConsumerState<PunchPage> createState() => _PunchState();
}

class _PunchState extends ConsumerState<PunchPage> {
  Evidence? photo;
  Position? position;
  bool locating = false;
  String? issue;
  Future<void> locate() async {
    setState(() {
      locating = true;
      position = null;
      issue = null;
    });
    try {
      require(
        await Geolocator.isLocationServiceEnabled(),
        'Nyalakan layanan lokasi.',
      );
      var auth = await Geolocator.checkPermission();
      if (auth == LocationPermission.denied) {
        auth = await Geolocator.requestPermission();
      }
      require(
        auth == LocationPermission.always ||
            auth == LocationPermission.whileInUse,
        'Izinkan lokasi presisi melalui pengaturan.',
      );
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      require(!p.isMocked, 'Lokasi tiruan terdeteksi.');
      require(
        p.accuracy <= 50,
        'Akurasi rendah. Coba kembali di ruang terbuka.',
      );
      position = p;
    } catch (e) {
      issue = e is Problem
          ? e.message
          : 'Posisi belum ditemukan. Periksa izin dan GPS.';
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready || a.hr) return const SizedBox.shrink();
    final e = a.me, w = a.data, o = w.office, now = wib();
    final date = activeDay(w, e, now), p = position;
    final shift = w.shiftFor(e, date), record = w.punch(e.id, date);
    final out = record?.open == true;
    final label = out ? 'Check-out' : 'Check-in';
    if (o.radius <= 0) {
      return PageViewBody(label, const [
        Empty('Lokasi kantor belum diatur. Hubungi HRD.'),
      ]);
    }
    final meters = p == null ? null : distance(o, p.latitude, p.longitude);
    final inside = meters != null && meters <= o.radius;
    return PageViewBody(label, [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${shift.name} · ${shift.hours}', style: titleStyle),
            Text(
              '${dateLabel(date, 'EEEE, d MMMM yyyy')} · WIB',
              style: subtle,
            ),
            const Divider(),
            Row(
              children: [
                Mark(Icons.near_me_outlined, color: inside ? deep : muted),
                hgap,
                Expanded(
                  child: Text(
                    meters == null
                        ? 'Radius kantor ${o.radius.round()} m'
                        : '${meters.round()} m dari kantor · ${inside ? 'Di dalam' : 'Di luar'} radius',
                    style: tileTitle,
                  ),
                ),
              ],
            ),
            gap,
            if (issue != null) ...[
              Text(issue!, style: tileTitle),
              TextButton(
                onPressed: Geolocator.openAppSettings,
                child: const Text('Pengaturan aplikasi'),
              ),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: locating ? null : locate,
                icon: const Icon(Icons.my_location),
                label: Text(locating ? 'Mencari posisi…' : 'Periksa GPS'),
              ),
            ),
          ],
        ),
      ),
      gap,
      Attachment((file) => setState(() => photo = file), selfie: true),
      space,
      FilledButton(
        onPressed: !inside || photo == null || a.busy || record != null && !out
            ? null
            : () => commit(
                context,
                () {
                  require(
                    DateTime.now().difference(p!.timestamp).inSeconds.abs() <=
                        60,
                    'Posisi kedaluwarsa. Periksa GPS lagi.',
                  );
                  return a.run(out ? 'attendance/out' : 'attendance/in', {
                    'latitude': p.latitude,
                    'longitude': p.longitude,
                    'accuracy': p.accuracy,
                    'shift': shift.id,
                  }, photo);
                },
                success: '$label berhasil dicatat.',
                pop: true,
              ),
        child: Text('Konfirmasi $label'),
      ),
      gap,
      const Text(
        'Waktu kehadiran dicatat oleh server.',
        style: subtle,
        textAlign: TextAlign.center,
      ),
    ]);
  }
}

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});
  @override
  ConsumerState<HistoryPage> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<HistoryPage> {
  String date = '', shift = '', status = '';
  int limit = 25;
  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final w = a.data;
    final rows =
        w.attendance
            .where(
              (r) =>
                  (date.isEmpty || r.date == date) &&
                  (shift.isEmpty || r.shift == shift) &&
                  switch (status) {
                    'late' => r.late > 0,
                    'early' => r.early > 0,
                    'extra' => r.overtime > 0,
                    'normal' => r.late == 0,
                    'open' => r.open,
                    _ => true,
                  },
            )
            .toList()
          ..sort((a, b) => b.inAt.compareTo(a.inAt));
    return PageViewBody('Riwayat presensi', [
      DateField(
        'Tanggal kerja',
        date,
        (v) => setState(() => date = v),
        clear: () => setState(() => date = ''),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Choose('Shift', shift, {
              '': 'Semua',
              for (final s in w.shifts) s.id: s.name,
            }, (v) => setState(() => shift = v)),
          ),
          hgap,
          Expanded(
            child: Choose('Status', status, const {
              '': 'Semua',
              'normal': 'Tepat waktu',
              'late': 'Terlambat',
              'early': 'Pulang cepat',
              'extra': 'Lembur',
              'open': 'Belum keluar',
            }, (v) => setState(() => status = v)),
          ),
        ],
      ),
      Section('${rows.length} presensi'),
      if (rows.isEmpty) const Empty('Tidak ada presensi untuk filter ini.'),
      for (final r in rows.take(limit))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a.hr) Text(w.who(r.employee), style: tileTitle),
                Text(
                  '${dateLabel(r.date, 'EEE, d MMM yyyy')}  ·  ${r.name}',
                  style: subtle,
                ),
                const SizedBox(height: 6),
                Text(
                  '${clock(r.inAt)}  →  ${clock(r.outAt)} WIB',
                  style: titleStyle,
                ),
                const SizedBox(height: 6),
                Text(
                  attendanceLabel(r),
                  style: label.copyWith(
                    color: r.early + r.late > 0 ? amber : deep,
                  ),
                ),
                if (r.inFile.isNotEmpty || r.outFile.isNotEmpty)
                  Wrap(
                    children: [
                      EvidenceLink(r.inFile, text: 'Foto masuk'),
                      EvidenceLink(r.outFile, text: 'Foto keluar'),
                    ],
                  ),
              ],
            ),
          ),
        ),
      if (rows.length > limit)
        OutlinedButton(
          onPressed: () => setState(() => limit += 25),
          child: const Text('Muat lagi'),
        ),
    ], tab: a.hr ? null : 2);
  }
}
