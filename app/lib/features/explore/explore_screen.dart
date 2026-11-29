import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

/// Step 1 of the member journey: discover a centre.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final centres = ref.watch(centresProvider);
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar.medium(
          title: const Text('Find your space'),
          actions: [IconButton(onPressed: () => context.push('/tour'), icon: const Icon(Icons.event_available_outlined), tooltip: 'Book a tour')],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search centre or city'),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SectionHeader('What do you need?')),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final k in SpaceKind.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(avatar: Icon(_kindIcon(k), size: 18), label: Text(k.label), onPressed: () => context.push('/tour?interest=${k.dbValue}')),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SectionHeader('Our centres')),
        centres.when(
          loading: () => const SliverToBoxAdapter(child: Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))),
          error: (e, _) => SliverToBoxAdapter(
            child: EmptyState(icon: Icons.cloud_off_outlined, title: 'Could not load centres', message: 'Pull to retry.', action: FilledButton.tonal(onPressed: () => ref.invalidate(centresProvider), child: const Text('Try again'))),
          ),
          data: (list) {
            final shown = list.where((c) => _query.isEmpty || '${c.name} ${c.city}'.toLowerCase().contains(_query)).toList();
            if (shown.isEmpty) {
              return const SliverToBoxAdapter(child: EmptyState(icon: Icons.search_off, title: 'No centres match', message: 'Try another name or city.'));
            }
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 420, mainAxisExtent: 250, crossAxisSpacing: 16, mainAxisSpacing: 16),
                itemCount: shown.length,
                itemBuilder: (_, i) => _CentreCard(shown[i]),
              ),
            );
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/tour'),
        icon: const Icon(Icons.calendar_month_outlined),
        label: const Text('Book a free tour'),
      ),
    );
  }
}

class _CentreCard extends StatelessWidget {
  const _CentreCard(this.c);
  final Centre c;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final full = c.seatsAvailable == 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/centre/${c.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: c.photo.isEmpty
                ? Container(
                    color: t.colorScheme.primaryContainer,
                    child: Icon(Icons.apartment_rounded, size: 56, color: t.colorScheme.onPrimaryContainer),
                  )
                : Image.network(c.photo, fit: BoxFit.cover, semanticLabel: c.name),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(c.city, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Row(children: [
                Icon(full ? Icons.event_busy_outlined : Icons.event_seat_outlined, size: 16, color: full ? t.colorScheme.error : t.colorScheme.primary),
                const SizedBox(width: 4),
                Text(full ? 'Seats full, rooms bookable' : '${c.seatsAvailable} of ${c.seatsTotal} seats free', style: t.textTheme.labelLarge),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

IconData _kindIcon(SpaceKind k) => switch (k) {
      SpaceKind.privateCabin => Icons.meeting_room_outlined,
      SpaceKind.dedicatedDesk => Icons.desk_outlined,
      SpaceKind.hotDesk => Icons.laptop_mac_outlined,
      SpaceKind.meetingRoom => Icons.groups_outlined,
      SpaceKind.conferenceRoom => Icons.co_present_outlined,
      SpaceKind.trainingRoom => Icons.school_outlined,
      SpaceKind.banquetHall => Icons.celebration_outlined,
      SpaceKind.virtualOffice => Icons.markunread_mailbox_outlined,
    };

IconData kindIcon(SpaceKind k) => _kindIcon(k);
