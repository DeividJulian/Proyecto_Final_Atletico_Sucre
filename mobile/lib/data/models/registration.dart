// Data the family types in the forms (sign-up, another child, my data). toJson gives the API's field names.
import '../../core/api_client.dart';
import '../../core/validators.dart';

String? _orNull(String value) => value.trim().isEmpty ? null : value.trim();

/// The guardian (acudiente): also the account, whose login is [phone].
class GuardianData {
  GuardianData({
    this.firstNames = '',
    this.lastNames = '',
    this.documentType = 'CC',
    this.documentNumber = '',
    this.phone = '',
    this.altPhone = '',
    this.address = '',
    this.neighborhood = '',
    this.city = 'Ipiales',
    this.relationship,
  });

  String firstNames;
  String lastNames;
  String documentType;
  String documentNumber;
  String phone;
  String altPhone;
  String address;
  String neighborhood;
  String city;
  String? relationship;

  factory GuardianData.fromJson(Map<String, dynamic> json) => GuardianData(
        firstNames: json['first_names'] as String? ?? '',
        lastNames: json['last_names'] as String? ?? '',
        documentType: json['document_type'] as String? ?? 'CC',
        documentNumber: json['document_number'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        altPhone: json['alt_phone'] as String? ?? '',
        address: json['address'] as String? ?? '',
        neighborhood: json['neighborhood'] as String? ?? '',
        city: json['city'] as String? ?? 'Ipiales',
        relationship: json['relationship_to_player'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'first_names': firstNames.trim(),
        'last_names': lastNames.trim(),
        'document_type': documentType,
        'document_number': Validators.normalizeDocument(documentNumber),
        'phone': Validators.normalizePhone(phone),
        'alt_phone': altPhone.trim().isEmpty ? null : Validators.normalizePhone(altPhone),
        'address': address.trim(),
        'neighborhood': _orNull(neighborhood),
        'city': city.trim().isEmpty ? 'Ipiales' : city.trim(),
        'relationship_to_player': relationship,
      };

  /// What "Mis datos" may change (the document identifies the person and is not editable).
  Map<String, dynamic> toUpdateJson() => toJson()
    ..remove('document_type')
    ..remove('document_number');
}

/// One child (deportista) of the sign-up or "inscribir otro hijo".
class PlayerData {
  PlayerData({
    this.firstNames = '',
    this.lastNames = '',
    this.documentType = 'TI',
    this.documentNumber = '',
    this.birthDate,
    this.sex,
    this.schoolName = '',
    this.schoolShift,
    this.eps = '',
    this.bloodType,
    this.allergies = '',
    this.medicalNotes = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.jerseyNumber,
  });

  String firstNames;
  String lastNames;
  String documentType;
  String documentNumber;
  DateTime? birthDate;
  String? sex;
  String schoolName;
  String? schoolShift;
  String eps;
  String? bloodType;
  String allergies;
  String medicalNotes;
  String emergencyName;
  String emergencyPhone;
  int? jerseyNumber;

  /// Category of the jersey list (set by the selector); siblings in the same category can not repeat a number.
  int? jerseyCategoryId;

  /// A brother or sister usually shares last names, EPS and emergency contact.
  PlayerData siblingDraft() => PlayerData(
        lastNames: lastNames,
        eps: eps,
        emergencyName: emergencyName,
        emergencyPhone: emergencyPhone,
      );

  static String isoDate(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'first_names': firstNames.trim(),
        'last_names': lastNames.trim(),
        'document_type': documentType,
        'document_number': Validators.normalizeDocument(documentNumber),
        'birth_date': birthDate == null ? null : isoDate(birthDate!),
        'sex': sex,
        'school_name': schoolName.trim(),
        'school_shift': schoolShift,
        'eps': eps.trim(),
        'blood_type': bloodType,
        'allergies': _orNull(allergies),
        'medical_notes': _orNull(medicalNotes),
        'emergency_contact_name': emergencyName.trim(),
        'emergency_contact_phone': Validators.normalizePhone(emergencyPhone),
        'jersey_number': jerseyNumber,
      };
}

/// GET /public/jersey-numbers
class JerseyNumbers {
  const JerseyNumbers({required this.categoryId, required this.categoryName, required this.available});

  final int? categoryId;
  final String? categoryName;
  final List<int> available;

  factory JerseyNumbers.fromJson(Map<String, dynamic> json) => JerseyNumbers(
        categoryId: json['category_id'] as int?,
        categoryName: json['category_name'] as String?,
        available: (json['available'] as List<dynamic>).map((n) => n as int).toList(),
      );
}

/// Numbers that the other children of the same form already picked in [categoryId].
List<int> reservedBySiblings(List<PlayerData> children, PlayerData me) => [
      for (final other in children)
        if (!identical(other, me) &&
            other.jerseyNumber != null &&
            me.jerseyCategoryId != null &&
            other.jerseyCategoryId == me.jerseyCategoryId)
          other.jerseyNumber!,
    ];

/// The 409 the API answers when a number was taken a moment before by another family.
bool isJerseyConflict(Object error) =>
    error is ApiException && error.status == 409 && error.message.toLowerCase().contains('número');
