import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

class BookingsScreen extends ConsumerWidget {
  const BookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('My bookings')),
      body: AsyncView(
        value: ref.watch(bookingsProvider),
        onRetry: () => ref.invalidate(bookingsProvider),
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.event_note_outlined,
                title: 'No bookings yet',
                message: 'Book a meeting room or a day pass in a few taps.',
                action: FilledButton(onPressed: () => context.go('/'), child: const Text('Explore spaces')),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final b = list[i];
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: Text(b.spaceName),
                      subtitle: Text('${b.centreName}\n${dayFmt.format(b.startsAt)}, ${timeFmt.format(b.startsAt)} to ${timeFmt.format(b.endsAt)}'),
                      isThreeLine: true,
                      trailing: StatusPill(b.status),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class InvoicesScreen extends ConsumerWidget {
  const InvoicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Invoices and payments')),
      body: AsyncView(
        value: ref.watch(invoicesProvider),
        onRetry: () => ref.invalidate(invoicesProvider),
        data: (list) {
          final due = list.where((i) => i.status != 'paid').fold<double>(0, (s, i) => s + i.total);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: t.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Amount due', style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onPrimaryContainer)),
                  const SizedBox(height: 4),
                  Text(inr.format(due), style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: t.colorScheme.onPrimaryContainer)),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: due > 0 ? () => _payNext(context, ref, list) : null,
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Pay with UPI'),
                  ),
                  const SizedBox(height: 4),
                  Text('Set up AutoPay so you never miss a due date.', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onPrimaryContainer)),
                ]),
              ),
            ),
            const SectionHeader('History'),
            for (final i in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(i.number),
                  subtitle: Text('${i.period} · due ${dayFmt.format(i.dueDate)}'),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(inr.format(i.total), style: t.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    StatusPill(i.status),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  static const categories = {
    'it': ('IT and Wi-Fi', Icons.wifi),
    'housekeeping': ('Housekeeping', Icons.cleaning_services_outlined),
    'furniture': ('Furniture', Icons.chair_outlined),
    'parking': ('Parking', Icons.local_parking_outlined),
    'id_card': ('ID or access card', Icons.badge_outlined),
    'extra_seat': ('Extra seat', Icons.event_seat_outlined),
    'other': ('Something else', Icons.help_outline),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Requests')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newRequest(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New request'),
      ),
      body: AsyncView(
        value: ref.watch(requestsProvider),
        onRetry: () => ref.invalidate(requestsProvider),
        data: (list) => list.isEmpty
            ? const EmptyState(icon: Icons.support_agent_outlined, title: 'Need anything?', message: 'Raise a request and the centre team will pick it up.')
            : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
                for (final r in list)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: Icon(categories[r.category]?.$2 ?? Icons.help_outline),
                      title: Text(r.title),
                      subtitle: Text('${categories[r.category]?.$1 ?? r.category} · ${dayFmt.format(r.createdAt)}'),
                      trailing: StatusPill(r.status),
                    ),
                  ),
              ]),
      ),
    );
  }

  Future<void> _newRequest(BuildContext context, WidgetRef ref) async {
    String category = 'it';
    final title = TextEditingController();
    final details = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(ctx).bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('What do you need?', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in categories.entries)
                ChoiceChip(avatar: Icon(e.value.$2, size: 18), label: Text(e.value.$1), selected: category == e.key, onSelected: (_) => set(() => category = e.key)),
            ]),
            const SizedBox(height: 12),
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Short title')),
            const SizedBox(height: 12),
            TextField(controller: details, maxLines: 3, decoration: const InputDecoration(labelText: 'Details (optional)')),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx, title.text.trim().isNotEmpty), child: const Text('Send request')),
          ]),
        ),
      ),
    );
    if (ok == true) {
      await ref.read(repositoryProvider).raiseRequest(category, title.text.trim(), details.text.trim());
      ref.invalidate(requestsProvider);
    }
  }
}

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(accountStatusProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: const Text('Member'),
            subtitle: const Text('Sign-in with phone OTP comes with the live database'),
            trailing: status == null ? null : StatusPill(status.name),
          ),
        ),
        const SectionHeader('Membership'),
        const Card(child: ListTile(leading: Icon(Icons.description_outlined), title: Text('My agreement'), subtitle: Text('View and download your signed agreement'))),
        const SizedBox(height: 8),
        const Card(child: ListTile(leading: Icon(Icons.verified_user_outlined), title: Text('KYC documents'), subtitle: Text('PAN, Aadhaar, GST'))),
        const SizedBox(height: 8),
        const Card(child: ListTile(leading: Icon(Icons.person_add_alt_outlined), title: Text('Invite a visitor'), subtitle: Text('Send a gate pass by WhatsApp'))),
        const SectionHeader('Switch view (for testing)'),
        _AreaSwitcher(),
      ]),
    );
  }
}

class _AreaSwitcher extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final area = ref.watch(areaProvider);
    return SegmentedButton<AppArea>(
      segments: const [
        ButtonSegment(value: AppArea.member, label: Text('Member'), icon: Icon(Icons.person_outline)),
        ButtonSegment(value: AppArea.admin, label: Text('Admin'), icon: Icon(Icons.admin_panel_settings_outlined)),
        ButtonSegment(value: AppArea.partner, label: Text('Partner'), icon: Icon(Icons.handshake_outlined)),
      ],
      selected: {area},
      onSelectionChanged: (s) {
        ref.read(areaProvider.notifier).set(s.first);
        context.go(switch (s.first) { AppArea.member => '/', AppArea.admin => '/admin', AppArea.partner => '/partner' });
      },
    );
  }
}

Future<void> _payNext(BuildContext context, WidgetRef ref, List<Invoice> list) async {
  final open = list.where((i) => i.status != 'paid' && i.id.isNotEmpty).toList();
  if (open.isEmpty) return;
  try {
    final url = await ref.read(repositoryProvider).payInvoice(open.first.id);
    await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment is not available right now. Please try again.')));
    }
  }
}
