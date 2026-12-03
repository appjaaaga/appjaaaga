import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Everything the UI needs from the back end. Two implementations:
/// [SupabaseRepository] for real data and [DemoRepository] for design work
/// and tests (used automatically when no Supabase keys are configured).
abstract class Repository {
  Future<List<Centre>> centres();
  Future<List<Space>> spaces(String centreId);
  Future<void> requestTour(TourRequest req);
  Future<List<Booking>> myBookings();
  /// Bookings that start on the given local day, across the centres the caller can see (staff only).
  Future<List<Booking>> bookingsOnDay(DateTime day);
  Future<List<Invoice>> myInvoices();
  Future<Uri> payInvoices(List<String> invoiceIds);
  /// Asks Cashfree for the status of open payment links and records paid ones. Returns how many payments were recorded.
  Future<int> syncPayments();
  /// Books a space and issues an invoice to pay later. Returns the invoice number.
  Future<String> bookWithInvoice({required String spaceId, required DateTime startsAt, required DateTime endsAt});
  Future<List<ServiceRequest>> myRequests();
  Future<void> raiseRequest(String category, String title, String details);
  Future<AccountStatus> myAccountStatus();

  // Staff desk: manual agreement process and KYC checks.
  Future<List<StaffAgreement>> staffAgreements();
  Future<void> markAgreementEmailed(String agreementId);
  Future<void> markHardCopyGiven(String agreementId);
  Future<List<KycItem>> pendingKyc();
  /// Members with unpaid invoices past due, worst first (staff only).
  Future<List<OverdueMember>> overdueMembers();
  Future<void> verifyKyc(String kycId);
  Future<void> uploadAnnexure(String agreementId, String fileName, Uint8List bytes);

  // Member's own KYC and agreement progress (Profile screen).
  Future<List<MyKycDoc>> myKyc();
  Future<MyAgreement?> myAgreement();
}

class SupabaseRepository implements Repository {
  SupabaseRepository(this._db);
  final SupabaseClient _db;

  String? get _uid => _db.auth.currentUser?.id;

  @override
  Future<List<Centre>> centres() async {
    final rows = await _db.from('centres').select().eq('is_published', true).order('name');
    final occ = await _db.from('centre_occupancy').select();
    final byId = {for (final o in occ) o['centre_id'] as String: o};
    return rows.map((r) {
      final c = Centre.fromRow(r);
      final o = byId[c.id];
      return Centre(
        id: c.id,
        code: c.code,
        name: c.name,
        city: c.city,
        address: c.address,
        amenities: c.amenities,
        photo: c.photo,
        seatsTotal: (o?['seats_total'] as num?)?.toInt() ?? 0,
        seatsAvailable: (o?['seats_available'] as num?)?.toInt() ?? 0,
      );
    }).toList();
  }

  @override
  Future<List<Space>> spaces(String centreId) async {
    final rows = await _db
        .from('spaces')
        .select('id, centre_id, name, capacity, status, features, space_types(kind), centre_id')
        .eq('centre_id', centreId)
        .eq('is_bookable_online', true);
    final rates = await _db.from('rate_cards').select('space_type_id, period, member_price, space_types(kind)');
    return rows.map((r) {
      final kind = SpaceKind.fromDb(r['space_types']['kind'] as String);
      final rate = rates.where((x) => x['space_types']['kind'] == kind.dbValue).firstOrNull;
      return Space(
        id: r['id'] as String,
        centreId: r['centre_id'] as String,
        name: r['name'] as String,
        kind: kind,
        capacity: r['capacity'] as int,
        priceFrom: (rate?['member_price'] as num?)?.toDouble() ?? 0,
        pricePeriod: rate?['period'] as String? ?? 'month',
        features: List<String>.from(r['features'] ?? const []),
        available: r['status'] == 'available',
      );
    }).toList();
  }

  @override
  Future<void> requestTour(TourRequest req) async {
    final lead = await _db
        .from('leads')
        .insert({
          'centre_id': req.centreId,
          'profile_id': _uid,
          'name': req.name,
          'phone': req.phone,
          'email': req.email,
          'team_size': req.teamSize,
          'interest': req.interest?.dbValue,
          'source': 'app',
          'stage': 'tour_booked',
        })
        .select('id')
        .single();
    await _db.from('tours').insert({
      'lead_id': lead['id'],
      'centre_id': req.centreId,
      'scheduled_at': req.when.toUtc().toIso8601String(),
    });
  }

  @override
  Future<List<Booking>> bookingsOnDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day).toUtc();
    final end = start.add(const Duration(days: 1));
    final rows = await _db
        .from('bookings')
        .select('id, starts_at, ends_at, status, spaces(name), centres(name), profiles(full_name)')
        .gte('starts_at', start.toIso8601String())
        .lt('starts_at', end.toIso8601String())
        .order('starts_at');
    return rows
        .map((r) => Booking(
              id: r['id'] as String,
              spaceName: r['spaces']?['name'] as String? ?? '',
              centreName: r['centres']?['name'] as String? ?? '',
              startsAt: DateTime.parse(r['starts_at'] as String).toLocal(),
              endsAt: DateTime.parse(r['ends_at'] as String).toLocal(),
              status: r['status'] as String,
              memberName: r['profiles']?['full_name'] as String? ?? 'Member',
            ))
        .toList();
  }

  @override
  Future<List<Booking>> myBookings() async {
    final rows = await _db
        .from('bookings')
        .select('id, starts_at, ends_at, status, spaces(name), centres(name)')
        .eq('profile_id', _uid!)
        .order('starts_at', ascending: false)
        .limit(50);
    return rows
        .map((r) => Booking(
              id: r['id'] as String,
              spaceName: r['spaces']['name'] as String,
              centreName: r['centres']['name'] as String,
              startsAt: DateTime.parse(r['starts_at'] as String).toLocal(),
              endsAt: DateTime.parse(r['ends_at'] as String).toLocal(),
              status: r['status'] as String,
            ))
        .toList();
  }

  @override
  Future<String> bookWithInvoice({required String spaceId, required DateTime startsAt, required DateTime endsAt}) async {
    final number = await _db.rpc('create_booking_invoice', params: {
      'p_space': spaceId,
      'p_starts': startsAt.toUtc().toIso8601String(),
      'p_ends': endsAt.toUtc().toIso8601String(),
    });
    return number as String;
  }

  @override
  Future<int> syncPayments() async {
    final res = await _db.functions.invoke('payment-sync');
    return ((res.data as Map)['updated'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<Uri> payInvoices(List<String> invoiceIds) async {
    final res = await _db.functions.invoke('payment-link', body: {'invoice_ids': invoiceIds});
    final url = (res.data as Map)['link_url'] as String;
    return Uri.parse(url);
  }

  @override
  Future<List<Invoice>> myInvoices() async {
    final rows = await _db.from('invoices').select().eq('profile_id', _uid!).order('issue_date', ascending: false);
    return rows
        .map((r) => Invoice(
              id: r['id'] as String,
              number: r['number'] as String,
              period: '${r['period_start'] ?? r['issue_date']}',
              total: (r['total'] as num).toDouble(),
              dueDate: DateTime.parse(r['due_date'] as String),
              status: r['status'] as String,
            ))
        .toList();
  }

  @override
  Future<List<ServiceRequest>> myRequests() async {
    final rows = await _db.from('service_requests').select().eq('profile_id', _uid!).order('created_at', ascending: false);
    return rows
        .map((r) => ServiceRequest(
              title: r['title'] as String,
              category: r['category'] as String,
              status: r['status'] as String,
              createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
            ))
        .toList();
  }

  @override
  Future<void> raiseRequest(String category, String title, String details) async {
    final p = await _db.from('bookings').select('centre_id').eq('profile_id', _uid!).limit(1).maybeSingle();
    await _db.from('service_requests').insert({
      'profile_id': _uid,
      'centre_id': p?['centre_id'],
      'category': category,
      'title': title,
      'details': details,
    });
  }

  @override
  Future<AccountStatus> myAccountStatus() async {
    final r = await _db.from('profiles').select('account_status').eq('id', _uid!).single();
    return AccountStatus.values.byName(r['account_status'] as String);
  }

  @override
  Future<List<MyKycDoc>> myKyc() async {
    final rows = await _db.from('kyc_documents').select('doc_type, verified_at').eq('profile_id', _uid!).order('created_at');
    return rows
        .map((r) => MyKycDoc(
              docType: r['doc_type'] as String,
              verifiedAt: r['verified_at'] == null ? null : DateTime.parse(r['verified_at'] as String).toLocal(),
            ))
        .toList();
  }

  @override
  Future<MyAgreement?> myAgreement() async {
    final rows = await _db
        .from('agreements')
        .select('status, email_sent_at, hard_copy_given_at')
        .eq('profile_id', _uid!)
        .order('created_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return MyAgreement(
      status: r['status'] as String,
      emailSentAt: r['email_sent_at'] == null ? null : DateTime.parse(r['email_sent_at'] as String).toLocal(),
      hardCopyGivenAt: r['hard_copy_given_at'] == null ? null : DateTime.parse(r['hard_copy_given_at'] as String).toLocal(),
    );
  }

  @override
  Future<List<StaffAgreement>> staffAgreements() async {
    final rows = await _db
        .from('agreements')
        .select('id, status, monthly_fee, email_sent_at, hard_copy_given_at, annexure_paths, profiles(full_name)')
        .order('created_at', ascending: false);
    return rows
        .map((r) => StaffAgreement(
              id: r['id'] as String,
              memberName: (r['profiles'] as Map?)?['full_name'] as String? ?? 'Member',
              status: r['status'] as String,
              monthlyFee: (r['monthly_fee'] as num).toDouble(),
              emailSentAt: r['email_sent_at'] == null ? null : DateTime.parse(r['email_sent_at'] as String).toLocal(),
              hardCopyGivenAt: r['hard_copy_given_at'] == null ? null : DateTime.parse(r['hard_copy_given_at'] as String).toLocal(),
              annexureCount: (r['annexure_paths'] as List?)?.length ?? 0,
            ))
        .toList();
  }

  @override
  Future<void> markAgreementEmailed(String agreementId) async {
    await _db.from('agreements').update({'email_sent_at': DateTime.now().toUtc().toIso8601String()}).eq('id', agreementId);
  }

  @override
  Future<void> markHardCopyGiven(String agreementId) async {
    await _db.from('agreements').update({'hard_copy_given_at': DateTime.now().toUtc().toIso8601String()}).eq('id', agreementId);
  }

  @override
  Future<List<OverdueMember>> overdueMembers() async {
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    final rows = await _db
        .from('invoices')
        .select('profile_id, total, amount_paid, due_date, profiles(full_name, phone)')
        .inFilter('status', ['issued', 'partially_paid', 'overdue'])
        .lt('due_date', todayDay.toIso8601String().substring(0, 10));
    final byMember = <String, ({String name, String phone, double due, int late})>{};
    for (final r in rows) {
      final profile = r['profiles'] as Map?;
      final due = (r['total'] as num).toDouble() - (r['amount_paid'] as num).toDouble();
      final dueDate = DateTime.parse(r['due_date'] as String);
      final late = todayDay.difference(DateTime(dueDate.year, dueDate.month, dueDate.day)).inDays;
      final id = r['profile_id'] as String;
      final prev = byMember[id];
      byMember[id] = (
        name: profile?['full_name'] as String? ?? 'Member',
        phone: profile?['phone'] as String? ?? '',
        due: (prev?.due ?? 0) + due,
        late: prev == null || late > prev.late ? late : prev.late,
      );
    }
    final list = byMember.values
        .map((m) => OverdueMember(memberName: m.name, phone: m.phone, amountDue: m.due, daysLate: m.late))
        .toList()
      ..sort((a, b) => b.daysLate.compareTo(a.daysLate));
    return list;
  }

  @override
  Future<List<KycItem>> pendingKyc() async {
    // kyc_documents has two foreign keys to profiles (member and verifier), so name the member one.
    final rows = await _db.from('kyc_documents').select('id, doc_type, profiles!kyc_documents_profile_id_fkey(full_name)').isFilter('verified_at', null).order('created_at');
    return rows
        .map((r) => KycItem(
              id: r['id'] as String,
              memberName: (r['profiles'] as Map?)?['full_name'] as String? ?? 'Member',
              docType: r['doc_type'] as String,
            ))
        .toList();
  }

  @override
  Future<void> verifyKyc(String kycId) async {
    await _db.from('kyc_documents').update({
      'verified_at': DateTime.now().toUtc().toIso8601String(),
      'verified_by': _uid,
    }).eq('id', kycId);
  }

  @override
  Future<void> uploadAnnexure(String agreementId, String fileName, Uint8List bytes) async {
    final path = 'annexures/$agreementId/${DateTime.now().millisecondsSinceEpoch}_$fileName';
    await _db.storage.from('agreements').uploadBinary(path, bytes);
    final row = await _db.from('agreements').select('annexure_paths').eq('id', agreementId).single();
    final current = (row['annexure_paths'] as List?)?.cast<String>() ?? <String>[];
    await _db.from('agreements').update({'annexure_paths': [...current, path]}).eq('id', agreementId);
  }
}

/// Sample data so every screen can be designed and tested before real
/// centres are loaded. Names are placeholders, not real JAAAGA centres.
class DemoRepository implements Repository {
  final _requests = <ServiceRequest>[
    ServiceRequest(title: 'Wi-Fi slow at desk 14', category: 'it', status: 'resolved', createdAt: DateTime.now().subtract(const Duration(days: 3))),
  ];

  static const _centres = [
    Centre(
      id: 'c1', code: 'JAG-01', name: 'JAAAGA Centre 1', city: 'Sample city', address: 'Address to be added',
      amenities: ['Wi-Fi', 'Power backup', 'Parking', 'Cafeteria', 'Reception'], photo: '', seatsTotal: 120, seatsAvailable: 18,
    ),
    Centre(
      id: 'c2', code: 'JAG-02', name: 'JAAAGA Centre 2', city: 'Sample city', address: 'Address to be added',
      amenities: ['Wi-Fi', 'Power backup', 'Banquet hall', 'Training room'], photo: '', seatsTotal: 80, seatsAvailable: 9,
    ),
    Centre(
      id: 'c3', code: 'JAG-03', name: 'JAAAGA Centre 3', city: 'Sample city', address: 'Address to be added',
      amenities: ['Wi-Fi', 'Lift', 'Meeting rooms'], photo: '', seatsTotal: 60, seatsAvailable: 0,
    ),
  ];

  @override
  Future<List<Centre>> centres() async => _centres;

  @override
  Future<List<Space>> spaces(String centreId) async => [
        Space(id: '$centreId-cab', centreId: centreId, name: 'Private cabin (4 seats)', kind: SpaceKind.privateCabin, capacity: 4, priceFrom: 0, pricePeriod: 'month', features: ['Lockable', 'Window']),
        Space(id: '$centreId-dd', centreId: centreId, name: 'Dedicated desk', kind: SpaceKind.dedicatedDesk, capacity: 1, priceFrom: 0, pricePeriod: 'month', features: ['Locker']),
        Space(id: '$centreId-hd', centreId: centreId, name: 'Day pass', kind: SpaceKind.hotDesk, capacity: 1, priceFrom: 0, pricePeriod: 'day'),
        Space(id: '$centreId-mr', centreId: centreId, name: 'Meeting room (6)', kind: SpaceKind.meetingRoom, capacity: 6, priceFrom: 0, pricePeriod: 'hour', features: ['TV screen', 'Whiteboard']),
        Space(id: '$centreId-cr', centreId: centreId, name: 'Conference room (12)', kind: SpaceKind.conferenceRoom, capacity: 12, priceFrom: 0, pricePeriod: 'hour', features: ['Projector', 'Video call kit']),
        Space(id: '$centreId-tr', centreId: centreId, name: 'Training room (30)', kind: SpaceKind.trainingRoom, capacity: 30, priceFrom: 0, pricePeriod: 'half_day'),
        Space(id: '$centreId-bh', centreId: centreId, name: 'Banquet hall (120)', kind: SpaceKind.banquetHall, capacity: 120, priceFrom: 0, pricePeriod: 'block_4h'),
      ];

  @override
  Future<void> requestTour(TourRequest req) async {}

  @override
  Future<List<Booking>> bookingsOnDay(DateTime day) async => const [];

  @override
  Future<List<Booking>> myBookings() async {
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day, 11);
    return [
      Booking(id: 'b1', spaceName: 'Meeting room (6)', centreName: 'JAAAGA Centre 1', startsAt: d.add(const Duration(days: 1)), endsAt: d.add(const Duration(days: 1, hours: 1)), status: 'confirmed'),
      Booking(id: 'b2', spaceName: 'Conference room (12)', centreName: 'JAAAGA Centre 1', startsAt: d.subtract(const Duration(days: 4)), endsAt: d.subtract(const Duration(days: 4, hours: -2)), status: 'completed'),
    ];
  }

  @override
  Future<List<Invoice>> myInvoices() async {
    final now = DateTime.now();
    return [
      Invoice(id: 'demo-42', number: 'JAG/${now.year}/000042', period: 'This month', total: 0, dueDate: DateTime(now.year, now.month, 7), status: 'issued'),
      Invoice(id: 'demo-31', number: 'JAG/${now.year}/000031', period: 'Last month', total: 0, dueDate: DateTime(now.year, now.month - 1, 7), status: 'paid'),
    ];
  }

  @override
  Future<Uri> payInvoices(List<String> invoiceIds) => throw UnsupportedError('Payments need the live backend');

  @override
  Future<int> syncPayments() async => 0;

  @override
  Future<String> bookWithInvoice({required String spaceId, required DateTime startsAt, required DateTime endsAt}) => throw UnsupportedError('Booking needs the live backend');

  @override
  Future<List<ServiceRequest>> myRequests() async => List.unmodifiable(_requests);

  @override
  Future<void> raiseRequest(String category, String title, String details) async {
    _requests.insert(0, ServiceRequest(title: title, category: category, status: 'open', createdAt: DateTime.now()));
  }

  @override
  Future<AccountStatus> myAccountStatus() async => AccountStatus.active;

  @override
  Future<List<MyKycDoc>> myKyc() async => [
        MyKycDoc(docType: 'pan', verifiedAt: DateTime(2026, 11, 20)),
        const MyKycDoc(docType: 'aadhaar'),
      ];

  @override
  Future<MyAgreement?> myAgreement() async => const MyAgreement(status: 'draft');

  final _agreements = <String, StaffAgreement>{
    'demo-a1': StaffAgreement(id: 'demo-a1', memberName: 'Sample Member A', status: 'draft', monthlyFee: 12000),
    'demo-a2': StaffAgreement(id: 'demo-a2', memberName: 'Sample Member B', status: 'sent', monthlyFee: 8000, emailSentAt: DateTime(2026, 11, 28)),
  };
  final _kyc = <String, KycItem>{
    'demo-k1': const KycItem(id: 'demo-k1', memberName: 'Sample Member A', docType: 'aadhaar'),
    'demo-k2': const KycItem(id: 'demo-k2', memberName: 'Sample Member A', docType: 'pan'),
  };

  @override
  Future<List<StaffAgreement>> staffAgreements() async => _agreements.values.toList();

  @override
  Future<void> markAgreementEmailed(String agreementId) async {
    final a = _agreements[agreementId];
    if (a != null) _agreements[agreementId] = StaffAgreement(id: a.id, memberName: a.memberName, status: a.status, monthlyFee: a.monthlyFee, emailSentAt: DateTime.now(), hardCopyGivenAt: a.hardCopyGivenAt, annexureCount: a.annexureCount);
  }

  @override
  Future<void> markHardCopyGiven(String agreementId) async {
    final a = _agreements[agreementId];
    if (a != null) _agreements[agreementId] = StaffAgreement(id: a.id, memberName: a.memberName, status: a.status, monthlyFee: a.monthlyFee, emailSentAt: a.emailSentAt, hardCopyGivenAt: DateTime.now(), annexureCount: a.annexureCount);
  }

  @override
  Future<List<KycItem>> pendingKyc() async => _kyc.values.toList();

  @override
  Future<List<OverdueMember>> overdueMembers() async => const [];

  @override
  Future<void> verifyKyc(String kycId) async => _kyc.remove(kycId);

  @override
  Future<void> uploadAnnexure(String agreementId, String fileName, Uint8List bytes) async {
    final a = _agreements[agreementId];
    if (a != null) {
      _agreements[agreementId] = StaffAgreement(id: a.id, memberName: a.memberName, status: a.status, monthlyFee: a.monthlyFee, emailSentAt: a.emailSentAt, hardCopyGivenAt: a.hardCopyGivenAt, annexureCount: a.annexureCount + 1);
    }
  }
}
