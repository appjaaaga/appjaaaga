import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import 'explore_screen.dart';

/// Centre page: amenities, every bookable space, and the next step for each.
class CentreScreen extends ConsumerWidget {
  const CentreScreen({super.key, required this.centreId});
  final String centreId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final centres = ref.watch(centresProvider);
    final spaces = ref.watch(spacesProvider(centreId));
    final t = Theme.of(context);
    final centre = centres.value?.where((c) => c.id == centreId).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(centre?.name ?? 'Centre')),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        if (centre != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Icon(Icons.place_outlined, size: 18, color: t.colorScheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(child: Text('${centre.address}, ${centre.city}', style: t.textTheme.bodyMedium)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(spacing: 8, runSpacing: 8, children: [for (final a in centre.amenities) Chip(label: Text(a))]),
          ),
        ],
        const SectionHeader('Spaces'),
        AsyncView(
          value: spaces,
          onRetry: () => ref.invalidate(spacesProvider(centreId)),
          data: (list) => Column(children: [for (final s in list) _SpaceTile(s)]),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: () => context.push('/tour?centre=$centreId'),
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('Book a free tour'),
          ),
        ),
      ),
    );
  }
}

class _SpaceTile extends StatelessWidget {
  const _SpaceTile(this.s);
  final Space s;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(backgroundColor: t.colorScheme.secondaryContainer, child: Icon(kindIcon(s.kind), color: t.colorScheme.onSecondaryContainer)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text('${s.kind.label} · up to ${s.capacity}', style: t.textTheme.bodySmall),
                const SizedBox(height: 4),
                Text(priceLabel(s.priceFrom, s.pricePeriod), style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.primary)),
              ]),
            ),
            const SizedBox(width: 8),
            s.kind.needsApproval
                ? OutlinedButton(onPressed: () => context.push('/tour?centre=${s.centreId}&interest=${s.kind.dbValue}'), child: const Text('Enquire'))
                : FilledButton.tonal(
                    onPressed: s.available ? () => context.push('/book/${s.centreId}/${s.id}') : null,
                    child: Text(s.available ? 'Book' : 'Full'),
                  ),
          ]),
        ),
      ),
    );
  }
}
