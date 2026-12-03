import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../features/admin/admin_screen.dart';
import '../features/admin/agreements_screen.dart';
import '../features/admin/collections_screen.dart';
import '../features/admin/today_bookings_screen.dart';
import '../features/booking/book_screen.dart';
import '../features/explore/centre_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/explore/tour_screen.dart';
import '../features/member/member_screens.dart';
import '../features/partner/partner_screen.dart';

GoRouter buildRouter() => GoRouter(
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => MemberShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => const ExploreScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/m/bookings', builder: (_, _) => const BookingsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/m/requests', builder: (_, _) => const RequestsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/m/invoices', builder: (_, _) => const InvoicesScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/m/profile', builder: (_, _) => const ProfileScreen())]),
      ],
    ),
    GoRoute(path: '/centre/:id', builder: (_, s) => CentreScreen(centreId: s.pathParameters['id']!)),
    GoRoute(path: '/book/:centre/:space', builder: (_, s) => BookScreen(centreId: s.pathParameters['centre']!, spaceId: s.pathParameters['space']!)),
    GoRoute(
      path: '/tour',
      builder: (_, s) {
        final i = s.uri.queryParameters['interest'];
        return TourScreen(centreId: s.uri.queryParameters['centre'], interest: i == null ? null : SpaceKind.fromDb(i));
      },
    ),
    GoRoute(path: '/admin', builder: (_, _) => const AdminScreen()),
    GoRoute(path: '/admin/agreements', builder: (_, _) => const AgreementsScreen()),
    GoRoute(path: '/admin/bookings', builder: (_, _) => const TodayBookingsScreen()),
    GoRoute(path: '/admin/collections', builder: (_, _) => const CollectionsScreen()),
    GoRoute(path: '/partner', builder: (_, _) => const PartnerScreen()),
  ],
);

/// Bottom navigation on phones, side rail on tablets and desktop web.
class MemberShell extends StatelessWidget {
  const MemberShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _dest = [
    (Icons.explore_outlined, Icons.explore, 'Explore'),
    (Icons.event_note_outlined, Icons.event_note, 'Bookings'),
    (Icons.support_agent_outlined, Icons.support_agent, 'Requests'),
    (Icons.receipt_long_outlined, Icons.receipt_long, 'Pay'),
    (Icons.person_outline, Icons.person, 'Profile'),
  ];

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 840) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            labelType: NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('JAAAGA', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            ),
            destinations: [for (final d in _dest) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3))],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: shell),
        ]),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: _go,
        destinations: [for (final d in _dest) NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3)],
      ),
    );
  }
}
