/// Plain data models mirroring the Supabase schema (supabase/migrations).
library;

enum SpaceKind {
  privateCabin('private_cabin', 'Private cabin'),
  dedicatedDesk('dedicated_desk', 'Dedicated desk'),
  hotDesk('hot_desk', 'Day pass'),
  meetingRoom('meeting_room', 'Meeting room'),
  conferenceRoom('conference_room', 'Conference room'),
  trainingRoom('training_room', 'Training room'),
  banquetHall('banquet_hall', 'Banquet hall'),
  virtualOffice('virtual_office', 'Virtual office');

  const SpaceKind(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static SpaceKind fromDb(String v) => values.firstWhere((k) => k.dbValue == v, orElse: () => hotDesk);

  /// Long-term products go through tour, quote and agreement; the rest book instantly.
  bool get needsApproval => this == privateCabin || this == banquetHall || this == virtualOffice;
}

class Centre {
  const Centre({
    required this.id,
    required this.code,
    required this.name,
    required this.city,
    required this.address,
    required this.amenities,
    required this.photo,
    this.seatsTotal = 0,
    this.seatsAvailable = 0,
  });

  final String id;
  final String code;
  final String name;
  final String city;
  final String address;
  final List<String> amenities;
  final String photo;
  final int seatsTotal;
  final int seatsAvailable;

  factory Centre.fromRow(Map<String, dynamic> r) => Centre(
        id: r['id'] as String,
        code: r['code'] as String,
        name: r['name'] as String,
        city: r['city'] as String,
        address: r['address'] as String,
        amenities: List<String>.from(r['amenities'] ?? const []),
        photo: (List<String>.from(r['photos'] ?? const [])).firstOrNull ?? '',
      );
}

class Space {
  const Space({
    required this.id,
    required this.centreId,
    required this.name,
    required this.kind,
    required this.capacity,
    required this.priceFrom,
    required this.pricePeriod,
    this.features = const [],
    this.available = true,
  });

  final String id;
  final String centreId;
  final String name;
  final SpaceKind kind;
  final int capacity;
  final double priceFrom; // member price, excl. GST
  final String pricePeriod; // hour, day, month ...
  final List<String> features;
  final bool available;
}

enum AccountStatus { active, restricted, blocked, exited }

class Booking {
  const Booking({
    required this.id,
    required this.spaceName,
    required this.centreName,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.memberName = '',
  });

  final String id;
  final String spaceName;
  final String centreName;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;
  /// Filled for staff views; empty for the member's own bookings.
  final String memberName;
}

class Invoice {
  const Invoice({
    this.id = '',
    required this.number,
    required this.period,
    required this.total,
    required this.dueDate,
    required this.status,
  });

  final String id;
  final String number;
  final String period;
  final double total;
  final DateTime dueDate;
  final String status; // issued, paid, overdue
}

class ServiceRequest {
  const ServiceRequest({required this.title, required this.category, required this.status, required this.createdAt});

  final String title;
  final String category;
  final String status;
  final DateTime createdAt;
}

class TourRequest {
  TourRequest({
    required this.centreId,
    required this.name,
    required this.phone,
    required this.when,
    this.email,
    this.teamSize,
    this.interest,
  });

  final String centreId;
  final String name;
  final String phone;
  final DateTime when;
  final String? email;
  final int? teamSize;
  final SpaceKind? interest;
}

/// A member's agreement as the staff desk sees it: the manual process
/// (email sent, hard copy handed over, annexures on file).
class StaffAgreement {
  const StaffAgreement({
    required this.id,
    required this.memberName,
    required this.status,
    required this.monthlyFee,
    this.emailSentAt,
    this.hardCopyGivenAt,
    this.annexureCount = 0,
  });

  final String id;
  final String memberName;
  final String status; // draft, sent, signed, active, ...
  final double monthlyFee;
  final DateTime? emailSentAt;
  final DateTime? hardCopyGivenAt;
  final int annexureCount;
}

/// A KYC document waiting for a staff member to check it.
/// A member with invoices past their due date, for the staff Collections list.
class OverdueMember {
  const OverdueMember({required this.memberName, required this.phone, required this.amountDue, required this.daysLate});

  final String memberName;
  final String phone; // may be empty
  final double amountDue;
  final int daysLate;
}

class KycItem {
  const KycItem({required this.id, required this.memberName, required this.docType});

  final String id;
  final String memberName;
  final String docType; // pan, aadhaar, gst, coi, other
}

/// One of the signed-in member's own KYC documents.
class MyKycDoc {
  const MyKycDoc({required this.docType, this.verifiedAt});

  final String docType;
  final DateTime? verifiedAt;
}

/// The signed-in member's own agreement progress.
class MyAgreement {
  const MyAgreement({required this.status, this.emailSentAt, this.hardCopyGivenAt});

  final String status;
  final DateTime? emailSentAt;
  final DateTime? hardCopyGivenAt;
}
