import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

enum UserRole { member, foundation, admin }

extension UserRoleLabel on UserRole {
  String get label => switch (this) {
        UserRole.member => 'สมาชิกทั่วไป',
        UserRole.foundation => 'เจ้าหน้าที่มูลนิธิ',
        UserRole.admin => 'ผู้ดูแลระบบ',
      };
}

enum AnimalType { dog, cat, other }

extension AnimalTypeLabel on AnimalType {
  String get label => switch (this) {
        AnimalType.dog => 'สุนัข',
        AnimalType.cat => 'แมว',
        AnimalType.other => 'อื่น ๆ',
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
}

/// UC1: ตำแหน่งสัตว์จรจัดที่ผู้ใช้แจ้ง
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
  final bool isSample; // แยกข้อมูลตัวอย่างกับข้อมูลที่ผู้ใช้แจ้งจริง

  String get title => 'พบ${type.label}$description';
}

/// UC2: ประกาศตามหาสัตว์หาย
class LostPet {
  LostPet({
    required this.id,
    required this.name,
    required this.type,
    required this.breed,
    required this.lostAt,
    required this.lastSeenPlace,
    required this.contact,
    this.age = '2',
    this.disease = 'ไม่มี',
    this.image,
    this.images = const [],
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

  /// สีหลักของตัวอย่างข้อมูล (ใช้แทนรูปจริงในข้อมูลจำลอง)
  final int seedColor;

  /// รูปภาพหลักสำหรับแสดงการ์ดหรือเปรียบเทียบภาพ
  Uint8List? get primaryImage =>
      image ?? (images.isNotEmpty ? images.first : null);

  /// รายการรูปทั้งหมด (รองรับสูงสุด 5 รูป)
  List<Uint8List> get allImages {
    if (images.isNotEmpty) return images;
    if (image != null) return [image!];
    return const [];
  }
}

/// UC3: ประกาศหาบ้านโดยมูลนิธิ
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
  });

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
}

/// UC4: ข้อมูลมูลนิธิ (จัดการโดย Admin)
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
  });

  final String id;
  final String name;
  final String address;
  final String licenseNo;
  final String email;
  final LatLng location;
  final bool approved;
  final Uint8List? document;

  Foundation copyWith({
    String? name,
    String? address,
    String? licenseNo,
    String? email,
    LatLng? location,
    bool? approved,
    Uint8List? document,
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
      );
}

/// ข้อมูลบัญชีผู้ใช้งาน
class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.password,
    required this.role,
    this.phone = '',
    this.foundationName = '',
  });

  final String id;
  final String name;
  final String email;
  final String password;
  final UserRole role;
  final String phone;
  final String foundationName;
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

/// ระบบลงทะเบียนสัตว์เลี้ยงของผู้ใช้ (ระบบที่ 7)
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
    this.image,
  });

  final String id;
  final String petCode; // รหัสประจำตัวสัตว์
  final String name;
  final AnimalType type;
  final String breed;
  final String microchipNo; // เลขไมโครชิป
  final String physicalFeatures; // ข้อมูลคุณลักษณะทางกายภาพ
  final Uint8List? image;
}

