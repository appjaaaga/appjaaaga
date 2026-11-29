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
  Future<List<Invoice>> myInvoices();
  Future<Uri> payInvoice(String invoiceId);
  Future<List<ServiceRequest>> myRequests();
  Future<void> raiseRequest(String category, String title, String details);
  Future<AccountStatus> myAccountStatus();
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
  Future<Uri> payInvoice(String invoiceId) async {
    final res = await _db.functions.invoke('payment-link', body: {'invoice_id': invoiceId});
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
  Future<Uri> payInvoice(String invoiceId) => throw UnsupportedError('Payments need the live backend');

  @override
  Future<List<ServiceRequest>> myRequests() async => List.unmodifiable(_requests);

  @override
  Future<void> raiseRequest(String category, String title, String details) async {
    _requests.insert(0, ServiceRequest(title: title, category: category, status: 'open', createdAt: DateTime.now()));
  }

  @override
  Future<AccountStatus> myAccountStatus() async => AccountStatus.active;
}
