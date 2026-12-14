import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

enum UserRole { member, foundation, admin }

extension UserRoleLabel on UserRole {
  String get label => switch (this) {
        UserRole.member => 'สมาชิกทั่วไป',
        UserRole.foundation => 'เจ้าหน้าที่มูลนิธิ',
        UserRole.admin => 'ผู้ดูแลระบบ',
      };

  static UserRole fromName(String? value) => switch (value) {
        'foundation' => UserRole.foundation,
        'admin' => UserRole.admin,
        _ => UserRole.member,
      };
}

enum AnimalType { dog, cat, other }

extension AnimalTypeLabel on AnimalType {
  String get label => switch (this) {
        AnimalType.dog => 'สุนัข',
        AnimalType.cat => 'แมว',
        AnimalType.other => 'อื่น ๆ',
      };

  static AnimalType fromName(String? value) => switch (value) {
        'cat' => AnimalType.cat,
        'other' => AnimalType.other,
        _ => AnimalType.dog,
      };
}

/// ระดับสภาพสัตว์ / ความเร่งด่วนตามสไลด์บทที่ 2.3 (กลุ่มสีเขียว / ส้ม / แดง)
/// แยก `injured` (บาดเจ็บ) และ `urgent` (ฉุกเฉิน) เพื่อรองรับตัวกรองดูเฉพาะฉุกเฉิน / บาดเจ็บ / ทั้งคู่
enum StrayStatus {
  /// สีเขียว: สภาพปกติ
  normal,

  /// สีส้ม: ขาดอาหารหรือมีภาวะทุพโภชนาการ
  malnourished,

  /// สีแดง: บาดเจ็บ (ส่งให้มูลนิธิใกล้สุดอัตโนมัติ)
  injured,

  /// สีแดงเข้ม: ฉุกเฉินเร่งด่วน (ส่งให้มูลนิธิใกล้สุดอัตโนมัติ)
  urgent,
}

extension StrayStatusLabel on StrayStatus {
  String get label => switch (this) {
        StrayStatus.normal => 'ปกติ',
        StrayStatus.malnourished => 'ขาดอาหาร/ทุพโภชนาการ',
        StrayStatus.injured => 'บาดเจ็บ',
        StrayStatus.urgent => 'ฉุกเฉิน',
      };

  String get shortLabel => switch (this) {
        StrayStatus.normal => 'ปกติ',
        StrayStatus.malnourished => 'ขาดอาหาร',
        StrayStatus.injured => 'บาดเจ็บ',
        StrayStatus.urgent => 'ฉุกเฉิน',
      };

  /// เคสกลุ่มสีแดง (บาดเจ็บ / ฉุกเฉิน) ที่ส่งต่อไปยังมูลนิธิที่ใกล้ที่สุดอัตโนมัติ
  bool get isRedCase =>
      this == StrayStatus.injured || this == StrayStatus.urgent;

  /// รองรับข้อมูลเดิมใน Firestore ('sick' -> malnourished)
  static StrayStatus fromName(String? value) => switch (value) {
        'malnourished' || 'sick' => StrayStatus.malnourished,
        'injured' => StrayStatus.injured,
        'urgent' => StrayStatus.urgent,
        _ => StrayStatus.normal,
      };
}

/// ตัวเลือกคุณลักษณะทางกายภาพมาตรฐานสำหรับระบบระบุอัตลักษณ์ (บทที่ 2.4)
/// และการกรองข้อมูล / Overlap Similarity (บทที่ 2.5)
class AnimalIdentityOptions {
  static const List<String> sexes = ['ผู้', 'เมีย', 'ไม่ทราบ'];
  static const List<String> bodySizes = ['เล็ก', 'กลาง', 'ใหญ่'];
  static const List<String> coatColors = [
    'น้ำตาล',
    'ดำ',
    'ขาว',
    'ส้ม',
    'เทา',
    'ขาว-ดำ',
    'สามสี',
    'ลายเสือ',
    'ครีม/ทอง',
  ];
  static const List<String> patterns = [
    'สีล้วน',
    'ลายจุด',
    'ลายทาง',
    'ด่าง',
    'ลายเสือ',
  ];
  static const List<String> furLengths = ['ขนสั้น', 'ขนปานกลาง', 'ขนยาว'];
  static const List<String> earTypes = ['หูตั้ง', 'หูพับ', 'หูตก'];
  static const List<String> tailTypes = ['หางยาวตรง', 'หางม้วน', 'หางสั้น/กุด'];
}

DateTime _parseDateTime(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
  return DateTime.now();
}

DateTime? _parseNullableDateTime(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

LatLng _parseLatLng(
  dynamic value, {
  double fallbackLat = 13.7554,
  double fallbackLng = 100.6174,
}) {
  if (value is GeoPoint) return LatLng(value.latitude, value.longitude);
  if (value is Map) {
    final lat = (value['lat'] ?? value['latitude']) as num?;
    final lng = (value['lng'] ?? value['longitude']) as num?;
    if (lat != null && lng != null) {
      return LatLng(lat.toDouble(), lng.toDouble());
    }
  }
  return LatLng(fallbackLat, fallbackLng);
}

/// UC1: ตำแหน่งสัตว์จรจัดที่ผู้ใช้แจ้ง (Collection: `stray_reports`)
/// รองรับ Crowdsourcing: การยืนยันข้อมูลและการปรับปรุงสถานะเคสร่วมกัน (บทที่ 2.1)
class StrayReport {
  StrayReport({
    required this.id,
    required this.type,
    required this.description,
    required this.status,
    required this.location,
    required this.reportedAt,
    this.symptoms = '',
    this.otherAnimalType = '',
    this.animalId = '',
    this.age = '',
    this.sex = 'ไม่ระบุ',
    this.bodySize = '',
    this.coatColor = '',
    this.pattern = '',
    this.furLength = '',
    this.earType = '',
    this.tailType = '',
    this.caseStatus = 'open', // 'open' | 'in_progress' | 'helped'
    this.confirmCount = 1,
    this.lastVerifiedAt,
    this.lastUpdatedByName = '',
    this.assignedFoundationId = '',
    this.assignedFoundationName = '',
    this.handledByUid = '',
    this.handledByName = '',
    this.caseNote = '',
    this.careOutcome = '', // '' | 'on_site' | 'at_foundation' | 'listed_for_adoption'
    this.adoptionId = '',
    this.image,
    this.images = const [],
    this.imageUrl,
    this.imageUrls = const [],
    this.reportedByUid = '',
    this.reportedByName = '',
    this.isSample = false,
  });

  final String id;
  final AnimalType type;
  final String description; // ลักษณะ เช่น "สีน้ำตาล"
  final String symptoms; // อาการเบื้องต้น
  final StrayStatus status;
  final LatLng location;
  final DateTime reportedAt;

  // คุณลักษณะทางกายภาพสำหรับ Attribute Filtering & Overlap Measure
  final String otherAnimalType;
  final String animalId;
  final String age;
  final String sex;
  final String bodySize;
  final String coatColor;
  final String pattern;
  final String furLength;
  final String earType;
  final String tailType;

  // Crowdsourcing Verification & Case Progress
  final String caseStatus; // 'open' | 'in_progress' | 'helped'
  final int confirmCount;
  final DateTime? lastVerifiedAt;
  final String lastUpdatedByName;

  // การส่งต่อและรับเคสโดยมูลนิธิ
  final String assignedFoundationId;
  final String assignedFoundationName;
  final String handledByUid;
  final String handledByName;
  final String caseNote;
  final String careOutcome; // '' | 'on_site' | 'at_foundation' | 'listed_for_adoption'
  final String adoptionId;

  final Uint8List? image;
  final List<Uint8List> images;
  final String? imageUrl;
  final List<String> imageUrls;
  final String reportedByUid;
  final String reportedByName;
  final bool isSample;

  Uint8List? get primaryImage =>
      image ?? (images.isNotEmpty ? images.first : null);

  String? get primaryImageUrl =>
      imageUrl ?? (imageUrls.isNotEmpty ? imageUrls.first : null);

  List<Uint8List> get allImages {
    if (images.isNotEmpty) return images;
    if (image != null) return [image!];
    return const [];
  }

  List<String> get allImageUrls {
    if (imageUrls.isNotEmpty) return imageUrls;
    if (imageUrl != null && imageUrl!.isNotEmpty) return [imageUrl!];
    return const [];
  }

  String get typeLabel =>
      type == AnimalType.other && otherAnimalType.trim().isNotEmpty
          ? otherAnimalType.trim()
          : type.label;

  String get title => 'พบ$typeLabel$description';

  bool get isHelped =>
      caseStatus == 'helped' ||
      caseStatus == 'resolved' ||
      caseStatus == 'closed';

  bool get isInProgress => caseStatus == 'in_progress';

  bool get isOpenCase => !isHelped && !isInProgress;

  String get caseStatusLabel {
    if (isHelped) return 'ช่วยเหลือแล้ว';
    if (isInProgress) return 'กำลังเข้าช่วยเหลือ';
    return 'รอการช่วยเหลือ';
  }

  bool get isAtFoundation =>
      careOutcome == 'at_foundation' || careOutcome == 'listed_for_adoption';

  bool get isListedForAdoption => careOutcome == 'listed_for_adoption';

  String get careOutcomeLabel => switch (careOutcome) {
        'listed_for_adoption' => 'อยู่ที่มูลนิธิ · ประกาศหาบ้านแล้ว',
        'at_foundation' => 'อยู่ที่มูลนิธิ (ยังไม่ประกาศหาบ้าน)',
        'on_site' => 'ดูแลในพื้นที่เดิม',
        _ => '',
      };

  StrayReport copyWith({
    StrayStatus? status,
    String? caseStatus,
    int? confirmCount,
    DateTime? lastVerifiedAt,
    String? lastUpdatedByName,
    String? assignedFoundationId,
    String? assignedFoundationName,
    String? handledByUid,
    String? handledByName,
    String? caseNote,
    String? careOutcome,
    String? adoptionId,
  }) =>
      StrayReport(
        id: id,
        type: type,
        otherAnimalType: otherAnimalType,
        description: description,
        symptoms: symptoms,
        status: status ?? this.status,
        location: location,
        reportedAt: reportedAt,
        animalId: animalId,
        age: age,
        sex: sex,
        bodySize: bodySize,
        coatColor: coatColor,
        pattern: pattern,
        furLength: furLength,
        earType: earType,
        tailType: tailType,
        caseStatus: caseStatus ?? this.caseStatus,
        confirmCount: confirmCount ?? this.confirmCount,
        lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
        lastUpdatedByName: lastUpdatedByName ?? this.lastUpdatedByName,
        assignedFoundationId:
            assignedFoundationId ?? this.assignedFoundationId,
        assignedFoundationName:
            assignedFoundationName ?? this.assignedFoundationName,
        handledByUid: handledByUid ?? this.handledByUid,
        handledByName: handledByName ?? this.handledByName,
        caseNote: caseNote ?? this.caseNote,
        careOutcome: careOutcome ?? this.careOutcome,
        adoptionId: adoptionId ?? this.adoptionId,
        image: image,
        images: images,
        imageUrl: imageUrl,
        imageUrls: imageUrls,
        reportedByUid: reportedByUid,
        reportedByName: reportedByName,
        isSample: isSample,
      );

  Map<String, dynamic> toMap() => {
        'type': type.name,
        if (otherAnimalType.isNotEmpty) 'otherAnimalType': otherAnimalType,
        'description': description,
        'symptoms': symptoms,
        'status': status.name,
        'location': GeoPoint(location.latitude, location.longitude),
        'reportedAt': Timestamp.fromDate(reportedAt),
        'animalId': animalId,
        if (age.isNotEmpty) 'age': age,
        'sex': sex,
        'bodySize': bodySize,
        'coatColor': coatColor,
        'pattern': pattern,
        if (furLength.isNotEmpty) 'furLength': furLength,
        if (earType.isNotEmpty) 'earType': earType,
        if (tailType.isNotEmpty) 'tailType': tailType,
        'caseStatus': caseStatus,
        'confirmCount': confirmCount,
        if (lastVerifiedAt != null)
          'lastVerifiedAt': Timestamp.fromDate(lastVerifiedAt!),
        'lastUpdatedByName': lastUpdatedByName,
        'assignedFoundationId': assignedFoundationId,
        'assignedFoundationName': assignedFoundationName,
        'handledByUid': handledByUid,
        'handledByName': handledByName,
        'caseNote': caseNote,
        if (careOutcome.isNotEmpty) 'careOutcome': careOutcome,
        if (adoptionId.isNotEmpty) 'adoptionId': adoptionId,
        'imageUrl': primaryImageUrl,
        'imageUrls': allImageUrls,
        'reportedByUid': reportedByUid,
        'reportedByName': reportedByName,
        'isSample': isSample,
      };

  factory StrayReport.fromMap(String id, Map<String, dynamic> map) {
    final rawUrls = map['imageUrls'];
    final urls = rawUrls is List
        ? [for (final u in rawUrls) if (u is String && u.isNotEmpty) u]
        : <String>[];
    final singleUrl = map['imageUrl'] as String?;
    return StrayReport(
      id: id,
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      otherAnimalType: (map['otherAnimalType'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      symptoms: (map['symptoms'] as String?) ?? '',
      status: StrayStatusLabel.fromName(map['status'] as String?),
      location: _parseLatLng(map['location']),
      reportedAt: _parseDateTime(map['reportedAt']),
      animalId: (map['animalId'] as String?) ?? '',
      age: (map['age'] as String?) ?? '',
      sex: (map['sex'] as String?) ?? 'ไม่ระบุ',
      bodySize: (map['bodySize'] as String?) ?? '',
      coatColor: (map['coatColor'] as String?) ?? '',
      pattern: (map['pattern'] as String?) ?? '',
      furLength: (map['furLength'] as String?) ?? '',
      earType: (map['earType'] as String?) ?? '',
      tailType: (map['tailType'] as String?) ?? '',
      caseStatus: (map['caseStatus'] as String?) ?? 'open',
      confirmCount: (map['confirmCount'] as num?)?.toInt() ?? 1,
      lastVerifiedAt: _parseNullableDateTime(map['lastVerifiedAt']),
      lastUpdatedByName: (map['lastUpdatedByName'] as String?) ?? '',
      assignedFoundationId: (map['assignedFoundationId'] as String?) ?? '',
      assignedFoundationName: (map['assignedFoundationName'] as String?) ?? '',
      handledByUid: (map['handledByUid'] as String?) ?? '',
      handledByName: (map['handledByName'] as String?) ?? '',
      caseNote: (map['caseNote'] as String?) ?? '',
      careOutcome: (map['careOutcome'] as String?) ?? '',
      adoptionId: (map['adoptionId'] as String?) ?? '',
      imageUrl: singleUrl ?? (urls.isNotEmpty ? urls.first : null),
      imageUrls: urls.isNotEmpty
          ? urls
          : (singleUrl != null && singleUrl.isNotEmpty ? [singleUrl] : const []),
      reportedByUid: (map['reportedByUid'] as String?) ?? '',
      reportedByName: (map['reportedByName'] as String?) ?? '',
      isSample: (map['isSample'] as bool?) ?? false,
    );
  }
}

/// UC2: ประกาศตามหาสัตว์หาย (Collection: `lost_pets`)
/// รองรับทั้งคุณลักษณะอัตลักษณ์เชิงหมวดหมู่ (บทที่ 2.4–2.5) และลายเซ็นภาพ
class LostPet {
  LostPet({
    required this.id,
    required this.name,
    required this.type,
    required this.breed,
    required this.lostAt,
    required this.lastSeenPlace,
    required this.contact,
    this.otherAnimalType = '',
    this.age = 'ไม่ระบุ',
    this.disease = 'ไม่มี',
    this.animalId = '',
    this.sex = 'ไม่ระบุ',
    this.bodySize = '',
    this.coatColor = '',
    this.pattern = '',
    this.furLength = '',
    this.earType = '',
    this.tailType = '',
    this.distinctiveMark = '',
    this.image,
    this.images = const [],
    this.imageUrl,
    this.imageUrls = const [],
    this.ownerUid = '',
    this.ownerName = '',
    this.status = 'searching',
    this.signatureData,
    this.seedColor = 0x8B5A2B,
  });

  final String id;
  final String name;
  final AnimalType type;
  final String otherAnimalType;
  final String breed;
  final DateTime lostAt;
  final String lastSeenPlace;
  final String contact;
  final String age;
  final String disease;

  // ข้อมูลอัตลักษณ์สัตว์ตามบทที่ 2.4
  final String animalId;
  final String sex;
  final String bodySize;
  final String coatColor;
  final String pattern;
  final String furLength;
  final String earType;
  final String tailType;
  final String distinctiveMark;

  final Uint8List? image;
  final List<Uint8List> images;
  final String? imageUrl;
  final List<String> imageUrls;
  final String ownerUid;
  final String ownerName;
  final String status; // 'searching' | 'found'
  final Map<String, dynamic>? signatureData;
  final int seedColor;

  bool get isFound => status == 'found';
  String get statusLabel => isFound ? 'พบตัวแล้ว' : 'กำลังตามหา';
  String get typeLabel =>
      type == AnimalType.other && otherAnimalType.trim().isNotEmpty
          ? otherAnimalType.trim()
          : type.label;

  Uint8List? get primaryImage =>
      image ?? (images.isNotEmpty ? images.first : null);

  String? get primaryImageUrl =>
      imageUrl ?? (imageUrls.isNotEmpty ? imageUrls.first : null);

  List<Uint8List> get allImages {
    if (images.isNotEmpty) return images;
    if (image != null) return [image!];
    return const [];
  }

  List<String> get allImageUrls {
    if (imageUrls.isNotEmpty) return imageUrls;
    if (imageUrl != null && imageUrl!.isNotEmpty) return [imageUrl!];
    return const [];
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.name,
        if (otherAnimalType.isNotEmpty) 'otherAnimalType': otherAnimalType,
        'breed': breed,
        'age': age,
        'disease': disease,
        'animalId': animalId,
        'sex': sex,
        'bodySize': bodySize,
        'coatColor': coatColor,
        'pattern': pattern,
        'furLength': furLength,
        'earType': earType,
        'tailType': tailType,
        'distinctiveMark': distinctiveMark,
        'lostAt': Timestamp.fromDate(lostAt),
        'lastSeenPlace': lastSeenPlace,
        'contact': contact,
        'imageUrl': primaryImageUrl,
        'imageUrls': allImageUrls,
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'status': status,
        'seedColor': seedColor,
        if (signatureData != null) 'signatureData': signatureData,
        'createdAt': FieldValue.serverTimestamp(),
      };

  factory LostPet.fromMap(String id, Map<String, dynamic> map) {
    final rawUrls = map['imageUrls'];
    final urls = rawUrls is List
        ? [for (final u in rawUrls) if (u is String && u.isNotEmpty) u]
        : <String>[];
    final singleUrl = map['imageUrl'] as String?;
    final rawSig = map['signatureData'];
    return LostPet(
      id: id,
      name: (map['name'] as String?) ?? '',
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      otherAnimalType: (map['otherAnimalType'] as String?) ?? '',
      breed: (map['breed'] as String?) ?? '',
      age: (map['age'] as String?) ?? 'ไม่ระบุ',
      disease: (map['disease'] as String?) ?? 'ไม่มี',
      animalId: (map['animalId'] as String?) ?? '',
      sex: (map['sex'] as String?) ?? 'ไม่ระบุ',
      bodySize: (map['bodySize'] as String?) ?? '',
      coatColor: (map['coatColor'] as String?) ?? '',
      pattern: (map['pattern'] as String?) ?? '',
      furLength: (map['furLength'] as String?) ?? '',
      earType: (map['earType'] as String?) ?? '',
      tailType: (map['tailType'] as String?) ?? '',
      distinctiveMark: (map['distinctiveMark'] as String?) ?? '',
      lostAt: _parseDateTime(map['lostAt']),
      lastSeenPlace: (map['lastSeenPlace'] as String?) ?? '',
      contact: (map['contact'] as String?) ?? '',
      imageUrl: singleUrl ?? (urls.isNotEmpty ? urls.first : null),
      imageUrls: urls.isNotEmpty
          ? urls
          : (singleUrl != null && singleUrl.isNotEmpty ? [singleUrl] : const []),
      ownerUid: (map['ownerUid'] as String?) ?? '',
      ownerName: (map['ownerName'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'searching',
      signatureData: rawSig is Map<String, dynamic> ? rawSig : null,
      seedColor: (map['seedColor'] as int?) ?? 0x8B5A2B,
    );
  }
}

/// UC3: ประกาศหาบ้านโดยมูลนิธิ (Collection: `adoptions`)
class AdoptionPet {
  AdoptionPet({
    required this.id,
    required this.name,
    required this.type,
    required this.breed,
    required this.age,
    required this.sex,
    required this.vaccinated,
    required this.sterilized,
    required this.health,
    required this.foundationId,
    required this.location,
    this.otherAnimalType = '',
    this.animalId = '',
    this.bodySize = '',
    this.coatColor = '',
    this.pattern = '',
    this.furLength = '',
    this.earType = '',
    this.tailType = '',
    this.distinctiveMark = '',
    this.image,
    this.images = const [],
    this.imageUrl,
    this.imageUrls = const [],
    this.createdByUid = '',
    this.status = 'available',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String name;
  final AnimalType type;
  final String otherAnimalType;
  final String breed;
  final String age;
  final String sex;
  final bool vaccinated;
  final bool sterilized;
  final String health;
  final String foundationId;
  final LatLng location;

  String get typeLabel =>
      type == AnimalType.other && otherAnimalType.trim().isNotEmpty
          ? otherAnimalType.trim()
          : type.label;

  // คุณลักษณะทางกายภาพสำหรับ Faceted Search
  final String animalId;
  final String bodySize;
  final String coatColor;
  final String pattern;
  final String furLength;
  final String earType;
  final String tailType;
  final String distinctiveMark;

  final Uint8List? image;
  final List<Uint8List> images;
  final String? imageUrl;
  final List<String> imageUrls;
  final String createdByUid;
  final String status; // 'available' | 'adopted'
  final DateTime createdAt;

  Uint8List? get primaryImage =>
      image ?? (images.isNotEmpty ? images.first : null);

  String? get primaryImageUrl =>
      imageUrl ?? (imageUrls.isNotEmpty ? imageUrls.first : null);

  List<Uint8List> get allImages {
    if (images.isNotEmpty) return images;
    if (image != null) return [image!];
    return const [];
  }

  List<String> get allImageUrls {
    if (imageUrls.isNotEmpty) return imageUrls;
    if (imageUrl != null && imageUrl!.isNotEmpty) return [imageUrl!];
    return const [];
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.name,
        if (otherAnimalType.isNotEmpty) 'otherAnimalType': otherAnimalType,
        'breed': breed,
        'age': age,
        'sex': sex,
        'vaccinated': vaccinated,
        'sterilized': sterilized,
        'health': health,
        'foundationId': foundationId,
        'location': GeoPoint(location.latitude, location.longitude),
        'animalId': animalId,
        'bodySize': bodySize,
        'coatColor': coatColor,
        'pattern': pattern,
        'furLength': furLength,
        'earType': earType,
        'tailType': tailType,
        'distinctiveMark': distinctiveMark,
        'imageUrl': primaryImageUrl,
        'imageUrls': allImageUrls,
        'createdByUid': createdByUid,
        'status': status,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory AdoptionPet.fromMap(String id, Map<String, dynamic> map) {
    final rawUrls = map['imageUrls'];
    final urls = rawUrls is List
        ? [for (final u in rawUrls) if (u is String && u.isNotEmpty) u]
        : <String>[];
    final singleUrl = map['imageUrl'] as String?;
    return AdoptionPet(
      id: id,
      name: (map['name'] as String?) ?? '',
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      otherAnimalType: (map['otherAnimalType'] as String?) ?? '',
      breed: (map['breed'] as String?) ?? '',
      age: (map['age'] as String?) ?? '',
      sex: (map['sex'] as String?) ?? 'ไม่ระบุ',
      vaccinated: (map['vaccinated'] as bool?) ?? false,
      sterilized: (map['sterilized'] as bool?) ?? false,
      health: (map['health'] as String?) ?? '',
      foundationId: (map['foundationId'] as String?) ?? '',
      location: _parseLatLng(map['location']),
      animalId: (map['animalId'] as String?) ?? '',
      bodySize: (map['bodySize'] as String?) ?? '',
      coatColor: (map['coatColor'] as String?) ?? '',
      pattern: (map['pattern'] as String?) ?? '',
      furLength: (map['furLength'] as String?) ?? '',
      earType: (map['earType'] as String?) ?? '',
      tailType: (map['tailType'] as String?) ?? '',
      distinctiveMark: (map['distinctiveMark'] as String?) ?? '',
      imageUrl: singleUrl ?? (urls.isNotEmpty ? urls.first : null),
      imageUrls: urls.isNotEmpty
          ? urls
          : (singleUrl != null && singleUrl.isNotEmpty ? [singleUrl] : const []),
      createdByUid: (map['createdByUid'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'available',
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}

/// คำขอรับเลี้ยงสัตว์จรจัด (Collection: `adoption_requests`)
class AdoptionRequest {
  AdoptionRequest({
    required this.id,
    required this.adoptionId,
    required this.petName,
    required this.foundationId,
    required this.requesterUid,
    required this.requesterName,
    required this.phone,
    this.note = '',
    this.status = 'pending', // 'pending' | 'approved' | 'rejected'
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String adoptionId;
  final String petName;
  final String foundationId;
  final String requesterUid;
  final String requesterName;
  final String phone;
  final String note;
  final String status;
  final DateTime createdAt;

  String get statusLabel => switch (status) {
        'approved' => 'อนุมัติแล้ว',
        'rejected' => 'ปฏิเสธ',
        _ => 'รอพิจารณา',
      };

  Map<String, dynamic> toMap() => {
        'adoptionId': adoptionId,
        'petName': petName,
        'foundationId': foundationId,
        'requesterUid': requesterUid,
        'requesterName': requesterName,
        'phone': phone,
        'note': note,
        'status': status,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory AdoptionRequest.fromMap(String id, Map<String, dynamic> map) {
    return AdoptionRequest(
      id: id,
      adoptionId: (map['adoptionId'] as String?) ?? '',
      petName: (map['petName'] as String?) ?? '',
      foundationId: (map['foundationId'] as String?) ?? '',
      requesterUid: (map['requesterUid'] as String?) ?? '',
      requesterName: (map['requesterName'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      note: (map['note'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}

/// UC4: ข้อมูลมูลนิธิ (จัดการโดย Admin, Collection: `foundations`)
/// เพิ่มข้อมูลทรัพยากรและความพร้อมในการรับเคสตามสไลด์บทที่ 2.3 (หน้า 5–6)
class Foundation {
  Foundation({
    required this.id,
    required this.name,
    required this.address,
    required this.licenseNo,
    required this.email,
    required this.location,
    this.approved = false,
    this.phone = '',
    this.maxCapacity = 50,
    this.currentAnimals = 20,
    this.acceptingCases = true,
    this.resourceNote = '',
    this.document,
    this.documentUrl,
    this.createdByUid = '',
  });

  final String id;
  final String name;
  final String address;
  final String licenseNo;
  final String email;
  final LatLng location;
  final bool approved;
  final String phone;
  final int maxCapacity; // ความจุรองรับสัตว์สูงสุด
  final int currentAnimals; // จำนวนสัตว์ที่ดูแลอยู่ปัจจุบัน
  final bool acceptingCases; // สถานะเปิดรับเคส/ความพร้อม
  final String resourceNote; // หมายเหตุทรัพยากร เช่น "มีรถรับส่ง / สัตวแพทย์ประจำ"
  final Uint8List? document;
  final String? documentUrl;
  final String createdByUid;

  int get availableSlots =>
      maxCapacity > currentAnimals ? maxCapacity - currentAnimals : 0;

  double get occupancyRatio =>
      maxCapacity <= 0 ? 1.0 : (currentAnimals / maxCapacity).clamp(0.0, 1.0);

  bool get isReady => acceptingCases && availableSlots > 0;

  String get readinessLabel {
    if (!acceptingCases) return 'งดรับเคสชั่วคราว';
    if (availableSlots <= 0) return 'พื้นที่พักพิงเต็ม';
    if (occupancyRatio >= 0.85) return 'ใกล้เต็ม (ว่าง $availableSlots ที่)';
    return 'พร้อมรับเคส (ว่าง $availableSlots ที่)';
  }

  Foundation copyWith({
    String? name,
    String? address,
    String? licenseNo,
    String? email,
    LatLng? location,
    bool? approved,
    String? phone,
    int? maxCapacity,
    int? currentAnimals,
    bool? acceptingCases,
    String? resourceNote,
    Uint8List? document,
    String? documentUrl,
    String? createdByUid,
  }) =>
      Foundation(
        id: id,
        name: name ?? this.name,
        address: address ?? this.address,
        licenseNo: licenseNo ?? this.licenseNo,
        email: email ?? this.email,
        location: location ?? this.location,
        approved: approved ?? this.approved,
        phone: phone ?? this.phone,
        maxCapacity: maxCapacity ?? this.maxCapacity,
        currentAnimals: currentAnimals ?? this.currentAnimals,
        acceptingCases: acceptingCases ?? this.acceptingCases,
        resourceNote: resourceNote ?? this.resourceNote,
        document: document ?? this.document,
        documentUrl: documentUrl ?? this.documentUrl,
        createdByUid: createdByUid ?? this.createdByUid,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'address': address,
        'licenseNo': licenseNo,
        'email': email,
        'location': GeoPoint(location.latitude, location.longitude),
        'approved': approved,
        'phone': phone,
        'maxCapacity': maxCapacity,
        'currentAnimals': currentAnimals,
        'acceptingCases': acceptingCases,
        'resourceNote': resourceNote,
        'documentUrl': documentUrl,
        'createdByUid': createdByUid,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  static String demoPhoneFor(String id, String name) {
    final key = '${id.toLowerCase()} ${name.trim()}';
    if (key.contains('rakjorn') || key.contains('รักษ์น้องจร')) {
      return '02-310-1122';
    }
    if (key.contains('baanoon') || key.contains('บ้านอุ่นสัตว์')) {
      return '02-310-3344';
    }
    if (key.contains('catvolunteer') || key.contains('ช่วยแมวจร')) {
      return '089-555-7890';
    }
    if (key.contains('บางนา') || key.contains('bangna')) {
      return '02-398-4510';
    }
    if (key.contains('จตุจักร') || key.contains('chatuchak')) {
      return '02-512-6789';
    }
    if (key.contains('ธนบุรี') || key.contains('รักสี่ขา')) {
      return '02-468-2299';
    }
    if (key.contains('ฮักจร') || key.contains('hugjorn')) {
      return '02-119-8800';
    }
    const pool = [
      '02-314-7721',
      '02-718-3945',
      '02-539-6120',
      '081-442-8901',
      '086-731-4520',
      '02-644-9180',
    ];
    final hash = key.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0x7fffffff);
    return pool[hash % pool.length];
  }

  factory Foundation.fromMap(String id, Map<String, dynamic> map) {
    final name = (map['name'] as String?) ?? '';
    final rawPhone = ((map['phone'] as String?) ?? '').trim();
    return Foundation(
      id: id,
      name: name,
      address: (map['address'] as String?) ?? '',
      licenseNo: (map['licenseNo'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      location: _parseLatLng(map['location']),
      approved: (map['approved'] as bool?) ?? false,
      phone: rawPhone.isNotEmpty ? rawPhone : demoPhoneFor(id, name),
      maxCapacity: (map['maxCapacity'] as num?)?.toInt() ?? 50,
      currentAnimals: (map['currentAnimals'] as num?)?.toInt() ?? 20,
      acceptingCases: (map['acceptingCases'] as bool?) ?? true,
      resourceNote: (map['resourceNote'] as String?) ?? '',
      documentUrl: map['documentUrl'] as String?,
      createdByUid: (map['createdByUid'] as String?) ?? '',
    );
  }
}

/// ข้อมูลบัญชีผู้ใช้งาน (Collection: `users/{uid}`)
class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.password = '',
    this.phone = '',
    this.foundationName = '',
    this.foundationId = '',
    this.photoUrl = '',
    this.authProvider = 'password',
  });

  final String id; // Firebase Auth UID
  final String name;
  final String email;
  final String password; // ไม่เก็บลง Firestore
  final UserRole role;
  final String phone;
  final String foundationName;
  final String foundationId;
  final String photoUrl;
  final String authProvider; // 'password' | 'google'

  AppUser copyWith({
    String? name,
    String? email,
    UserRole? role,
    String? phone,
    String? foundationName,
    String? foundationId,
    String? photoUrl,
    String? authProvider,
  }) =>
      AppUser(
        id: id,
        name: name ?? this.name,
        email: email ?? this.email,
        role: role ?? this.role,
        phone: phone ?? this.phone,
        foundationName: foundationName ?? this.foundationName,
        foundationId: foundationId ?? this.foundationId,
        photoUrl: photoUrl ?? this.photoUrl,
        authProvider: authProvider ?? this.authProvider,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'email': email,
        'role': role.name,
        'phone': phone,
        'foundationName': foundationName,
        'foundationId': foundationId,
        'photoUrl': photoUrl,
        'authProvider': authProvider,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory AppUser.fromMap(String id, Map<String, dynamic> map) {
    return AppUser(
      id: id,
      name: (map['name'] as String?) ?? 'ผู้ใช้งาน HUG JORN',
      email: (map['email'] as String?) ?? '',
      role: UserRoleLabel.fromName(map['role'] as String?),
      phone: (map['phone'] as String?) ?? '',
      foundationName: (map['foundationName'] as String?) ?? '',
      foundationId: (map['foundationId'] as String?) ?? '',
      photoUrl: (map['photoUrl'] as String?) ?? '',
      authProvider: (map['authProvider'] as String?) ?? 'password',
    );
  }
}

/// ข้อมูลวงพื้นที่ความหนาแน่นของสัตว์จรจัด
class DensityZone {
  DensityZone({
    required this.name,
    required this.center,
    required this.radiusMeters,
    required this.densityLevel, // 'high' (แดง/ส้ม), 'medium' (เหลือง), 'low' (เขียว)
    required this.animalCount,
  });

  final String name;
  final LatLng center;
  final double radiusMeters;
  final String densityLevel;
  final int animalCount;
}

/// ระบบลงทะเบียนสัตว์เลี้ยงของผู้ใช้ (บทที่ 2.4, Collection: `user_pets`)
/// เก็บข้อมูลอัตลักษณ์ครบตามสไลด์หน้า 7–8 และแก้ไขคุณลักษณะโดยคงรหัส Animal ID เดิมได้
class UserPet {
  UserPet({
    required this.id,
    required this.petCode,
    required this.name,
    required this.type,
    required this.breed,
    required this.microchipNo,
    required this.physicalFeatures,
    this.otherAnimalType = '',
    this.sex = 'ไม่ระบุ',
    this.age = 'ไม่ระบุ',
    this.bodySize = 'กลาง',
    this.coatColor = '',
    this.pattern = '',
    this.furLength = '',
    this.earType = '',
    this.tailType = '',
    this.distinctiveMark = '',
    this.ownerUid = '',
    this.ownerName = '',
    this.image,
    this.images = const [],
    this.imageUrl,
    this.imageUrls = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? createdAt ?? DateTime.now();

  final String id;
  final String petCode; // รหัสประจำตัวสัตว์ เช่น A0127 (คงเดิมเสมอแม้แก้ไขข้อมูล)
  final String name;
  final AnimalType type;
  final String otherAnimalType;
  final String breed;
  final String sex;
  final String age;
  final String bodySize;
  final String coatColor;
  final String pattern;
  final String furLength;
  final String earType;
  final String tailType;
  final String distinctiveMark;
  final String microchipNo;
  final String physicalFeatures; // สรุปลักษณะเด่นเพิ่มเติม

  String get typeLabel =>
      type == AnimalType.other && otherAnimalType.trim().isNotEmpty
          ? otherAnimalType.trim()
          : type.label;
  final String ownerUid;
  final String ownerName;
  final Uint8List? image;
  final List<Uint8List> images;
  final String? imageUrl;
  final List<String> imageUrls;
  final DateTime createdAt;
  final DateTime updatedAt;

  Uint8List? get primaryImage =>
      image ?? (images.isNotEmpty ? images.first : null);

  String? get primaryImageUrl =>
      imageUrl ?? (imageUrls.isNotEmpty ? imageUrls.first : null);

  List<Uint8List> get allImages {
    if (images.isNotEmpty) return images;
    if (image != null) return [image!];
    return const [];
  }

  List<String> get allImageUrls {
    if (imageUrls.isNotEmpty) return imageUrls;
    if (imageUrl != null && imageUrl!.isNotEmpty) return [imageUrl!];
    return const [];
  }

  UserPet copyWith({
    String? name,
    AnimalType? type,
    String? otherAnimalType,
    String? breed,
    String? sex,
    String? age,
    String? bodySize,
    String? coatColor,
    String? pattern,
    String? furLength,
    String? earType,
    String? tailType,
    String? distinctiveMark,
    String? microchipNo,
    String? physicalFeatures,
    String? ownerName,
    Uint8List? image,
    List<Uint8List>? images,
    String? imageUrl,
    List<String>? imageUrls,
    DateTime? updatedAt,
  }) =>
      UserPet(
        id: id,
        petCode: petCode, // คงรหัสประจำตัวเดิมเสมอตามสไลด์บทที่ 2.4
        name: name ?? this.name,
        type: type ?? this.type,
        otherAnimalType: otherAnimalType ?? this.otherAnimalType,
        breed: breed ?? this.breed,
        sex: sex ?? this.sex,
        age: age ?? this.age,
        bodySize: bodySize ?? this.bodySize,
        coatColor: coatColor ?? this.coatColor,
        pattern: pattern ?? this.pattern,
        furLength: furLength ?? this.furLength,
        earType: earType ?? this.earType,
        tailType: tailType ?? this.tailType,
        distinctiveMark: distinctiveMark ?? this.distinctiveMark,
        microchipNo: microchipNo ?? this.microchipNo,
        physicalFeatures: physicalFeatures ?? this.physicalFeatures,
        ownerUid: ownerUid,
        ownerName: ownerName ?? this.ownerName,
        image: image ?? this.image,
        images: images ?? this.images,
        imageUrl: imageUrl ?? this.imageUrl,
        imageUrls: imageUrls ?? this.imageUrls,
        createdAt: createdAt,
        updatedAt: updatedAt ?? DateTime.now(),
      );

  Map<String, dynamic> toMap() => {
        'petCode': petCode,
        'name': name,
        'type': type.name,
        if (otherAnimalType.isNotEmpty) 'otherAnimalType': otherAnimalType,
        'breed': breed,
        'sex': sex,
        'age': age,
        'bodySize': bodySize,
        'coatColor': coatColor,
        'pattern': pattern,
        'furLength': furLength,
        'earType': earType,
        'tailType': tailType,
        'distinctiveMark': distinctiveMark,
        'microchipNo': microchipNo,
        'physicalFeatures': physicalFeatures,
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'imageUrl': primaryImageUrl,
        'imageUrls': allImageUrls,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory UserPet.fromMap(String id, Map<String, dynamic> map) {
    final created = _parseDateTime(map['createdAt']);
    final rawUrls = map['imageUrls'];
    final urls = rawUrls is List
        ? [for (final u in rawUrls) if (u is String && u.isNotEmpty) u]
        : <String>[];
    final singleUrl = map['imageUrl'] as String?;
    return UserPet(
      id: id,
      petCode: (map['petCode'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      otherAnimalType: (map['otherAnimalType'] as String?) ?? '',
      breed: (map['breed'] as String?) ?? '',
      sex: (map['sex'] as String?) ?? 'ไม่ระบุ',
      age: (map['age'] as String?) ?? 'ไม่ระบุ',
      bodySize: (map['bodySize'] as String?) ?? 'กลาง',
      coatColor: (map['coatColor'] as String?) ?? '',
      pattern: (map['pattern'] as String?) ?? '',
      furLength: (map['furLength'] as String?) ?? '',
      earType: (map['earType'] as String?) ?? '',
      tailType: (map['tailType'] as String?) ?? '',
      distinctiveMark: (map['distinctiveMark'] as String?) ?? '',
      microchipNo: (map['microchipNo'] as String?) ?? 'ไม่มี',
      physicalFeatures: (map['physicalFeatures'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      ownerName: (map['ownerName'] as String?) ?? '',
      imageUrl: singleUrl ?? (urls.isNotEmpty ? urls.first : null),
      imageUrls: urls.isNotEmpty
          ? urls
          : (singleUrl != null && singleUrl.isNotEmpty ? [singleUrl] : const []),
      createdAt: created,
      updatedAt: _parseNullableDateTime(map['updatedAt']) ?? created,
    );
  }
}

/// ห้องสนทนาสำหรับระบบสื่อสารระหว่างผู้ใช้–มูลนิธิ (บทที่ 1 ขอบเขต, Collection: `chat_rooms`)
class ChatRoom {
  ChatRoom({
    required this.id,
    required this.roomType, // 'foundation' | 'direct'
    required this.title,
    required this.participantUids,
    required this.createdByUid,
    this.subtitle = '',
    this.foundationId = '',
    this.participantNames = const {},
    this.lastMessage = '',
    DateTime? lastMessageAt,
    DateTime? createdAt,
  })  : lastMessageAt = lastMessageAt ?? DateTime.now(),
        createdAt = createdAt ?? DateTime.now();

  final String id;
  final String roomType;
  final String title;
  final String subtitle;
  final String foundationId;
  final List<String> participantUids;
  final Map<String, String> participantNames;
  final String createdByUid;
  final String lastMessage;
  final DateTime lastMessageAt;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
        'roomType': roomType,
        'title': title,
        'subtitle': subtitle,
        'foundationId': foundationId,
        'participantUids': participantUids,
        'participantNames': participantNames,
        'createdByUid': createdByUid,
        'lastMessage': lastMessage,
        'lastMessageAt': Timestamp.fromDate(lastMessageAt),
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory ChatRoom.fromMap(String id, Map<String, dynamic> map) {
    final rawUids = map['participantUids'];
    final uids = rawUids is List
        ? [for (final u in rawUids) if (u is String) u]
        : <String>[];
    final rawNames = map['participantNames'];
    final names = <String, String>{};
    if (rawNames is Map) {
      for (final entry in rawNames.entries) {
        if (entry.key is String && entry.value is String) {
          names[entry.key as String] = entry.value as String;
        }
      }
    }
    return ChatRoom(
      id: id,
      roomType: (map['roomType'] as String?) ?? 'direct',
      title: (map['title'] as String?) ?? 'ห้องสนทนา',
      subtitle: (map['subtitle'] as String?) ?? '',
      foundationId: (map['foundationId'] as String?) ?? '',
      participantUids: uids,
      participantNames: names,
      createdByUid: (map['createdByUid'] as String?) ?? '',
      lastMessage: (map['lastMessage'] as String?) ?? '',
      lastMessageAt: _parseDateTime(map['lastMessageAt']),
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}

/// ข้อความในห้องสนทนา (Subcollection: `chat_rooms/{roomId}/messages`)
class ChatMessage {
  ChatMessage({
    required this.id,
    required this.senderUid,
    required this.senderName,
    required this.senderRole,
    required this.text,
    this.imageUrl = '',
    this.type = 'text',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String senderUid;
  final String senderName;
  final String senderRole;
  final String text;
  final String imageUrl;
  final String type; // 'text' | 'image' | 'system'
  final DateTime createdAt;

  static final RegExp _locationPrefixRe =
      RegExp(r'^\[LOCATION:(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)\]\s*(.*)$',
          dotAll: true);

  bool get hasImage => imageUrl.trim().isNotEmpty;

  LatLng? get locationPoint {
    final m = _locationPrefixRe.firstMatch(text.trim());
    if (m == null) return null;
    final lat = double.tryParse(m.group(1) ?? '');
    final lng = double.tryParse(m.group(2) ?? '');
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  bool get hasLocation => locationPoint != null;

  String get locationLabel {
    final m = _locationPrefixRe.firstMatch(text.trim());
    if (m == null) return '';
    final label = (m.group(3) ?? '').trim();
    if (label.isNotEmpty) return label;
    final p = locationPoint;
    return p != null
        ? '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}'
        : '';
  }

  String get displayText {
    if (hasLocation) return locationLabel;
    if (hasImage && text.trim() == '[รูปภาพ]') return '';
    return text;
  }

  static String encodeLocationText(LatLng point, {String? label}) {
    final cleanLabel = (label ?? '').trim();
    final coord =
        '${point.latitude.toStringAsFixed(6)},${point.longitude.toStringAsFixed(6)}';
    return cleanLabel.isNotEmpty
        ? '[LOCATION:$coord] $cleanLabel'
        : '[LOCATION:$coord]';
  }

  Map<String, dynamic> toMap() => {
        'senderUid': senderUid,
        'senderName': senderName,
        'senderRole': senderRole,
        'text': text,
        if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
        'type': type,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory ChatMessage.fromMap(String id, Map<String, dynamic> map) {
    return ChatMessage(
      id: id,
      senderUid: (map['senderUid'] as String?) ?? '',
      senderName: (map['senderName'] as String?) ?? 'ผู้ใช้งาน',
      senderRole: (map['senderRole'] as String?) ?? 'member',
      text: (map['text'] as String?) ?? '',
      imageUrl: (map['imageUrl'] as String?) ?? '',
      type: (map['type'] as String?) ?? 'text',
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}
