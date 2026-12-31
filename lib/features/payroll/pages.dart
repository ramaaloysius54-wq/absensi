import 'package:file_picker/file_picker.dart';
import 'package:printing/printing.dart';
import '../../shared/widgets/ui.dart';
import 'calculator.dart';
import 'document.dart';

class PayrollPage extends ConsumerStatefulWidget {
  const PayrollPage({super.key});
  @override
  ConsumerState<PayrollPage> createState() => _PayrollState();
}

class _PayrollState extends ConsumerState<PayrollPage> {
  int month = wib().month, year = wib().year;
  final edits = <String, Json>{};
  String get key => '$year-${two(month)}';
  Future<void> edit(Slip slip) async {
    String bonus = '${slip.bonus}', deduction = '${slip.deduction}';
    final result = await showDialog<Json>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(slip.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: bonus,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Bonus (Rp)'),
                maxLength: 10,
                onChanged: (v) => bonus = v,
              ),
              TextFormField(
                initialValue: deduction,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Potongan lain (Rp)',
                ),
                maxLength: 10,
                onChanged: (v) => deduction = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, {
              'bonus': int.tryParse(bonus) ?? -1,
              'deduction': int.tryParse(deduction) ?? -1,
            }),
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    if (result.values.any((v) => v < 0)) {
      toast(context, 'Isi nominal dengan bilangan bulat positif atau nol.');
      return;
    }
    setState(() => edits[slip.id] = result);
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready || !a.hr) return const SizedBox.shrink();
    final w = a.data;
    final list = ledger(w, key, wib())
        .map(
          (p) => p.issued.isEmpty
              ? Slip.fromJson({...p.toJson(), ...?edits[p.id]})
              : p,
        )
        .toList();
    final issued = list.firstOrNull?.issued.isNotEmpty == true;
    final total = list.fold<int>(0, (v, p) => v + p.net);
    final closed = key.compareTo(period(wib())) < 0;
    return PageViewBody('Payroll otomatis', [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Choose('Bulan', month.toString(), {
              for (var m = 1; m <= 12; m++)
                '$m': dateLabel('2026-${two(m)}-01', 'MMMM'),
            }, (v) => setState(() => month = int.parse(v))),
          ),
          hgap,
          Expanded(
            flex: 2,
            child: Choose('Tahun', year.toString(), {
              for (int y = wib().year; y >= wib().year - 5; y--) '$y': '$y',
            }, (v) => setState(() => year = int.parse(v))),
          ),
        ],
      ),
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flag(
              issued ? 'Terbit' : 'Draf',
              color: const Color(0xff82E9D4),
              dark: true,
            ),
            gap,
            FittedBox(
              child: Text(
                money(total),
                style: heading.copyWith(color: Colors.white),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Total gaji bersih · ${list.length} karyawan',
              style: subtle.copyWith(color: Colors.white70),
            ),
          ],
        ),
        color: ink,
        pad: 20,
      ),
      space,
      if (!periodAvailable(w, key, wib()))
        const Empty('Periode di luar rentang riwayat atau belum dimulai.')
      else if (list.isEmpty)
        const Empty('Belum ada karyawan untuk periode ini.')
      else if (issued)
        const Section('Slip yang diterbitkan')
      else ...[
        const Section('Periksa draf'),
        const Text(
          'Ketuk nama untuk rincian. Koreksi bonus dan potongan disimpan selama halaman ini terbuka.',
          style: subtle,
        ),
        gap,
        if (!closed) ...[
          const Text(
            'Slip dapat diterbitkan setelah bulan ini berakhir.',
            style: TextStyle(color: amber),
          ),
          gap,
        ] else ...[
          FilledButton.icon(
            onPressed: a.busy
                ? null
                : () async {
                    if (!await ask(
                          context,
                          'Terbitkan ${list.length} slip?',
                          'Periode $key akan dikunci. Total gaji bersih ${money(total)}.',
                          'Terbitkan',
                        ) ||
                        !context.mounted) {
                      return;
                    }
                    await commit(context, () {
                      require(
                        list.every((s) => s.net >= 0),
                        'Periksa slip dengan gaji bersih negatif.',
                      );
                      return a.run('payroll/publish', {
                        'period': key,
                        'adjustments': {
                          for (final s in list)
                            s.employee: {
                              'bonus': s.bonus,
                              'deduction': s.deduction,
                            },
                        },
                      });
                    }, success: 'Slip telah diterbitkan.');
                  },
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Finalisasi dan terbitkan'),
          ),
          gap,
        ],
      ],
      for (final s in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            issued
                ? Row(
                    children: [
                      Expanded(child: Text(s.name, style: tileTitle)),
                      Flexible(child: Text(money(s.net), style: tileTitle)),
                      const Icon(Icons.chevron_right),
                    ],
                  )
                : ExpansionTile(
                    key: PageStorageKey(s.id),
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    title: Text(s.name, style: tileTitle),
                    subtitle: Text(
                      money(s.net),
                      style: label.copyWith(color: s.net < 0 ? rose : deep),
                    ),
                    children: [
                      SlipLines(s),
                      gap,
                      OutlinedButton.icon(
                        onPressed: () => edit(s),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Koreksi draf'),
                      ),
                    ],
                  ),
            pad: issued ? 18 : 13,
            onTap: issued ? () => context.push('/slips/${s.id}') : null,
          ),
        ),
    ]);
  }
}

class SlipsPage extends ConsumerWidget {
  const SlipsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final list =
        a.data.slips
            .where(
              (s) =>
                  s.issued.isNotEmpty && (a.hr || s.employee == a.session!.id),
            )
            .toList()
          ..sort((a, b) => b.period.compareTo(a.period));
    return PageViewBody('Slip gaji', [
      if (list.isEmpty) const Empty('Belum ada slip gaji terbit.'),
      for (final p in list)
        Menu(
          Icons.receipt_long_outlined,
          a.hr ? p.name : dateLabel('${p.period}-01', 'MMMM yyyy'),
          '/slips/${p.id}',
          hint: '${a.hr ? '${p.period}  ·  ' : ''}${money(p.net)}',
        ),
    ]);
  }
}

class SlipLines extends StatelessWidget {
  const SlipLines(this.s, {super.key});
  final Slip s;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Detail(
        'Hadir / Sakit / Alpha',
        '${s.attended} / ${s.sick} / ${s.absent} hari',
      ),
      Detail('Terlambat', '${s.lateMinutes} menit'),
      const Divider(),
      Detail('Pendapatan', money(s.gross), strong: true, color: deep),
      for (final e in earnings(s).entries) Detail(e.key, money(e.value)),
      const Divider(),
      Detail('Potongan', money(s.discounts), strong: true, color: rose),
      for (final e in deductions(s).entries) Detail(e.key, money(e.value)),
      const Divider(),
      Detail(
        'Gaji bersih',
        money(s.net),
        strong: true,
        color: s.net >= 0 ? deep : rose,
      ),
    ],
  );
}

class SlipDetail extends ConsumerWidget {
  const SlipDetail({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final s = a.data.slips
        .where(
          (s) =>
              s.id == id &&
              (a.hr || s.employee == a.session!.id) &&
              s.issued.isNotEmpty,
        )
        .firstOrNull;
    if (s == null) {
      return const PageViewBody('Slip gaji', [Empty('Slip tidak ditemukan.')]);
    }
    final safeId = '${s.period}-${s.nik}'.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    final name = 'RHRIS-$safeId.pdf';
    return PageViewBody('Slip gaji', [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Flag('Terbit'),
            gap,
            Text(dateLabel('${s.period}-01', 'MMMM yyyy'), style: heading),
            gap,
            Text(s.name, style: tileTitle),
            Text('${s.nik}  ·  ${s.department}', style: subtle),
            const Divider(),
            SlipLines(s),
          ],
        ),
      ),
      space,
      FilledButton.icon(
        onPressed: () => commit(context, () async {
          final path = await FilePicker.platform.saveFile(
            fileName: name,
            dialogTitle: 'Simpan slip gaji',
            bytes: await salaryPdf(s),
            type: FileType.custom,
            allowedExtensions: ['pdf'],
          );
          if (path != null && context.mounted) toast(context, 'PDF tersimpan.');
        }),
        icon: const Icon(Icons.file_download_outlined),
        label: const Text('Unduh PDF'),
      ),
      gap,
      OutlinedButton.icon(
        onPressed: () => commit(context, () async {
          await Printing.sharePdf(bytes: await salaryPdf(s), filename: name);
        }),
        icon: const Icon(Icons.ios_share_rounded),
        label: const Text('Bagikan slip PDF'),
      ),
    ]);
  }
}
