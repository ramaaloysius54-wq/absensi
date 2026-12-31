import '../../core/security/validation.dart';
import '../../shared/widgets/ui.dart';
import '../../shared/widgets/media.dart';
import '../../shared/data/repository.dart';

const states = {
  'pending': 'Menunggu',
  'approved': 'Disetujui',
  'rejected': 'Ditolak',
};

class LeaveTile extends ConsumerWidget {
  const LeaveTile(this.leave, {super.key});
  final Sick leave;
  Future<void> review(
    BuildContext context,
    AppController a,
    bool approve,
  ) async {
    String note = '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(approve ? 'Setujui izin?' : 'Tolak izin?'),
        content: TextField(
          maxLines: 3,
          maxLength: 400,
          decoration: InputDecoration(
            labelText: approve ? 'Catatan HRD (opsional)' : 'Alasan penolakan',
          ),
          onChanged: (v) => note = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(approve ? 'Setujui' : 'Tolak'),
          ),
        ],
      ),
    );
    if (yes == true && context.mounted) {
      await commit(context, () {
        require(
          approve || clean(note).isNotEmpty,
          'Alasan penolakan wajib diisi.',
        );
        return a.run('sick/review', {
          'id': leave.id,
          'approve': approve,
          'note': clean(note),
        });
      }, success: 'Keputusan izin tersimpan.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider), l = leave;
    if (!a.ready) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    a.hr ? a.data.who(l.employee) : 'Izin sakit',
                    style: tileTitle,
                  ),
                ),
                Flag(
                  states[l.state]!,
                  color: l.state == 'pending'
                      ? amber
                      : l.state == 'rejected'
                      ? rose
                      : deep,
                ),
              ],
            ),
            Text(
              l.start == l.end
                  ? dateLabel(l.start)
                  : '${dateLabel(l.start)} – ${dateLabel(l.end)}',
              style: subtle,
            ),
            gap,
            Text(l.reason),
            if (l.note.isNotEmpty) ...[
              const Divider(),
              Text('Catatan HRD · ${l.note}', style: subtle),
            ],
            if (l.file.isNotEmpty) EvidenceLink(l.file),
            if (a.hr && l.state == 'pending') ...[
              gap,
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: a.busy
                          ? null
                          : () => review(context, a, false),
                      child: const Text('Tolak'),
                    ),
                  ),
                  hgap,
                  Expanded(
                    child: FilledButton(
                      onPressed: a.busy ? null : () => review(context, a, true),
                      child: const Text('Setujui'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class LeavePage extends ConsumerStatefulWidget {
  const LeavePage({super.key});
  @override
  ConsumerState<LeavePage> createState() => _LeaveState();
}

class _LeaveState extends ConsumerState<LeavePage> {
  String state = '';
  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final requests =
        a.data.sick.where((l) => state.isEmpty || l.state == state).toList()
          ..sort((a, b) => b.created.compareTo(a.created));
    return PageViewBody(a.hr ? 'Review izin sakit' : 'Izin sakit', [
      if (!a.hr) ...[
        FilledButton.icon(
          onPressed: () => context.push('/sick/new'),
          icon: const Icon(Icons.add),
          label: const Text('Ajukan izin sakit'),
        ),
        space,
      ],
      Choose('Status', state, const {
        '': 'Semua status',
        ...states,
      }, (v) => setState(() => state = v)),
      if (requests.isEmpty)
        const Empty('Tidak ada pengajuan untuk status ini.'),
      for (final l in requests) LeaveTile(l),
    ]);
  }
}

class RequestPage extends ConsumerStatefulWidget {
  const RequestPage({super.key});
  @override
  ConsumerState<RequestPage> createState() => _RequestState();
}

class _RequestState extends ConsumerState<RequestPage> {
  String from = day(wib()), to = day(wib());
  final reason = TextEditingController();
  Evidence? file;
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    return PageViewBody('Ajukan izin sakit', [
      DateField(
        'Mulai',
        from,
        (v) => setState(() {
          from = v;
          if (to.compareTo(v) < 0) to = v;
        }),
      ),
      DateField('Selesai', to, (v) => setState(() => to = v)),
      Field('Keterangan atau keluhan', reason, lines: 4, max: 1000),
      Attachment((v) => file = v),
      gap,
      const Text(
        'Unggah surat dokter, resep, atau foto yang relevan. Batasi informasi medis pada yang diperlukan HRD.',
        style: subtle,
      ),
      space,
      FilledButton(
        onPressed: a.busy
            ? null
            : () => commit(
                context,
                () {
                  require(
                    wall(to).difference(wall(from)).inDays >= 0 &&
                        wall(to).difference(wall(from)).inDays < 31,
                    'Pilih 1–31 hari.',
                  );
                  require(
                    clean(reason.text).length >= 5 && file != null,
                    'Isi keterangan dan pilih bukti.',
                  );
                  return a.run('sick/request', {
                    'start': from,
                    'end': to,
                    'reason': clean(reason.text),
                  }, file);
                },
                pop: true,
                success: 'Izin sakit dikirim ke HRD.',
              ),
        child: const Text('Kirim pengajuan'),
      ),
    ]);
  }
}
