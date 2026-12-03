import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

/// Staff list of members with invoices past due, worst first, with a call button.
class CollectionsScreen extends ConsumerWidget {
  const CollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collections')),
      body: AsyncView(
        value: ref.watch(overdueMembersProvider),
        onRetry: () => ref.invalidate(overdueMembersProvider),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'No dues overdue',
              message: 'Members with invoices past due show here.',
            );
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final m in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(m.memberName),
                  subtitle: Text('${m.daysLate} days late'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(inr.format(m.amountDue), style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (m.phone.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Call ${m.memberName}',
                        icon: const Icon(Icons.call_outlined),
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: m.phone)),
                      ),
                    ],
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
