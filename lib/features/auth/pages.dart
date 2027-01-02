import 'package:geolocator/geolocator.dart';
import 'package:flutter/services.dart';
import '../../shared/widgets/ui.dart';
import '../../core/security/validation.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginPage> {
  final user = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      nik = TextEditingController();
  final server = TextEditingController();
  @override
  void initState() {
    super.initState();
    server.text = ref.read(appProvider).server;
  }

  bool registration = false, obscured = true;
  @override
  void dispose() {
    for (final f in [user, password, name, nik, server]) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    Future<void> submit() async {
      FocusScope.of(context).unfocus();
      await a.login(
        user.text,
        password.text,
        url: server.text,
        registration: registration
            ? {'name': clean(name.text), 'nik': clean(nik.text)}
            : null,
      );
      final receipt = a.pendingHrd;
      if (!context.mounted || receipt == null) return;
      setState(() {
        registration = false;
        password.clear();
        obscured = true;
      });
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Menunggu persetujuan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (receipt.first) ...[
                  const Text(
                    'Pemilik repositori dapat mengaktifkan akun pertama melalui GitHub Actions → Aktifkan HRD pertama. Salin ID pendaftaran ini untuk memilih akun.',
                  ),
                  gap,
                  SelectableText(receipt.id, style: tileTitle),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: receipt.id));
                      if (context.mounted) {
                        toast(context, 'ID pendaftaran disalin.');
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Salin ID'),
                  ),
                ] else
                  const Text(
                    'HRD aktif dapat meninjau permohonan Anda di Profil → Pendaftaran HRD.',
                  ),
                gap,
                const Text(
                  'Masuk kembali setelah disetujui. Permohonan berlaku 7 hari.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Brand(large: true),
                  ),
                  const SizedBox(height: 30),
                  Text(
                    registration ? 'Daftar HRD' : 'Selamat datang',
                    style: heading.copyWith(fontSize: 32),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    registration
                        ? 'Isi data diri Anda. Akses HRD aktif setelah disetujui.'
                        : 'Masuk untuk mengakses ruang kerja Anda.',
                    style: subtle,
                  ),
                  space,
                  Panel(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (a.configurable)
                          Field(
                            'Server perusahaan',
                            server,
                            hint: 'https://alamat-server/v1',
                            prefix: Icons.dns_outlined,
                            keyboard: TextInputType.url,
                            max: 250,
                          ),
                        if (registration) ...[
                          Field(
                            'Nama lengkap',
                            name,
                            prefix: Icons.person_outline,
                          ),
                          Field(
                            'NIK',
                            nik,
                            prefix: Icons.badge_outlined,
                            max: 32,
                          ),
                        ],
                        Field(
                          registration ? 'Email kerja' : 'Email atau NIK',
                          user,
                          prefix: Icons.alternate_email_rounded,
                          max: 190,
                        ),
                        TextField(
                          controller: password,
                          obscureText: obscured,
                          maxLength: 128,
                          autocorrect: false,
                          enableSuggestions: false,
                          onSubmitted: a.busy || registration
                              ? null
                              : (_) => submit(),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            counterText: '',
                            hintText: registration
                                ? 'Minimal 10 karakter'
                                : null,
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: obscured
                                  ? 'Lihat password'
                                  : 'Sembunyikan password',
                              onPressed: () =>
                                  setState(() => obscured = !obscured),
                              icon: Icon(
                                obscured
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                        ),
                        if (a.message != null) ...[
                          gap,
                          Text(a.message!, style: tileTitle),
                        ],
                        space,
                        FilledButton(
                          onPressed: a.busy ? null : submit,
                          child: a.busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        registration
                                            ? 'Daftar HRD sekarang'
                                            : 'Masuk',
                                      ),
                                    ),
                                    hgap,
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 19,
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                    pad: 20,
                  ),
                  gap,
                  TextButton.icon(
                    onPressed: a.busy
                        ? null
                        : () => setState(() {
                            registration = !registration;
                            a.message = null;
                            password.clear();
                            a.pendingHrd = null;
                            obscured = true;
                          }),
                    icon: Icon(
                      registration
                          ? Icons.arrow_back_rounded
                          : Icons.person_add_alt_1_rounded,
                      size: 18,
                    ),
                    label: Text(
                      registration ? 'Kembali ke login' : 'Daftar sebagai HRD',
                      style: tileTitle,
                    ),
                  ),
                  if (!registration)
                    const Text(
                      'Akun karyawan dibuat oleh HRD.',
                      style: subtle,
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OfficePage extends ConsumerStatefulWidget {
  const OfficePage({super.key});
  @override
  ConsumerState<OfficePage> createState() => _OfficeState();
}

class _OfficeState extends ConsumerState<OfficePage> {
  late final current = ref.read(appProvider).data.office;
  late final lat = TextEditingController(
    text: current.radius > 0 ? current.latitude.toString() : '',
  );
  late final lng = TextEditingController(
    text: current.radius > 0 ? current.longitude.toString() : '',
  );
  late final metres = TextEditingController(
    text: current.radius > 0 ? current.radius.round().toString() : '150',
  );
  bool locating = false;
  @override
  void dispose() {
    lat.dispose();
    lng.dispose();
    metres.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() => locating = true);
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      require(
        p == LocationPermission.whileInUse || p == LocationPermission.always,
        'Aktifkan izin lokasi.',
      );
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      require(
        !pos.isMocked && pos.accuracy <= 50,
        'GPS belum akurat. Silakan coba lagi.',
      );
      lat.text = pos.latitude.toStringAsFixed(7);
      lng.text = pos.longitude.toStringAsFixed(7);
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    if (!a.ready || !a.hr) return const SizedBox.shrink();
    return PageViewBody('Lokasi kantor', [
      const Text(
        'Tentukan titik pusat dan radius absensi untuk seluruh karyawan.',
        style: subtle,
      ),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: locating ? null : () => commit(context, locate),
              icon: const Icon(Icons.my_location_rounded),
              label: Text(
                locating ? 'Mencari posisi…' : 'Gunakan lokasi saat ini',
              ),
            ),
            space,
            Field('Lintang', lat),
            Field('Bujur', lng),
            Field(
              'Radius dalam meter',
              metres,
              numeric: true,
              hint: '25–2.000',
            ),
            FilledButton(
              onPressed: a.busy || locating
                  ? null
                  : () => commit(
                      context,
                      () async {
                        final x = double.tryParse(
                              lat.text.trim().replaceAll(',', '.'),
                            ),
                            y = double.tryParse(
                              lng.text.trim().replaceAll(',', '.'),
                            ),
                            r = int.tryParse(metres.text);
                        require(
                          x != null &&
                              x.abs() <= 90 &&
                              y != null &&
                              y.abs() <= 180 &&
                              r != null &&
                              r >= 25 &&
                              r <= 2000,
                          'Periksa titik kantor dan radius 25–2.000 meter.',
                        );
                        await a.run('office/save', {
                          'latitude': x,
                          'longitude': y,
                          'radius': r,
                        });
                      },
                      success: 'Lokasi kantor tersimpan.',
                      pop: true,
                    ),
              child: const Text('Simpan lokasi'),
            ),
          ],
        ),
      ),
    ]);
  }
}

class MorePage extends ConsumerWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    return PageViewBody('Lainnya', [
      const Menu(Icons.query_stats_rounded, 'Penilaian KPI', '/kpi'),
      const Menu(Icons.fact_check_outlined, 'Rekap absensi', '/reports'),
      if (a.hr)
        const Menu(Icons.location_on_outlined, 'Lokasi kantor', '/office'),
      const Menu(Icons.person_outline, 'Profil saya', '/profile'),
      if (a.hr)
        const Menu(Icons.fact_check_outlined, 'Riwayat presensi', '/history'),
      Menu(
        Icons.health_and_safety_outlined,
        a.hr ? 'Review izin sakit' : 'Izin sakit',
        '/sick',
      ),
      const Menu(Icons.campaign_outlined, 'Pengumuman', '/announcements'),
      if (a.hr)
        const Menu(
          Icons.account_balance_wallet_outlined,
          'Payroll otomatis',
          '/payroll',
        ),
      const Menu(Icons.receipt_long_outlined, 'Slip gaji', '/slips'),
      gap,
      const LogoutButton(),
    ], tab: 3);
  }
}

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    final e = a.hr ? null : a.me;
    return PageViewBody('Profil saya', [
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Mark(Icons.person_outline_rounded),
            gap,
            Text(
              e?.name ??
                  (a.data.name.isEmpty ? 'Administrator HRD' : a.data.name),
              style: titleStyle,
            ),
            Text(e?.title ?? 'Human Resources', style: subtle),
            const Divider(),
            Detail('Peran', a.hr ? 'HRD' : 'Karyawan'),
            if (e != null) ...[
              Detail('NIK', e.nik),
              Detail('Email', e.email),
              Detail('No. HP', e.phone),
              Detail('Departemen', e.department),
              Detail('Mulai kerja', dateLabel(e.joined)),
            ],
            Detail('Server', Uri.tryParse(a.server)?.host ?? ''),
          ],
        ),
      ),
      if (a.hr) ...[
        gap,
        const Menu(Icons.pin_drop_outlined, 'Lokasi kantor', '/office'),
        const Menu(
          Icons.manage_accounts_outlined,
          'Pendaftaran HRD',
          '/hrd-requests',
        ),
      ],
      space,
      const LogoutButton(),
    ]);
  }
}

class LogoutButton extends ConsumerWidget {
  const LogoutButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(foregroundColor: ink),
      onPressed: a.busy
          ? null
          : () async {
              if (await ask(
                    context,
                    'Keluar dari RHRIS?',
                    'Sesi dan cache lokal Anda akan dibersihkan.',
                    'Keluar',
                  ) &&
                  context.mounted) {
                await a.logout();
              }
            },
      icon: const Icon(Icons.logout_rounded),
      label: const Text('Keluar'),
    );
  }
}

class HrdRequestsPage extends ConsumerStatefulWidget {
  const HrdRequestsPage({super.key});

  @override
  ConsumerState<HrdRequestsPage> createState() => _HrdRequestsState();
}

class _HrdRequestsState extends ConsumerState<HrdRequestsPage> {
  bool working = false;
  late Future<List<Json>> items;

  @override
  void initState() {
    super.initState();
    items = ref.read(appProvider).repo.hrdRequests();
  }

  Future<void> refresh() async {
    final next = ref.read(appProvider).repo.hrdRequests();
    setState(() {
      items = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder displays the failure with a retry action.
    }
  }

  Future<void> review(Json row, bool approve) async {
    if (working) return;
    final action = approve ? 'Setujui' : 'Tolak';
    final ok = await ask(
      context,
      '$action pendaftaran HRD?',
      approve
          ? "Pastikan identitas ${row['name']} (${row['nik']}) sudah diverifikasi. Akun ini akan mendapat akses ke data karyawan dan gaji."
          : "Permohonan ${row['name']} akan dihapus. Pemohon dapat mendaftar kembali.",
      action,
    );
    if (!ok || !mounted || working) return;
    setState(() => working = true);
    final repo = ref.read(appProvider).repo;
    await commit(
      context,
      () => repo.reviewHrd(row['id'] as String, approve),
      success: approve ? 'Akun HRD diaktifkan.' : 'Pendaftaran ditolak.',
    );
    if (!mounted) return;
    setState(() => working = false);
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    if (!app.ready || !app.hr) return const SizedBox.shrink();
    return FutureBuilder<List<Json>>(
      future: items,
      builder: (context, snapshot) => PageViewBody(
        'Pendaftaran HRD',
        [
          const Text(
            'Periksa nama, NIK, dan email sebelum memberi akses HRD.',
            style: subtle,
          ),
          gap,
          if (snapshot.connectionState != ConnectionState.done)
            const Loading()
          else if (snapshot.hasError) ...[
            Empty(explain(snapshot.error!)),
            TextButton(onPressed: refresh, child: const Text('Coba lagi')),
          ] else if (snapshot.data!.isEmpty)
            const Empty(
              'Tidak ada pendaftaran yang menunggu.',
              icon: Icons.how_to_reg_outlined,
            )
          else
            for (final row in snapshot.data!) ...[
              Panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row['name'] as String, style: titleStyle),
                    gap,
                    Detail('NIK', row['nik'] as String),
                    Detail('Email', row['email'] as String),
                    gap,
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: working ? null : () => review(row, false),
                          child: const Text('Tolak'),
                        ),
                        FilledButton(
                          onPressed: working ? null : () => review(row, true),
                          child: const Text('Setujui'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              gap,
            ],
        ],
        onRefresh: refresh,
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: working ? null : refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}
