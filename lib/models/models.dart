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

/// ระดับความรุนแรง / สถานะของสัตว์จรจัดที่พบ
enum StrayStatus { normal, injured, sick, urgent }

extension StrayStatusLabel on StrayStatus {
  String get label => switch (this) {
        StrayStatus.normal => 'ปกติ',
        StrayStatus.injured => 'บาดเจ็บ',
        StrayStatus.sick => 'ป่วย',
        StrayStatus.urgent => 'ฉุกเฉิน',
      };

  static StrayStatus fromName(String? value) => switch (value) {
        'injured' => StrayStatus.injured,
        'sick' => StrayStatus.sick,
        'urgent' => StrayStatus.urgent,
        _ => StrayStatus.normal,
      };
}

DateTime _parseDateTime(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
  return DateTime.now();
}

LatLng _parseLatLng(dynamic value, {double fallbackLat = 13.7554, double fallbackLng = 100.6174}) {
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
class StrayReport {
  StrayReport({
    required this.id,
    required this.type,
    required this.description,
    required this.status,
    required this.location,
    required this.reportedAt,
    this.symptoms = '',
    this.image,
    this.imageUrl,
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
  final Uint8List? image;
  final String? imageUrl; // URL จาก Firebase Storage
  final String reportedByUid;
  final String reportedByName;
  final bool isSample; // แยกข้อมูลตัวอย่างกับข้อมูลที่ผู้ใช้แจ้งจริง

  String get title => 'พบ${type.label}$description';

  Map<String, dynamic> toMap() => {
        'type': type.name,
        'description': description,
        'symptoms': symptoms,
        'status': status.name,
        'location': GeoPoint(location.latitude, location.longitude),
        'reportedAt': Timestamp.fromDate(reportedAt),
        'imageUrl': imageUrl,
        'reportedByUid': reportedByUid,
        'reportedByName': reportedByName,
        'isSample': isSample,
      };

  factory StrayReport.fromMap(String id, Map<String, dynamic> map) {
    return StrayReport(
      id: id,
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      description: (map['description'] as String?) ?? '',
      symptoms: (map['symptoms'] as String?) ?? '',
      status: StrayStatusLabel.fromName(map['status'] as String?),
      location: _parseLatLng(map['location']),
      reportedAt: _parseDateTime(map['reportedAt']),
      imageUrl: map['imageUrl'] as String?,
      reportedByUid: (map['reportedByUid'] as String?) ?? '',
      reportedByName: (map['reportedByName'] as String?) ?? '',
      isSample: (map['isSample'] as bool?) ?? false,
    );
  }
}

/// UC2: ประกาศตามหาสัตว์หาย (Collection: `lost_pets`)
class LostPet {
  LostPet({
    required this.id,
    required this.name,
    required this.type,
    required this.breed,
    required this.lostAt,
    required this.lastSeenPlace,
    required this.contact,
    this.age = 'ไม่ระบุ',
    this.disease = 'ไม่มี',
    this.image,
    this.images = const [],
    this.imageUrl,
    this.imageUrls = const [],
    this.ownerUid = '',
    this.status = 'searching',
    this.signatureData,
    this.seedColor = 0x8B5A2B,
  });

  final String id;
  final String name;
  final AnimalType type;
  final String breed;
  final DateTime lostAt;
  final String lastSeenPlace;
  final String contact;
  final String age;
  final String disease;
  final Uint8List? image;
  final List<Uint8List> images;
  final String? imageUrl;
  final List<String> imageUrls;
  final String ownerUid;
  final String status; // 'searching' | 'found'
  final Map<String, dynamic>? signatureData;

  /// สีหลักของตัวอย่างข้อมูล (ใช้แทนรูปจริงในข้อมูลจำลอง)
  final int seedColor;

  /// รูปภาพหลักแบบ bytes (กรณีอยู่ในหน่วยความจำ)
  Uint8List? get primaryImage =>
      image ?? (images.isNotEmpty ? images.first : null);

  /// URL รูปภาพหลักจาก Firebase Storage
  String? get primaryImageUrl =>
      imageUrl ?? (imageUrls.isNotEmpty ? imageUrls.first : null);

  /// รายการรูปทั้งหมดแบบ bytes
  List<Uint8List> get allImages {
    if (images.isNotEmpty) return images;
    if (image != null) return [image!];
    return const [];
  }

  /// รายการ URL รูปทั้งหมดจาก Firebase Storage (รองรับสูงสุด 5 รูป)
  List<String> get allImageUrls {
    if (imageUrls.isNotEmpty) return imageUrls;
    if (imageUrl != null && imageUrl!.isNotEmpty) return [imageUrl!];
    return const [];
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.name,
        'breed': breed,
        'age': age,
        'disease': disease,
        'lostAt': Timestamp.fromDate(lostAt),
        'lastSeenPlace': lastSeenPlace,
        'contact': contact,
        'imageUrl': primaryImageUrl,
        'imageUrls': allImageUrls,
        'ownerUid': ownerUid,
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
      breed: (map['breed'] as String?) ?? '',
      age: (map['age'] as String?) ?? 'ไม่ระบุ',
      disease: (map['disease'] as String?) ?? 'ไม่มี',
      lostAt: _parseDateTime(map['lostAt']),
      lastSeenPlace: (map['lastSeenPlace'] as String?) ?? '',
      contact: (map['contact'] as String?) ?? '',
      imageUrl: singleUrl ?? (urls.isNotEmpty ? urls.first : null),
      imageUrls: urls.isNotEmpty
          ? urls
          : (singleUrl != null && singleUrl.isNotEmpty ? [singleUrl] : const []),
      ownerUid: (map['ownerUid'] as String?) ?? '',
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
    this.image,
    this.imageUrl,
    this.createdByUid = '',
    this.status = 'available',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String name;
  final AnimalType type;
  final String breed;
  final String age;
  final String sex;
  final bool vaccinated;
  final bool sterilized;
  final String health;
  final String foundationId;
  final LatLng location;
  final Uint8List? image;
  final String? imageUrl;
  final String createdByUid;
  final String status; // 'available' | 'adopted'
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.name,
        'breed': breed,
        'age': age,
        'sex': sex,
        'vaccinated': vaccinated,
        'sterilized': sterilized,
        'health': health,
        'foundationId': foundationId,
        'location': GeoPoint(location.latitude, location.longitude),
        'imageUrl': imageUrl,
        'createdByUid': createdByUid,
        'status': status,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  factory AdoptionPet.fromMap(String id, Map<String, dynamic> map) {
    return AdoptionPet(
      id: id,
      name: (map['name'] as String?) ?? '',
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      breed: (map['breed'] as String?) ?? '',
      age: (map['age'] as String?) ?? '',
      sex: (map['sex'] as String?) ?? 'ไม่ระบุ',
      vaccinated: (map['vaccinated'] as bool?) ?? false,
      sterilized: (map['sterilized'] as bool?) ?? false,
      health: (map['health'] as String?) ?? '',
      foundationId: (map['foundationId'] as String?) ?? '',
      location: _parseLatLng(map['location']),
      imageUrl: map['imageUrl'] as String?,
      createdByUid: (map['createdByUid'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'available',
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}

/// คำขอรับเลี้ยงสัตว์จรจัด (Collection: `adoption_requests`)
/// รองรับขอบเขตบทที่ 1.3: เจ้าหน้าที่มูลนิธิสามารถดูข้อมูลผู้ขอรับเลี้ยงได้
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
class Foundation {
  Foundation({
    required this.id,
    required this.name,
    required this.address,
    required this.licenseNo,
    required this.email,
    required this.location,
    this.approved = false,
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
  final Uint8List? document;
  final String? documentUrl;
  final String createdByUid;

  Foundation copyWith({
    String? name,
    String? address,
    String? licenseNo,
    String? email,
    LatLng? location,
    bool? approved,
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
        'documentUrl': documentUrl,
        'createdByUid': createdByUid,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory Foundation.fromMap(String id, Map<String, dynamic> map) {
    return Foundation(
      id: id,
      name: (map['name'] as String?) ?? '',
      address: (map['address'] as String?) ?? '',
      licenseNo: (map['licenseNo'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      location: _parseLatLng(map['location']),
      approved: (map['approved'] as bool?) ?? false,
      documentUrl: map['documentUrl'] as String?,
      createdByUid: (map['createdByUid'] as String?) ?? '',
    );
  }
}

/// ข้อมูลบัญชีผู้ใช้งาน (Collection: `users/{uid}`)
/// รหัสผ่านจัดเก็บอย่างปลอดภัยใน Firebase Authentication เท่านั้น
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
  final String photoUrl; // รูปโปรไฟล์จาก Google หรือบัญชีผู้ใช้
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
    required this.densityLevel, // 'high' (ส้ม), 'medium' (เหลือง), 'low' (เขียว)
    required this.animalCount,
  });

  final String name;
  final LatLng center;
  final double radiusMeters;
  final String densityLevel;
  final int animalCount;
}

/// ระบบลงทะเบียนสัตว์เลี้ยงของผู้ใช้ (ระบบที่ 7, Collection: `user_pets`)
/// ระบุอัตลักษณ์ด้วยรหัสประจำตัวสัตว์ ร่วมกับข้อมูลคุณลักษณะทางกายภาพและเลขไมโครชิป
class UserPet {
  UserPet({
    required this.id,
    required this.petCode,
    required this.name,
    required this.type,
    required this.breed,
    required this.microchipNo,
    required this.physicalFeatures,
    this.ownerUid = '',
    this.image,
    this.imageUrl,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String petCode; // รหัสประจำตัวสัตว์
  final String name;
  final AnimalType type;
  final String breed;
  final String microchipNo; // เลขไมโครชิป
  final String physicalFeatures; // ข้อมูลคุณลักษณะทางกายภาพ
  final String ownerUid;
  final Uint8List? image;
  final String? imageUrl;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
        'petCode': petCode,
        'name': name,
        'type': type.name,
        'breed': breed,
        'microchipNo': microchipNo,
        'physicalFeatures': physicalFeatures,
        'ownerUid': ownerUid,
        'imageUrl': imageUrl,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory UserPet.fromMap(String id, Map<String, dynamic> map) {
    return UserPet(
      id: id,
      petCode: (map['petCode'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      type: AnimalTypeLabel.fromName(map['type'] as String?),
      breed: (map['breed'] as String?) ?? '',
      microchipNo: (map['microchipNo'] as String?) ?? 'ไม่มี',
      physicalFeatures: (map['physicalFeatures'] as String?) ?? '',
      ownerUid: (map['ownerUid'] as String?) ?? '',
      imageUrl: map['imageUrl'] as String?,
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}
