import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../widgets/common.dart';

/// Staff view: every booking that starts today across the centres the caller can see.
class TodayBookingsScreen extends ConsumerWidget {
  const TodayBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text("Today's bookings")),
      body: AsyncView(
        value: ref.watch(todayBookingsProvider),
        onRetry: () => ref.invalidate(todayBookingsProvider),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'No bookings today',
              message: 'Bookings that start today show here.',
            );
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final b in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  isThreeLine: true,
                  title: Text('${b.memberName} · ${b.spaceName}'),
                  subtitle: Text('${b.centreName}\n${timeFmt.format(b.startsAt)} to ${timeFmt.format(b.endsAt)}'),
                  trailing: StatusPill(b.status),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
