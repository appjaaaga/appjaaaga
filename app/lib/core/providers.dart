import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'env.dart';

final repositoryProvider = Provider<Repository>((ref) {
  if (Env.hasSupabase) return SupabaseRepository(Supabase.instance.client);
  return DemoRepository();
});

/// Which area of the product the signed-in person is using.
enum AppArea { member, admin, partner }

class AreaNotifier extends Notifier<AppArea> {
  @override
  AppArea build() => AppArea.member;
  void set(AppArea a) => state = a;
}

final areaProvider = NotifierProvider<AreaNotifier, AppArea>(AreaNotifier.new);

final centresProvider = FutureProvider((ref) => ref.watch(repositoryProvider).centres());
final spacesProvider = FutureProvider.family<List<Space>, String>((ref, id) => ref.watch(repositoryProvider).spaces(id));
final bookingsProvider = FutureProvider((ref) => ref.watch(repositoryProvider).myBookings());
final todayBookingsProvider = FutureProvider((ref) => ref.watch(repositoryProvider).bookingsOnDay(DateTime.now()));
final invoicesProvider = FutureProvider((ref) => ref.watch(repositoryProvider).myInvoices());
final requestsProvider = FutureProvider((ref) => ref.watch(repositoryProvider).myRequests());
final accountStatusProvider = FutureProvider((ref) => ref.watch(repositoryProvider).myAccountStatus());
final staffAgreementsProvider = FutureProvider((ref) => ref.watch(repositoryProvider).staffAgreements());
final pendingKycProvider = FutureProvider((ref) => ref.watch(repositoryProvider).pendingKyc());
final overdueMembersProvider = FutureProvider((ref) => ref.watch(repositoryProvider).overdueMembers());
final myKycProvider = FutureProvider((ref) => ref.watch(repositoryProvider).myKyc());
final myAgreementProvider = FutureProvider((ref) => ref.watch(repositoryProvider).myAgreement());
