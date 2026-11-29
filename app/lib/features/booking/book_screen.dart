import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

/// Instant booking for rooms, day passes and training rooms.
/// Payment hand-off (Razorpay) is added in the payments step.
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({super.key, required this.centreId, required this.spaceId});
  final String centreId;
  final String spaceId;

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  int? _startHour;
  int _hours = 1;

  @override
  Widget build(BuildContext context) {
    final spaces = ref.watch(spacesProvider(widget.centreId));
    final status = ref.watch(accountStatusProvider).value ?? AccountStatus.active;
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Book')),
      body: AsyncView(
        value: spaces,
        data: (list) {
          final s = list.firstWhere((x) => x.id == widget.spaceId);
          final isDayPass = s.kind == SpaceKind.hotDesk;
          final total = s.priceFrom * (isDayPass ? 1 : _hours);
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (status != AccountStatus.active)
              Card(
                color: t.colorScheme.errorContainer,
                child: ListTile(
                  leading: Icon(Icons.lock_outline, color: t.colorScheme.onErrorContainer),
                  title: Text('Payment due', style: TextStyle(color: t.colorScheme.onErrorContainer)),
                  subtitle: Text('Clear your dues to make new bookings.', style: TextStyle(color: t.colorScheme.onErrorContainer)),
                  trailing: TextButton(onPressed: () => context.go('/m/invoices'), child: const Text('Pay now')),
                ),
              ),
            Text(s.name, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text('${s.kind.label} · up to ${s.capacity}', style: t.textTheme.bodyMedium),
            const SizedBox(height: 20),
            Text('Day', style: t.textTheme.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (var i = 0; i < 14; i++)
                  Builder(builder: (_) {
                    final d = DateUtils.dateOnly(DateTime.now()).add(Duration(days: i));
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(label: Text(i == 0 ? 'Today' : dayFmt.format(d)), selected: _day == d, onSelected: (_) => setState(() => _day = d)),
                    );
                  }),
              ]),
            ),
            if (!isDayPass) ...[
              const SizedBox(height: 16),
              Text('Start time', style: t.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var h = 9; h <= 19; h++)
                  ChoiceChip(
                    label: Text(timeFmt.format(DateTime(2000, 1, 1, h))),
                    selected: _startHour == h,
                    onSelected: (_) => setState(() => _startHour = h),
                  ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Text('Duration', style: t.textTheme.titleSmall),
                const Spacer(),
                IconButton.outlined(onPressed: _hours > 1 ? () => setState(() => _hours--) : null, icon: const Icon(Icons.remove), tooltip: 'Less time'),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('$_hours hr', style: t.textTheme.titleMedium)),
                IconButton.outlined(onPressed: _hours < 8 ? () => setState(() => _hours++) : null, icon: const Icon(Icons.add), tooltip: 'More time'),
              ]),
            ],
            const SizedBox(height: 24),
            Card(
              child: ListTile(
                title: const Text('Total'),
                subtitle: const Text('Meeting credits are used first, if you have them.'),
                trailing: Text(total > 0 ? '${inr.format(total)} + GST' : 'Price on request', style: t.textTheme.titleMedium),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: status == AccountStatus.active && (isDayPass || _startHour != null)
                  ? () {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Booking held. Payment step is coming in the next build.')));
                      context.pop();
                    }
                  : null,
              child: const Text('Confirm and pay'),
            ),
          ]);
        },
      ),
    );
  }
}
