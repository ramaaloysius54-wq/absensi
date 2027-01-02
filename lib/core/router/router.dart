import '../../features/reports/pages.dart';
import '../../shared/widgets/ui.dart';
import '../../features/auth/pages.dart';
import '../../features/dashboard_hrd/dashboard.dart';
import '../../features/dashboard_karyawan/dashboard.dart';
import '../../features/shift/pages.dart';
import '../../features/attendance/pages.dart';
import '../../features/sick_leave/pages.dart';
import '../../features/employees/pages.dart';
import '../../features/announcements/pages.dart';
import '../../features/payroll/pages.dart';

String? guard(bool signedIn, bool hr, String path) {
  if (!signedIn) return path == '/login' ? null : '/login';
  final home = hr ? '/hrd' : '/employee';
  if (['/', '/login'].contains(path)) return home;
  if (hr && ['/employee', '/punch', '/sick/new'].contains(path)) return home;
  if (!hr &&
      ([
            '/hrd',
            '/office',
            '/hrd-requests',
            '/payroll',
            '/announcements/new',
            '/shift/new',
            '/assign',
          ].contains(path) ||
          path.startsWith('/employees') ||
          path.startsWith('/shift/edit'))) {
    return home;
  }
  return null;
}

GoRouter makeRouter(AppController a) {
  GoRoute simple(String path, Widget page) =>
      GoRoute(path: path, builder: (_, _) => page);
  return GoRouter(
    initialLocation: '/',
    redirect: (_, s) => guard(a.ready, a.hr, s.uri.path),
    routes: [
      simple('/', const SizedBox.shrink()),
      simple('/login', const LoginPage()),
      simple('/hrd', const HrdDashboard()),
      simple('/employee', const EmployeeDashboard()),
      simple('/office', const OfficePage()),
      simple('/hrd-requests', const HrdRequestsPage()),
      simple('/kpi', const ReportPage(kpi: true)),
      simple('/reports', const ReportPage()),
      simple('/more', const MorePage()),
      simple('/profile', const ProfilePage()),
      simple('/history', const HistoryPage()),
      simple('/punch', const PunchPage()),
      simple('/shift', const ShiftsPage()),
      simple('/shift/new', const EditShiftPage()),
      GoRoute(
        path: '/shift/edit/:id',
        builder: (_, s) => EditShiftPage(id: s.pathParameters['id']),
      ),
      simple('/assign', const AssignPage()),
      simple('/sick', const LeavePage()),
      simple('/sick/new', const RequestPage()),
      simple('/employees', const EmployeesPage()),
      simple('/employees/new', const EmployeeForm()),
      GoRoute(
        path: '/employees/:id',
        builder: (_, s) => EmployeeForm(id: s.pathParameters['id']),
      ),
      simple('/announcements', const NewsPage()),
      simple('/announcements/new', const AddNewsPage()),
      GoRoute(
        path: '/announcements/:id',
        builder: (_, s) => NewsDetail(id: s.pathParameters['id']!),
      ),
      simple('/payroll', const PayrollPage()),
      simple('/slips', const SlipsPage()),
      GoRoute(
        path: '/slips/:id',
        builder: (_, s) => SlipDetail(id: s.pathParameters['id']!),
      ),
    ],
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  ref.watch(appProvider.select((a) => (a.ready, a.hr, a.session?.id)));
  final r = makeRouter(ref.read(appProvider));
  ref.onDispose(r.dispose);
  return r;
});
