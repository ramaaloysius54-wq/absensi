import '../../shared/widgets/ui.dart';
import '../../shared/widgets/media.dart';
import '../../shared/data/repository.dart';
import '../../core/security/validation.dart';

List<Notice> news(AppController a) {
  final items = a.data.notices.toList()
    ..sort((a, b) => b.created.compareTo(a.created));
  return items;
}

class NewsTile extends ConsumerWidget {
  const NewsTile(this.notice, {super.key});
  final Notice notice;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    final n = notice, unread = !notice.readers.contains(a.session?.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        Row(
          children: [
            Mark(
              Icons.campaign_outlined,
              color: n.category == 'Penting' ? amber : deep,
            ),
            hgap,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    style: tileTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${n.category}  ·  ${dateLabel(n.start, 'd MMM')}',
                    style: subtle,
                  ),
                ],
              ),
            ),
            if (unread) const CircleAvatar(radius: 4, backgroundColor: teal),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, color: muted, size: 18),
          ],
        ),
        onTap: () => context.push('/announcements/${n.id}'),
      ),
    );
  }
}

class NewsPage extends ConsumerWidget {
  const NewsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    return PageViewBody('Pengumuman', [
      if (a.hr) ...[
        FilledButton.icon(
          onPressed: () => context.push('/announcements/new'),
          icon: const Icon(Icons.add),
          label: const Text('Buat pengumuman'),
        ),
        space,
      ],
      if (a.data.notices.isEmpty) const Empty('Belum ada pengumuman.'),
      for (final n in news(a)) NewsTile(n),
    ]);
  }
}

class NewsDetail extends ConsumerStatefulWidget {
  const NewsDetail({required this.id, super.key});
  final String id;
  @override
  ConsumerState<NewsDetail> createState() => _NewsDetailState();
}

class _NewsDetailState extends ConsumerState<NewsDetail> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final a = ref.read(appProvider);
      if (a.ready &&
          a.data.notices.any(
            (n) => n.id == widget.id && !n.readers.contains(a.session!.id),
          )) {
        commit(context, () => a.run('announcements/read', {'id': widget.id}));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final n = a.data.notices.where((n) => n.id == widget.id).firstOrNull;
    return PageViewBody('Pengumuman', [
      if (n == null)
        const Empty('Pengumuman tidak tersedia.')
      else
        Panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flag(n.category),
              gap,
              Text(n.title, style: heading),
              gap,
              Text(
                '${dateLabel(n.start)} – ${dateLabel(n.end)}',
                style: subtle,
              ),
              const Divider(),
              SelectableText(
                n.body,
                style: const TextStyle(height: 1.65, fontSize: 15),
              ),
              gap,
              EvidenceLink(n.file, text: 'Buka lampiran'),
            ],
          ),
          pad: 22,
        ),
    ]);
  }
}

class AddNewsPage extends ConsumerStatefulWidget {
  const AddNewsPage({super.key});
  @override
  ConsumerState<AddNewsPage> createState() => _AddNewsState();
}

class _AddNewsState extends ConsumerState<AddNewsPage> {
  final title = TextEditingController(), body = TextEditingController();
  String category = 'Info',
      from = day(wib()),
      to = day(wib().add(const Duration(days: 14)));
  Evidence? file;
  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    return PageViewBody('Buat pengumuman', [
      Field('Judul', title),
      Choose('Kategori', category, const {
        'Info': 'Info',
        'Penting': 'Penting',
        'Shift/Operasional': 'Shift/Operasional',
      }, (v) => setState(() => category = v)),
      Field('Isi pengumuman', body, lines: 6, max: 4000),
      DateField('Berlaku mulai', from, (v) => setState(() => from = v)),
      DateField('Berlaku sampai', to, (v) => setState(() => to = v)),
      Attachment((v) => file = v, optional: true),
      space,
      FilledButton(
        onPressed: a.busy
            ? null
            : () => commit(
                context,
                () {
                  require(
                    clean(title.text).isNotEmpty &&
                        clean(body.text).isNotEmpty &&
                        from.compareTo(to) <= 0,
                    'Lengkapi judul, isi, dan tanggal berlaku.',
                  );
                  return a.run('announcements/create', {
                    'title': clean(title.text),
                    'category': category,
                    'body': clean(body.text),
                    'start': from,
                    'end': to,
                  }, file);
                },
                pop: true,
                success: 'Pengumuman tersimpan.',
              ),
        child: const Text('Terbitkan pengumuman'),
      ),
    ]);
  }
}
