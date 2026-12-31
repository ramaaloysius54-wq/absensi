import '../../shared/widgets/ui.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginPage> {
  final user = TextEditingController(), password = TextEditingController();
  bool visible = false;
  @override
  void dispose() {
    user.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(appProvider);
    void submit() {
      FocusScope.of(context).unfocus();
      a.login(user.text, password.text);
    }

    void fill(bool hr) {
      user.text = hr ? demoHR : demoEmployee;
      password.text = demoPassword;
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (c, b) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 420,
                  minHeight: (b.maxHeight - 48).clamp(0, 1100),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Brand(large: true),
                    ),
                    const SizedBox(height: 36),
                    Text(
                      'Selamat datang',
                      style: heading.copyWith(fontSize: 33),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Masuk untuk melihat jadwal, presensi, dan slip gaji Anda.',
                      style: subtle,
                    ),
                    const SizedBox(height: 30),
                    Field(
                      'Email atau NIK',
                      user,
                      prefix: Icons.person_outline_rounded,
                    ),
                    TextField(
                      controller: password,
                      obscureText: !visible,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => submit(),
                      maxLength: 128,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        counterText: '',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip: visible ? 'Sembunyikan' : 'Tampilkan',
                          onPressed: () => setState(() => visible = !visible),
                          icon: Icon(
                            visible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (a.message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          a.message!,
                          style: subtle.copyWith(color: rose),
                        ),
                      ),
                    space,
                    FilledButton(
                      onPressed: a.busy ? null : submit,
                      child: a.busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('Masuk'),
                                hgap,
                                Icon(Icons.arrow_forward_rounded, size: 19),
                              ],
                            ),
                    ),
                    if (demo) ...[
                      const SizedBox(height: 38),
                      Panel(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Coba akun demo', style: tileTitle),
                            const SizedBox(height: 5),
                            const Text(
                              'Data tersimpan di perangkat ini. Gunakan data fiktif.',
                              style: subtle,
                            ),
                            gap,
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => fill(false),
                                    child: const Text('Karyawan'),
                                  ),
                                ),
                                hgap,
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => fill(true),
                                    child: const Text('HRD'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        color: canvas,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MorePage extends ConsumerWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(appProvider);
    if (!a.ready) return const SizedBox.shrink();
    return PageViewBody('Lainnya', [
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
            Text(e?.name ?? 'Administrator HRD', style: titleStyle),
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
            Detail('Mode', demo ? 'Demo lokal' : 'Terhubung ke API'),
          ],
        ),
      ),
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
      style: OutlinedButton.styleFrom(foregroundColor: rose),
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
