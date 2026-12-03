import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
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

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  /// Invoices the member ticked to pay together.
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    // Check Cashfree quietly when the page opens, so payments show up without a webhook.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPayments(silent: true));
  }

  Future<void> _refreshPayments({bool silent = false}) async {
    try {
      final recorded = await ref.read(repositoryProvider).syncPayments();
      if (!mounted) return;
      ref.invalidate(invoicesProvider);
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(recorded > 0 ? 'Payment recorded. Your invoices are updated.' : 'No new payments found yet.'),
        ));
      }
    } catch (_) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not check payments right now. Please try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Invoices and payments')),
      body: AsyncView(
        value: ref.watch(invoicesProvider),
        onRetry: () => ref.invalidate(invoicesProvider),
        data: (list) {
          final due = list.where((i) => i.status != 'paid').fold<double>(0, (s, i) => s + i.total);
          final selectedTotal = list
              .where((i) => _selected.contains(i.id))
              .fold<double>(0, (s, i) => s + i.total);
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
                  if (_selected.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: () => _payInvoices(context, ref, _selected.toList()),
                      icon: const Icon(Icons.checklist),
                      label: Text('Pay ${_selected.length} selected · ${inr.format(selectedTotal)}'),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text('Set up AutoPay so you never miss a due date.', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onPrimaryContainer)),
                ]),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _refreshPayments(),
                icon: const Icon(Icons.refresh),
                label: const Text('I have paid, refresh status'),
              ),
            ),
            const SectionHeader('History'),
            for (final i in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: i.status != 'paid' && i.id.isNotEmpty
                      ? Checkbox(
                          value: _selected.contains(i.id),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _selected.add(i.id);
                            } else {
                              _selected.remove(i.id);
                            }
                          }),
                        )
                      : const Icon(Icons.receipt_long_outlined),
                  title: Text(i.number),
                  subtitle: Text('${i.period} · due ${dayFmt.format(i.dueDate)}'),
                  onTap: i.status != 'paid' && i.id.isNotEmpty
                      ? () => _payInvoices(context, ref, [i.id])
                      : null,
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

String _kycText(AsyncValue<List<MyKycDoc>> async) {
  if (async.isLoading) return 'Loading…';
  if (async.hasError) return 'Could not load KYC status';
  final docs = async.value ?? const [];
  if (docs.isEmpty) return 'No documents uploaded yet';
  return docs.map((d) => '${d.docType.toUpperCase()}: ${d.verifiedAt == null ? 'pending check' : 'verified'}').join(' · ');
}

String _agreementText(AsyncValue<MyAgreement?> async) {
  if (async.isLoading) return 'Loading…';
  if (async.hasError) return 'Could not load agreement status';
  final a = async.value;
  if (a == null) return 'No agreement yet';
  final parts = <String>['Status: ${a.status}'];
  if (a.emailSentAt != null) parts.add('Emailed');
  if (a.hardCopyGivenAt != null) parts.add('Hard copy given');
  return parts.join(' · ');
}

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(accountStatusProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _SignInCard(status: status?.name),
        const SectionHeader('Membership'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('My agreement'),
            subtitle: Text(_agreementText(ref.watch(myAgreementProvider))),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('KYC documents'),
            subtitle: Text(_kycText(ref.watch(myKycProvider))),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_add_alt_outlined),
            title: const Text('Invite a visitor'),
            subtitle: const Text('Send a gate pass by WhatsApp'),
            onTap: () => _inviteVisitor(context),
          ),
        ),
        const SectionHeader('Switch view (for testing)'),
        _AreaSwitcher(),
      ]),
    );
  }
}

/// Email link sign-in: enter email, get a sign-in link, tap it in the email.
class _SignInCard extends ConsumerStatefulWidget {
  const _SignInCard({this.status});
  final String? status;

  @override
  ConsumerState<_SignInCard> createState() => _SignInCardState();
}

class _SignInCardState extends ConsumerState<_SignInCard> {
  final _email = TextEditingController();
  bool _linkSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'సరైన ఇమెయిల్ రాయండి');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Pin the return address: the live site lives under /appjaaaga/ on GitHub Pages.
      await Supabase.instance.client.auth.signInWithOtp(
        email: email,
        shouldCreateUser: true,
        emailRedirectTo: 'https://appjaaaga.github.io/appjaaaga/',
      );
      setState(() => _linkSent = true);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
    ref.invalidate(accountStatusProvider);
    setState(() {
      _linkSent = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!Env.hasSupabase) {
      return const Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text('Member'),
          subtitle: Text('Live database is not connected in this build'),
        ),
      );
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      return Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text(user.email ?? 'Member'),
          subtitle: Text(widget.status == null ? 'Signed in' : 'Account: ${widget.status}'),
          trailing: TextButton(onPressed: _busy ? null : _signOut, child: const Text('Sign out')),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Sign in', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(_linkSent
                ? 'Check your email and tap the sign-in link. Then reload this page.'
                : 'Enter your email. We will send you a sign-in link.'),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              enabled: !_linkSent && !_busy,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : (_linkSent ? () => setState(() => _linkSent = false) : _sendCode),
              child: Text(_linkSent ? 'Send again' : 'Send sign-in link'),
            ),
          ],
        ),
      ),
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

/// Opens WhatsApp with a ready-made gate pass message. The member picks the visitor's contact there.
Future<void> _inviteVisitor(BuildContext context) async {
  const message = 'Hi, I have invited you to JAAAGA. Please ask at reception for your gate pass when you arrive.';
  final url = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');
  try {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('WhatsApp could not be opened. Please try again.')));
    }
  }
}

Future<void> _payNext(BuildContext context, WidgetRef ref, List<Invoice> list) async {
  final open = list.where((i) => i.status != 'paid' && i.id.isNotEmpty).toList();
  if (open.isEmpty) return;
  await _payInvoices(context, ref, [open.first.id]);
}

/// Opens one Cashfree payment page for the given invoices.
Future<void> _payInvoices(BuildContext context, WidgetRef ref, List<String> invoiceIds) async {
  try {
    final url = await ref.read(repositoryProvider).payInvoices(invoiceIds);
    await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment is not available right now. Please try again.')));
    }
  }
}
