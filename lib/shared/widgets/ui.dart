import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/theme/theme.dart';
import '../../core/utils/time.dart';
import '../../features/auth/controller.dart';
export 'package:flutter/material.dart';
export 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:go_router/go_router.dart';
export '../../core/theme/theme.dart';
export '../../core/utils/time.dart';
export '../../core/constants/config.dart';
export '../../features/auth/controller.dart';
export '../models/models.dart';

const gap = SizedBox(height: 14),
    space = SizedBox(height: 24),
    hgap = SizedBox(width: 12);
void toast(BuildContext c, String message) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));
Future<bool> commit(
  BuildContext c,
  Future<void> Function() action, {
  String? success,
  bool pop = false,
}) async {
  try {
    await action();
    if (c.mounted) {
      if (success != null) toast(c, success);
      if (pop && c.canPop()) c.pop();
    }
    return true;
  } catch (e) {
    if (c.mounted) toast(c, explain(e));
    return false;
  }
}

Future<bool> ask(BuildContext c, String title, String text, String yes) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

class Brand extends StatelessWidget {
  const Brand({super.key, this.large = false});
  final bool large;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/images/logo_foreground.png',
        width: large ? 64 : 44,
        height: large ? 64 : 44,
        cacheWidth: 192,
      ),
      Text(
        'RHRIS',
        style: TextStyle(
          fontSize: large ? 24 : 19,
          letterSpacing: -.65,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
    ],
  );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
    baseColor: line,
    highlightColor: Colors.white,
    child: Column(
      children: [
        for (final size in [110.0, 76.0, 50.0])
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Container(
              height: size,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: radius(),
              ),
            ),
          ),
      ],
    ),
  );
}

class PageViewBody extends ConsumerWidget {
  const PageViewBody(
    this.title,
    this.items, {
    super.key,
    this.tab,
    this.actions = const [],
    this.onRefresh,
    this.bottom,
  });
  final String title;
  final List<Widget> items, actions;
  final int? tab;
  final Future<void> Function()? onRefresh;
  final Widget? bottom;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final destinations = a.hr
        ? ['/hrd', '/employees', '/shift', '/more']
        : ['/employee', '/shift', '/history', '/more'];
    final root = tab != null;
    final photos = a.hr
        ? 'HR'
        : a.me.name
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((part) => part.characters.first)
              .join()
              .toUpperCase();
    final unread = a.data.notices.any(
      (n) => !n.readers.contains(a.session!.id),
    );
    final home = tab == 0;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: home ? 68 : 58,
        titleSpacing: home ? 10 : null,
        automaticallyImplyLeading: !root,
        title: home ? const Brand() : Text(title),
        actions: [
          ...actions,
          if (home)
            IconButton(
              tooltip: 'Pengumuman',
              onPressed: () => context.push('/announcements'),
              icon: Badge(
                isLabelVisible: unread,
                backgroundColor: teal,
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          if (root)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                tooltip: 'Profil',
                onPressed: () => context.push('/profile'),
                icon: CircleAvatar(
                  radius: 18,
                  backgroundColor: mint,
                  child: Text(
                    photos,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ),
        ],
        bottom: a.busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: RefreshIndicator(
              onRefresh: onRefresh ?? a.reload,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width < 355 ? 14 : 20,
                  10,
                  MediaQuery.sizeOf(context).width < 355 ? 14 : 20,
                  30,
                ),
                itemCount: items.length + 1,
                itemBuilder: (c, i) => i == 0
                    ? a.message == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(a.message!, style: tileTitle),
                            )
                    : items[i - 1],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar:
          bottom ??
          (root
              ? DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: line)),
                  ),
                  child: NavigationBar(
                    selectedIndex: tab!,
                    onDestinationSelected: (i) => context.go(destinations[i]),
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.grid_view_rounded),
                        label: 'Beranda',
                      ),
                      if (a.hr)
                        const NavigationDestination(
                          icon: Icon(Icons.people_outline_rounded),
                          label: 'Karyawan',
                        )
                      else
                        const NavigationDestination(
                          icon: Icon(Icons.today_outlined),
                          label: 'Jadwal',
                        ),
                      if (a.hr)
                        const NavigationDestination(
                          icon: Icon(Icons.calendar_month_outlined),
                          label: 'Shift',
                        )
                      else
                        const NavigationDestination(
                          icon: Icon(Icons.history),
                          label: 'Riwayat',
                        ),
                      const NavigationDestination(
                        icon: Icon(Icons.more_horiz_rounded),
                        label: 'Lainnya',
                      ),
                    ],
                  ),
                )
              : null),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel(
    this.child, {
    super.key,
    this.pad = 16,
    this.color = Colors.white,
    this.onTap,
  });
  final Widget child;
  final Color color;
  final double pad;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: radius(19),
      side: BorderSide(color: color == Colors.white ? line : color),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: EdgeInsets.all(pad), child: child),
    ),
  );
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key, this.link, this.action});
  final String title;
  final String? link;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(child: Text(title, style: titleStyle)),
        if (action != null)
          TextButton(
            onPressed: action,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(40, 36),
            ),
            child: Text(
              link ?? 'Lihat semua',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    ),
  );
}

class Flag extends StatelessWidget {
  const Flag(this.text, {super.key, this.color = deep, this.dark = false});
  final String text;
  final Color color;
  final bool dark;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: dark
          ? Colors.white.withValues(alpha: .83)
          : color.withValues(alpha: .10),
      borderRadius: radius(30),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      child: Text(text, style: label.copyWith(fontSize: 11, color: ink)),
    ),
  );
}

class Empty extends StatelessWidget {
  const Empty(this.title, {super.key, this.icon = Icons.inbox_outlined});
  final String title;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Panel(
    Column(
      children: [
        Icon(icon, color: muted, size: 32),
        gap,
        Text(title, style: subtle, textAlign: TextAlign.center),
      ],
    ),
    pad: 24,
  );
}

class Mark extends StatelessWidget {
  const Mark(this.icon, {super.key, this.color = deep, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: radius(13),
      color: color.withValues(alpha: .09),
    ),
    child: Icon(icon, color: color, size: 23),
  );
}

class Menu extends StatelessWidget {
  const Menu(
    this.icon,
    this.title,
    this.path, {
    super.key,
    this.hint,
    this.color = deep,
  });
  final IconData icon;
  final String title, path;
  final String? hint;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Panel(
      Row(
        children: [
          Mark(icon, color: color),
          hgap,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: tileTitle),
                if (hint != null) Text(hint!, style: subtle),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: muted),
        ],
      ),
      onTap: () => context.push(path),
    ),
  );
}

class Detail extends StatelessWidget {
  const Detail(
    this.name,
    this.value, {
    super.key,
    this.strong = false,
    this.color,
  });
  final String name, value;
  final bool strong;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(name, style: strong ? tileTitle : subtle)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: tileTitle.copyWith(color: ink, fontSize: strong ? 16 : 13),
          ),
        ),
      ],
    ),
  );
}

class QuickLinks extends StatelessWidget {
  const QuickLinks(this.links, {super.key});
  final List<(IconData, String, String)> links;
  static const tints = [
    Color(0xffD5F6EC),
    Color(0xffDFEAFF),
    Color(0xffFFEECF),
    Color(0xffE9E3FF),
  ];
  static const icons = [
    Color(0xff006856),
    Color(0xff264EAC),
    Color(0xff935206),
    Color(0xff6244AA),
  ];
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, b) {
      final scale = MediaQuery.textScalerOf(c).scale(13) / 13;
      final n = b.maxWidth >= 630 && scale < 1.2
          ? 4
          : b.maxWidth < 255 || scale > 1.35
          ? 1
          : 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, item) in links.indexed)
            SizedBox(
              width: (b.maxWidth - 10 * (n - 1)) / n,
              child: Panel(
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: tints[i % 4],
                        borderRadius: radius(12),
                      ),
                      child: Icon(item.$1, size: 21, color: icons[i % 4]),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        item.$2,
                        style: tileTitle.copyWith(fontSize: 13),
                      ),
                    ),
                  ],
                ),
                pad: 12,
                onTap: () => context.push(item.$3),
              ),
            ),
        ],
      );
    },
  );
}

class InsightLinks extends StatelessWidget {
  const InsightLinks(this.a, {super.key});
  final AppController a;
  @override
  Widget build(BuildContext context) {
    final kpis = a.data.kpis;
    final value = kpis.isEmpty
        ? '—'
        : (kpis.fold<int>(0, (v, k) => v + (k['score'] as int)) / kpis.length)
              .toStringAsFixed(a.hr ? 1 : 0);
    final title = a.hr ? 'KPI tim' : 'KPI saya';
    final count = a.data.attendance
        .where((x) => x.date.startsWith(period(wib())))
        .length;
    Widget card(
      String title,
      String large,
      String unit,
      String route,
      Color tint,
      IconData icon,
    ) => Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(title, style: label)),
              const Icon(Icons.north_east_rounded, size: 15),
            ],
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: large,
                style: heading.copyWith(fontSize: 26),
                children: [
                  TextSpan(
                    text: '  $unit',
                    style: label.copyWith(
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      color: tint,
      pad: 14,
      onTap: () => context.push(route),
    );
    final cards = [
      card(
        'Rekap absensi',
        '$count',
        a.hr ? 'presensi' : 'hari hadir',
        '/reports',
        const Color(0xffE3ECFF),
        Icons.fact_check_outlined,
      ),
      card(
        title,
        value,
        kpis.isEmpty ? (a.hr ? 'Beri nilai' : 'Belum dinilai') : '/ 100',
        '/kpi',
        const Color(0xffFFECCF),
        Icons.track_changes_rounded,
      ),
    ];
    return LayoutBuilder(
      builder: (context, b) =>
          b.maxWidth < 280 || MediaQuery.textScalerOf(context).scale(12) > 16
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cards.first, gap, cards.last],
            )
          : Row(
              children: [
                Expanded(child: cards.first),
                const SizedBox(width: 10),
                Expanded(child: cards.last),
              ],
            ),
    );
  }
}

class Field extends StatelessWidget {
  const Field(
    this.title,
    this.controller, {
    super.key,
    this.secret = false,
    this.numeric = false,
    this.lines = 1,
    this.max = 120,
    this.keyboard,
    this.hint,
    this.prefix,
  });
  final String title;
  final TextEditingController controller;
  final bool secret, numeric;
  final int lines, max;
  final TextInputType? keyboard;
  final String? hint;
  final IconData? prefix;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: controller,
      obscureText: secret,
      enableSuggestions: !secret,
      autocorrect: !secret,
      keyboardType: numeric ? TextInputType.number : keyboard,
      maxLines: lines,
      maxLength: max,
      decoration: InputDecoration(
        labelText: title,
        hintText: hint,
        counterText: '',
        prefixIcon: prefix == null ? null : Icon(prefix),
      ),
    ),
  );
}

class Choose extends StatelessWidget {
  const Choose(this.label, this.value, this.options, this.changed, {super.key});
  final String label, value;
  final Map<String, String> options;
  final ValueChanged<String> changed;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<String>(
      key: ValueKey((label, value)),
      isExpanded: true,
      initialValue: options.containsKey(value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in options.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(
              e.value,
              overflow: TextOverflow.ellipsis,
              style: tileTitle,
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) changed(v);
      },
    ),
  );
}

class DateField extends StatelessWidget {
  const DateField(this.label, this.date, this.change, {super.key, this.clear});
  final String label, date;
  final ValueChanged<String> change;
  final VoidCallback? clear;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: InkWell(
      borderRadius: radius(),
      onTap: () async {
        final selected = await showDatePicker(
          context: context,
          initialDate: date.isEmpty ? wib() : wall(date),
          firstDate: DateTime(1950),
          lastDate: DateTime(wib().year + 10, 12, 31),
        );
        if (selected != null && context.mounted) change(day(selected));
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: clear != null && date.isNotEmpty
              ? IconButton(onPressed: clear, icon: const Icon(Icons.close))
              : const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(date.isEmpty ? 'Semua' : dateLabel(date), style: tileTitle),
      ),
    ),
  );
}
