import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

/// Step 2 of the member journey: book an office tour. Creates a lead + tour.
class TourScreen extends ConsumerStatefulWidget {
  const TourScreen({super.key, this.centreId, this.interest});
  final String? centreId;
  final SpaceKind? interest;

  @override
  ConsumerState<TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends ConsumerState<TourScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _team = TextEditingController();
  String? _centreId;
  SpaceKind? _interest;
  DateTime? _day;
  TimeOfDay? _slot;
  bool _saving = false;

  static const _slots = [TimeOfDay(hour: 10, minute: 0), TimeOfDay(hour: 11, minute: 30), TimeOfDay(hour: 14, minute: 0), TimeOfDay(hour: 15, minute: 30), TimeOfDay(hour: 17, minute: 0)];

  @override
  void initState() {
    super.initState();
    _centreId = widget.centreId;
    _interest = widget.interest;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _team]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_day == null || _slot == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pick a day and a time for your tour.')));
      return;
    }
    setState(() => _saving = true);
    final when = DateTime(_day!.year, _day!.month, _day!.day, _slot!.hour, _slot!.minute);
    try {
      await ref.read(repositoryProvider).requestTour(TourRequest(
            centreId: _centreId!,
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            email: _email.text.trim().isEmpty ? null : _email.text.trim(),
            teamSize: int.tryParse(_team.text),
            interest: _interest,
            when: when,
          ));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline, size: 40),
          title: const Text('Tour booked'),
          content: Text('See you on ${dayFmt.format(when)} at ${timeFmt.format(when)}. We will confirm on WhatsApp and remind you 2 hours before.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
        ),
      );
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not book the tour. Please try again.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final centres = ref.watch(centresProvider).value ?? const <Centre>[];
    final t = Theme.of(context);
    final days = List.generate(7, (i) => DateUtils.dateOnly(DateTime.now()).add(Duration(days: i + 1)))
        .where((d) => d.weekday != DateTime.sunday)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Book a free tour')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<String>(
            initialValue: _centreId,
            decoration: const InputDecoration(labelText: 'Centre'),
            items: [for (final c in centres) DropdownMenuItem(value: c.id, child: Text('${c.name}, ${c.city}'))],
            onChanged: (v) => setState(() => _centreId = v),
            validator: (v) => v == null ? 'Choose a centre' : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<SpaceKind>(
            initialValue: _interest,
            decoration: const InputDecoration(labelText: 'Looking for (optional)'),
            items: [for (final k in SpaceKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
            onChanged: (v) => setState(() => _interest = v),
          ),
          const SizedBox(height: 20),
          Text('Day', style: t.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in days)
              ChoiceChip(label: Text(dayFmt.format(d)), selected: _day == d, onSelected: (_) => setState(() => _day = d)),
          ]),
          const SizedBox(height: 16),
          Text('Time', style: t.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in _slots)
              ChoiceChip(label: Text(s.format(context)), selected: _slot == s, onSelected: (_) => setState(() => _slot = s)),
          ]),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Your name'),
            textCapitalization: TextCapitalization.words,
            validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+91 '),
            keyboardType: TextInputType.phone,
            validator: (v) => RegExp(r'^[6-9]\d{9}$').hasMatch((v ?? '').replaceAll(' ', '')) ? null : 'Enter a 10-digit mobile number',
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _email, decoration: const InputDecoration(labelText: 'Email (optional)'), keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 12),
          TextFormField(controller: _team, decoration: const InputDecoration(labelText: 'Team size (optional)'), keyboardType: TextInputType.number),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: _saving ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Confirm tour'),
          ),
        ]),
      ),
    );
  }
}
