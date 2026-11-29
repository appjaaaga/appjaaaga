import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final dayFmt = DateFormat('EEE, d MMM');
final timeFmt = DateFormat('h:mm a');

String priceLabel(double amount, String period) {
  if (amount <= 0) return 'Price on request';
  const per = {'hour': '/hr', 'day': '/day', 'month': '/month', 'half_day': '/half day', 'block_4h': '/4 hrs', 'year': '/year'};
  return '${inr.format(amount)}${per[period] ?? ''} + GST';
}

/// Loading, error and data states for a FutureProvider, in one place.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        data: data,
        loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
        error: (e, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load',
          message: 'Check your connection and try again.',
          action: onRetry == null ? null : FilledButton.tonal(onPressed: onRetry, child: const Text('Try again')),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: t.colorScheme.outline),
          const SizedBox(height: 12),
          Text(title, style: t.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

/// Status shown with colour, icon and words so it never relies on colour alone.
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final (Color bg, Color fg, IconData icon, String label) = switch (status) {
      'paid' || 'confirmed' || 'resolved' || 'closed' || 'active' || 'completed' => (s.primaryContainer, s.onPrimaryContainer, Icons.check_circle_outline, _title(status)),
      'overdue' || 'blocked' || 'cancelled' => (s.errorContainer, s.onErrorContainer, Icons.error_outline, _title(status)),
      'restricted' || 'issued' || 'held' || 'pending' => (s.tertiaryContainer, s.onTertiaryContainer, Icons.schedule, status == 'issued' ? 'Due' : _title(status)),
      _ => (s.surfaceContainerHighest, s.onSurfaceVariant, Icons.radio_button_unchecked, _title(status.replaceAll('_', ' '))),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: fg),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg)),
      ]),
    );
  }

  static String _title(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
          ?trailing,
        ]),
      );
}

/// A big number with a label, for dashboards.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.note, this.icon});
  final String label;
  final String value;
  final String? note;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (icon != null) ...[Icon(icon, size: 18, color: t.colorScheme.primary), const SizedBox(width: 6)],
            Expanded(child: Text(label, style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant))),
          ]),
          const SizedBox(height: 8),
          Text(value, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          if (note != null) Text(note!, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
