import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/providers.dart';

/// Staff desk for the manual agreement process: check KYC, mark the agreement
/// as emailed, and mark when the hard copy was handed over.
/// Supabase Free plan allows 50 MB per file; we keep annexures well below that.
const int maxAnnexureBytes = 10 * 1024 * 1024;

class AgreementsScreen extends ConsumerWidget {
  const AgreementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agreements = ref.watch(staffAgreementsProvider);
    final kyc = ref.watch(pendingKycProvider);
    final fmt = DateFormat('d MMM, h:mm a');

    return Scaffold(
      appBar: AppBar(title: const Text('Agreements and KYC')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('KYC to check', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        kyc.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('Could not load KYC: $e'),
          data: (items) => items.isEmpty
              ? const Text('No pending KYC documents.')
              : Column(children: [
                  for (final k in items)
                    Card(
                      child: ListTile(
                        title: Text('${k.memberName}: ${k.docType.toUpperCase()}'),
                        trailing: FilledButton(
                          onPressed: () async {
                            await ref.read(repositoryProvider).verifyKyc(k.id);
                            ref.invalidate(pendingKycProvider);
                          },
                          child: const Text('Mark verified'),
                        ),
                      ),
                    ),
                ]),
        ),
        const SizedBox(height: 24),
        const Text('Agreements', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        agreements.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('Could not load agreements: $e'),
          data: (items) => items.isEmpty
              ? const Text('No agreements yet.')
              : Column(children: [
                  for (final a in items)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(a.memberName, style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('Status: ${a.status}  •  Annexures: ${a.annexureCount}'),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            OutlinedButton(
                              onPressed: a.emailSentAt != null
                                  ? null
                                  : () async {
                                      await ref.read(repositoryProvider).markAgreementEmailed(a.id);
                                      ref.invalidate(staffAgreementsProvider);
                                    },
                              child: Text(a.emailSentAt == null ? 'Mark emailed' : 'Emailed ${fmt.format(a.emailSentAt!)}'),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.attach_file, size: 18),
                              label: const Text('Add annexure'),
                              onPressed: () async {
                                final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png']);
                                if (picked.isEmpty) return;
                                final file = picked.first;
                                final Uint8List bytes = await file.readAsBytes();
                                if (bytes.length > maxAnnexureBytes) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('File is larger than 10 MB. Please upload a smaller scan.')));
                                  }
                                  return;
                                }
                                await ref.read(repositoryProvider).uploadAnnexure(a.id, file.name, bytes);
                                ref.invalidate(staffAgreementsProvider);
                              },
                            ),
                            OutlinedButton(
                              onPressed: a.hardCopyGivenAt != null
                                  ? null
                                  : () async {
                                      await ref.read(repositoryProvider).markHardCopyGiven(a.id);
                                      ref.invalidate(staffAgreementsProvider);
                                    },
                              child: Text(a.hardCopyGivenAt == null ? 'Mark hard copy given' : 'Hard copy ${fmt.format(a.hardCopyGivenAt!)}'),
                            ),
                          ]),
                        ]),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}
