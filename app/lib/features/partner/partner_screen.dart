import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/common.dart';

/// Franchise partner and landlord / investor portal.
class PartnerScreen extends StatelessWidget {
  const PartnerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner portal'),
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
            children: const [
              StatTile(label: 'My spaces', value: '0', icon: Icons.apartment_outlined),
              StatTile(label: 'Occupancy', value: '0%', icon: Icons.event_seat_outlined),
              StatTile(label: 'Revenue this month', value: '₹0', icon: Icons.trending_up),
              StatTile(label: 'Next payout', value: '₹0', note: 'After month-end close', icon: Icons.account_balance_outlined),
            ],
          ),
        ),
        const SectionHeader('Statements'),
        const _Item(Icons.receipt_long_outlined, 'Payout and royalty statements', 'Monthly PDF with TDS details'),
        const _Item(Icons.folder_outlined, 'Documents', 'Agreements, KYC, property papers'),
        const _Item(Icons.brush_outlined, 'Brand kit and training', 'For brand franchise partners'),
        const SectionHeader('Grow with JAAAGA'),
        const _Item(Icons.add_business_outlined, 'Offer a new space', 'Landlords and investors: share site details for a feasibility review'),
        const _Item(Icons.share_outlined, 'Refer a client', 'Collaboration partners earn commission on signed clients'),
      ]),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.title, this.subtitle);
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Card(child: ListTile(leading: Icon(icon), title: Text(title), subtitle: Text(subtitle), trailing: const Icon(Icons.chevron_right), onTap: () {})),
      );
}
