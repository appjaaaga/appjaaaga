import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

/// HQ admin and centre operator home: the Today board plus the key numbers.
/// Numbers come from the live database once connected; until then they show
/// what each tile will hold.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final centres = ref.watch(centresProvider).value ?? const [];
    final seats = centres.fold<int>(0, (s, c) => s + c.seatsTotal);
    final free = centres.fold<int>(0, (s, c) => s + c.seatsAvailable);
    final occ = seats == 0 ? 0 : ((seats - free) * 100 / seats).round();
    final overdue = ref.watch(overdueMembersProvider).value ?? const <OverdueMember>[];
    final wide = MediaQuery.sizeOf(context).width > 900;

    return Scaffold(
      appBar: AppBar(
        title: const Text('JAAAGA Admin'),
        actions: [TextButton.icon(onPressed: () => context.go('/m/profile'), icon: const Icon(Icons.swap_horiz), label: const Text('Switch view'))],
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: GridView.count(
            crossAxisCount: wide ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: wide ? 2.6 : 1.35,
            children: [
              StatTile(label: 'Occupancy', value: '$occ%', note: '${seats - free} of $seats seats', icon: Icons.event_seat_outlined),
              const StatTile(label: 'Tours today', value: '0', note: 'From website and app', icon: Icons.directions_walk),
              StatTile(
                label: 'Dues overdue',
                value: inr.format(overdue.fold<double>(0, (s, m) => s + m.amountDue)),
                note: '${overdue.length} members past due',
                icon: Icons.warning_amber_outlined,
              ),
              const StatTile(label: 'Open requests', value: '0', note: 'All within SLA', icon: Icons.support_agent_outlined),
            ],
          ),
        ),
        const SectionHeader('Today'),
        _TodayItem(icon: Icons.directions_walk, title: 'Tours', subtitle: 'Mark done, send a quote from your phone', onTap: () {}),
        _TodayItem(icon: Icons.login, title: 'Check-ins and visitors', subtitle: 'Members, guests and day passes', onTap: () {}),
        _TodayItem(icon: Icons.event_available_outlined, title: 'Bookings today', subtitle: 'Who is booked into which space', onTap: () => context.go('/admin/bookings')),
        _TodayItem(icon: Icons.support_agent_outlined, title: 'Requests', subtitle: 'Assign and close tickets', onTap: () {}),
        _TodayItem(icon: Icons.payments_outlined, title: 'Collections', subtitle: 'Who to call today about dues', onTap: () => context.go('/admin/collections')),
        const SectionHeader('Manage'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 12, runSpacing: 12, children: const [
            _ManageChip(Icons.apartment_outlined, 'Centres and spaces'),
            _ManageChip(Icons.sell_outlined, 'Pricing and plans'),
            _ManageChip(Icons.people_outline, 'Leads (CRM)'),
            _ManageChip(Icons.description_outlined, 'Agreements', route: '/admin/agreements'),
            _ManageChip(Icons.receipt_long_outlined, 'Billing rules'),
            _ManageChip(Icons.handshake_outlined, 'Partners'),
            _ManageChip(Icons.badge_outlined, 'Staff and roles'),
            _ManageChip(Icons.insights_outlined, 'Reports'),
          ]),
        ),
        const SectionHeader('Centres'),
        for (final c in centres)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.apartment_rounded),
                title: Text(c.name),
                subtitle: LinearProgressIndicator(
                  value: c.seatsTotal == 0 ? 0 : (c.seatsTotal - c.seatsAvailable) / c.seatsTotal,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  semanticsLabel: 'Occupancy',
                ),
                trailing: Text('${c.seatsTotal - c.seatsAvailable}/${c.seatsTotal}'),
              ),
            ),
          ),
      ]),
    );
  }
}

class _TodayItem extends StatelessWidget {
  const _TodayItem({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Card(child: ListTile(leading: Icon(icon), title: Text(title), subtitle: Text(subtitle), trailing: const Icon(Icons.chevron_right), onTap: onTap)),
      );
}

class _ManageChip extends StatelessWidget {
  const _ManageChip(this.icon, this.label, {this.route});
  final String? route;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => ActionChip(avatar: Icon(icon, size: 18), label: Text(label), onPressed: () {
        if (route != null) context.go(route!);
      });
}
