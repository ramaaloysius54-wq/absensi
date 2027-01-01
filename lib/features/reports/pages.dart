import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../shared/widgets/ui.dart';
import '../../core/security/validation.dart';

const metrics = <String, String>{
  'attended': 'Hadir',
  'lateCount': 'Terlambat',
  'lateMinutes': 'Menit terlambat',
  'sick': 'Sakit disetujui',
  'absent': 'Alpha',
  'earlyMinutes': 'Menit pulang cepat',
  'overtimeMinutes': 'Menit lembur',
  'open': 'Belum check-out',
};
const criteria = {
  'target': 'Pencapaian target',
  'quality': 'Kualitas kerja',
  'team': 'Kerja sama',
};
const weights = {'target': 40, 'quality': 35, 'team': 25};

String reportCsv(List<Json> rows, Map<String, Json> grades) {
  String cell(Object? value) {
    var text = (value ?? '').toString().replaceAll(RegExp(r'[\r\n\t]'), ' ');
    if (RegExp(r'^[\s]*[=+\-@]').hasMatch(text)) text = "'$text";
    return '"${text.replaceAll('"', '""')}"';
  }

  final lines = [
    [
      'Periode',
      'NIK',
      'Nama',
      'Departemen',
      ...metrics.values,
      ...criteria.values,
      'Nilai KPI',
    ],
    for (final row in rows)
      [
        row['period'],
        row['nik'],
        row['name'],
        row['department'],
        for (final m in metrics.keys) row[m],
        for (final c in [...criteria.keys, 'score'])
          grades[row['employee']]?[c],
      ],
  ];
  return '\ufeff${lines.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
}

class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key, this.kpi = false});
  final bool kpi;
  @override
  ConsumerState<ReportPage> createState() => _ReportState();
}

class _ReportState extends ConsumerState<ReportPage> {
  late DateTime month = DateTime.utc(wib().year, wib().month);
  String get key => period(month);
  List<Json> rows = [];
  Map<String, Json> grades = {};
  int version = 0, limit = 20;
  bool loading = true;
  String? error;
  String search = '';
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    fetch();
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  Future<void> fetch([int step = 0]) async {
    final v = ++version;
    setState(() {
      month = DateTime.utc(month.year, month.month + step);
      loading = true;
      error = null;
      limit = 20;
    });
    try {
      final app = ref.read(appProvider);
      final gen = app.epoch;
      final result = await app.repo.report(key);
      if (!mounted || v != version || gen != app.epoch || !app.ready) return;
      bool visible(Json r) => app.hr || r['employee'] == app.session?.id;
      rows = List<Json>.from(result['rows']).where(visible).toList();
      grades = {
        for (final g in List<Json>.from(result['kpis']).where(visible))
          g['employee'] as String: g,
      };
    } catch (e) {
      if (mounted && v == version) error = explain(e);
    } finally {
      if (mounted && v == version) setState(() => loading = false);
    }
  }

  Future<void> download(List<Json> items) async {
    final bytes = Uint8List.fromList(utf8.encode(reportCsv(items, grades)));
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan rekap',
      fileName: 'RHRIS-Rekap-$key.csv',
      bytes: bytes,
    );
    if (mounted && path != null) toast(context, 'Rekap CSV tersimpan.');
  }

  Future<void> grade(Json row) async {
    final id = row['employee'] as String;
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => GradeForm(row, grades[id], key),
    );
    if (done == true && mounted) await fetch();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final items = rows
        .where(
          (r) => [
            'name',
            'nik',
            'department',
          ].any((k) => r[k].toString().toLowerCase().contains(search)),
        )
        .toList();
    final assessed = items
        .map((r) => grades[r['employee']])
        .whereType<Json>()
        .toList();
    final avg = assessed.isEmpty
        ? '—'
        : (assessed.fold<int>(0, (v, g) => v + (g['score'] as int)) /
                  assessed.length)
              .toStringAsFixed(a.hr ? 1 : 0);
    int sum(String m) => items.fold(0, (v, r) => v + (r[m] as int));
    return PageViewBody(
      widget.kpi ? 'Penilaian KPI' : 'Rekap absensi',
      [
        Panel(
          Row(
            children: [
              IconButton(
                tooltip: 'Bulan sebelumnya',
                onPressed: key == '2000-01' ? null : () => fetch(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  dateLabel(day(month), 'MMMM yyyy'),
                  textAlign: TextAlign.center,
                  style: tileTitle,
                ),
              ),
              IconButton(
                tooltip: 'Bulan berikutnya',
                onPressed: key.compareTo(period(wib())) >= 0
                    ? null
                    : () => fetch(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          pad: 4,
        ),
        gap,
        if (a.hr) ...[
          TextField(
            onChanged: (s) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 300), () {
                if (mounted) {
                  setState(() {
                    search = clean(s).toLowerCase();
                    limit = 20;
                  });
                }
              });
            },
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Nama, NIK, atau departemen',
            ),
          ),
          gap,
        ],
        if (loading)
          const Loading()
        else if (error != null) ...[
          Empty(error!),
          TextButton(onPressed: () => fetch(), child: const Text('Coba lagi')),
        ] else if (items.isEmpty)
          const Empty('Tidak ada karyawan pada periode ini.')
        else ...[
          if (widget.kpi)
            Panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.hr ? 'Rata-rata tim' : 'Nilai saya', style: tileTitle),
                  const SizedBox(height: 5),
                  Text('$avg / 100', style: heading),
                  const SizedBox(height: 7),
                  Text(
                    a.hr
                        ? '${assessed.length} dari ${items.length} karyawan sudah dinilai.'
                        : 'Dinilai oleh HRD setiap bulan.',
                    style: subtle,
                  ),
                ],
              ),
              color: const Color(0xffFFECCF),
            )
          else if (a.hr)
            Panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${items.length} karyawan', style: tileTitle),
                  const SizedBox(height: 5),
                  Text('${sum('attended')} hari hadir', style: heading),
                  const SizedBox(height: 8),
                  Text(
                    "${sum('lateCount')} terlambat  ·  ${sum('sick')} sakit  ·  ${sum('absent')} alpha",
                    style: subtle,
                  ),
                ],
              ),
              color: mint,
            ),
          gap,
          for (final r in items.take(limit))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(r['name'], style: titleStyle),
                    Text("${r['nik']}  ·  ${r['department']}", style: subtle),
                    const Divider(),
                    if (!widget.kpi) ...[
                      for (final m in metrics.entries)
                        Detail(m.value, '${r[m.key]}'),
                    ] else ...[
                      if (grades[r['employee']] case final Json g) ...[
                        Detail(
                          'Nilai KPI',
                          "${g['score']} / 100",
                          strong: true,
                        ),
                        for (final c in criteria.entries)
                          Detail(
                            '${c.value} (${weights[c.key]}%)',
                            '${g[c.key]}',
                          ),
                        gap,
                        Text("Catatan ${g['reviewer']}", style: tileTitle),
                        Text(
                          g['note'].toString().isEmpty
                              ? 'Tidak ada catatan.'
                              : g['note'],
                          style: subtle,
                        ),
                      ] else
                        const Text('Belum ada penilaian.', style: subtle),
                      if (a.hr &&
                          a.data.people[r['employee']]?.active == true) ...[
                        gap,
                        FilledButton.icon(
                          onPressed: () => grade(r),
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(
                            grades.containsKey(r['employee'])
                                ? 'Ubah penilaian'
                                : 'Beri penilaian',
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          if (items.length > limit)
            TextButton(
              onPressed: () => setState(() => limit += 20),
              child: const Text('Tampilkan lebih banyak'),
            ),
        ],
      ],
      onRefresh: () => fetch(),
      actions: [
        if (!loading && error == null && items.isNotEmpty)
          IconButton(
            tooltip: 'Unduh rekap CSV',
            onPressed: () => commit(context, () => download(items)),
            icon: const Icon(Icons.download_outlined),
          ),
      ],
    );
  }
}

class GradeForm extends ConsumerStatefulWidget {
  const GradeForm(this.row, this.current, this.month, {super.key});
  final Json row;
  final Json? current;
  final String month;
  @override
  ConsumerState<GradeForm> createState() => _GradeFormState();
}

class _GradeFormState extends ConsumerState<GradeForm> {
  late final fields = {
    for (final key in [...criteria.keys, 'note'])
      key: TextEditingController(text: widget.current?[key]?.toString() ?? ''),
  };
  String? issue;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save(AppController a) async {
    try {
      final values = <String, int>{};
      for (final k in criteria.keys) {
        final v = int.tryParse(fields[k]!.text.trim()) ?? -1;
        require(v >= 0 && v <= 100, 'Setiap nilai harus berupa angka 0–100.');
        values[k] = v;
      }
      await a.run('kpi/save', {
        'period': widget.month,
        'employee': widget.row['employee'],
        ...values,
        'note': clean(fields['note']!.text),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => issue = explain(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        0,
        22,
        MediaQuery.viewInsetsOf(context).bottom + 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.row['name'], style: titleStyle),
          Text(
            "${dateLabel('${widget.month}-01', 'MMMM yyyy')}  ·  Nilai 0–100",
            style: subtle,
          ),
          space,
          for (final c in criteria.entries)
            Field(
              '${c.value} (${weights[c.key]}%)',
              fields[c.key]!,
              numeric: true,
              max: 3,
            ),
          Field('Catatan untuk karyawan', fields['note']!, lines: 3, max: 1600),
          if (issue != null) ...[Text(issue!, style: tileTitle), gap],
          FilledButton(
            onPressed: a.busy ? null : () => save(a),
            child: const Text('Simpan dan tampilkan ke karyawan'),
          ),
        ],
      ),
    );
  }
}
