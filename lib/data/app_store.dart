import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../utils/haversine.dart';

/// แหล่งเก็บข้อมูลของแอป (ข้อมูลจำลองในหน่วยความจำ)
///
/// ขั้นต่อไป: เปลี่ยนเมธอด add/update ให้เขียนลง Cloud Firestore
/// และอัปโหลดรูปภาพไปยัง Firebase Storage ตามที่ออกแบบไว้ในหัวข้อ 3.3
class AppStore extends ChangeNotifier {
  AppStore._() {
    _seed();
  }

  static final AppStore instance = AppStore._();

  /// ตำแหน่งเริ่มต้น (ม.รามคำแหง หัวหมาก ตามขอบเขตการศึกษาบทที่ 1)
  static const LatLng defaultLocation = LatLng(13.7554, 100.6174);

  LatLng userLocation = defaultLocation;
  bool hasRealLocation = false;
  UserRole role = UserRole.member;

  AppUser? currentUser;
  final List<AppUser> registeredUsers = [];

  final List<StrayReport> strays = [];
  final List<LostPet> lostPets = [];
  final List<AdoptionPet> adoptions = [];
  final List<Foundation> foundations = [];
  final List<UserPet> userPets = [];

  int currentTab = 0;

  void setTab(int index) {
    currentTab = index;
    notifyListeners();
  }

  int _counter = 0;
  String _newId(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}-${_counter++}';

  // ------------------------------------------------------------- Authentication
  String? login(String email, String password) {
    final cleanEmail = email.trim().toLowerCase();
    final user = registeredUsers.cast<AppUser?>().firstWhere(
          (u) => u?.email.toLowerCase() == cleanEmail,
          orElse: () => null,
        );

    if (user == null) {
      return 'ไม่พบอีเมลนี้ในระบบ กรุณาตรวจสอบหรือลงทะเบียนใหม่';
    }
    if (user.password != password) {
      return 'รหัสผ่านไม่ถูกต้อง';
    }

    currentUser = user;
    role = user.role;
    notifyListeners();
    return null; // สำเร็จ
  }

  String? register({
    required String name,
    required String email,
    required String password,
    required UserRole userRole,
    String phone = '',
    String foundationName = '',
  }) {
    final cleanEmail = email.trim().toLowerCase();
    final dup = registeredUsers.any((u) => u.email.toLowerCase() == cleanEmail);
    if (dup) {
      return 'อีเมลนี้ถูกลงทะเบียนใช้งานแล้ว';
    }

    final newUser = AppUser(
      id: _newId('u'),
      name: name.trim(),
      email: cleanEmail,
      password: password,
      role: userRole,
      phone: phone.trim(),
      foundationName: foundationName.trim(),
    );

    registeredUsers.add(newUser);
    currentUser = newUser;
    role = newUser.role;
    notifyListeners();
    return null; // สำเร็จ
  }

  void logout() {
    currentUser = null;
    role = UserRole.member;
    notifyListeners();
  }

  void addUserPet(UserPet pet) {
    userPets.insert(0, pet);
    notifyListeners();
  }

  // ---------------------------------------------------------------- ผู้ใช้
  void setUserLocation(LatLng loc) {
    userLocation = loc;
    hasRealLocation = true;
    _reseedNear(loc);
    notifyListeners();
  }

  void _reseedNear(LatLng center) {
    final now = DateTime.now();
    strays.clear();
    strays.addAll([
      StrayReport(
        id: _newId('s'),
        type: AnimalType.dog,
        description: 'สีน้ำตาล',
        status: StrayStatus.normal,
        location: LatLng(center.latitude + 0.0022, center.longitude + 0.0021), // ~350 เมตร
        reportedAt: now.subtract(const Duration(minutes: 15)),
      ),
      StrayReport(
        id: _newId('s'),
        type: AnimalType.cat,
        description: 'สีส้มลายเสือ',
        symptoms: 'ขาหลังเจ็บ เดินกะเผลก',
        status: StrayStatus.injured,
        location: LatLng(center.latitude - 0.0035, center.longitude + 0.0028),
        reportedAt: now.subtract(const Duration(hours: 2)),
      ),
      StrayReport(
        id: _newId('s'),
        type: AnimalType.dog,
        description: 'สีดำ ปลอกคอแดง',
        status: StrayStatus.normal,
        location: LatLng(center.latitude + 0.0048, center.longitude - 0.0032),
        reportedAt: now.subtract(const Duration(hours: 5)),
      ),
      StrayReport(
        id: _newId('s'),
        type: AnimalType.dog,
        description: 'สีขาว',
        symptoms: 'ผอมมาก มีแผลที่หลัง',
        status: StrayStatus.sick,
        location: LatLng(center.latitude - 0.0021, center.longitude - 0.0049),
        reportedAt: now.subtract(const Duration(days: 1)),
      ),
    ]);
  }

  /// วงพื้นที่ความหนาแน่นตามที่ผู้ใช้ร้องขอ:
  /// - เยอะมาก: สีส้ม (รัศมี 550 ม.)
  /// - ปานกลาง: สีเหลือง (รัศมี 420 ม.)
  /// - น้อย: สีเขียว (รัศมี 300 ม.)
  List<DensityZone> get densityZones {
    final c = userLocation;
    return [
      DensityZone(
        name: 'พื้นที่แออัดสูง (พบสัตว์จำนวนมาก)',
        center: LatLng(c.latitude + 0.0028, c.longitude + 0.0025),
        radiusMeters: 550,
        densityLevel: 'high',
        animalCount: 14,
      ),
      DensityZone(
        name: 'พื้นที่ความหนาแน่นปานกลาง',
        center: LatLng(c.latitude - 0.0035, c.longitude + 0.0030),
        radiusMeters: 420,
        densityLevel: 'medium',
        animalCount: 6,
      ),
      DensityZone(
        name: 'พื้นที่ความหนาแน่นน้อย',
        center: LatLng(c.latitude + 0.0050, c.longitude - 0.0038),
        radiusMeters: 300,
        densityLevel: 'low',
        animalCount: 2,
      ),
    ];
  }

  void setRole(UserRole r) {
    role = r;
    notifyListeners();
  }

  double distanceTo(LatLng p) => distanceBetween(userLocation, p);

  // ------------------------------------------------------- UC1 สัตว์จรจัด
  void addStray(StrayReport r) {
    strays.insert(0, r);
    notifyListeners();
  }

  /// สัตว์จรจัดเรียงจากใกล้ไปไกล
  List<StrayReport> strayByDistance() =>
      [...strays]..sort((a, b) =>
          distanceTo(a.location).compareTo(distanceTo(b.location)));

  // --------------------------------------------------------- UC2 สัตว์หาย
  void addLostPet(LostPet p) {
    lostPets.insert(0, p);
    notifyListeners();
  }

  // ------------------------------------------------------- UC3 หาบ้าน
  void addAdoption(AdoptionPet p) {
    adoptions.insert(0, p);
    notifyListeners();
  }

  Foundation? foundationById(String id) {
    for (final f in foundations) {
      if (f.id == id) return f;
    }
    return null;
  }

  List<Foundation> get approvedFoundations =>
      foundations.where((f) => f.approved).toList();

  /// มูลนิธิที่ได้รับอนุมัติ เรียงตามระยะทาง (Haversine) จากผู้ใช้
  List<Foundation> nearestFoundations() => approvedFoundations
    ..sort((a, b) => distanceTo(a.location).compareTo(distanceTo(b.location)));

  // ---------------------------------------------------- UC4 มูลนิธิ (Admin)
  /// คืนค่าข้อความผิดพลาด หรือ null ถ้าบันทึกสำเร็จ
  String? saveFoundation(Foundation f) {
    final dup = foundations.any((o) =>
        o.id != f.id &&
        (o.name.trim() == f.name.trim() ||
            o.licenseNo.trim() == f.licenseNo.trim()));
    if (dup) return 'ข้อมูลซ้ำ: ชื่อมูลนิธิหรือเลขที่ใบอนุญาตมีอยู่ในระบบแล้ว';

    final i = foundations.indexWhere((o) => o.id == f.id);
    if (i >= 0) {
      foundations[i] = f;
    } else {
      foundations.add(f);
    }
    notifyListeners();
    return null;
  }

  void setFoundationApproved(String id, bool approved) {
    final i = foundations.indexWhere((o) => o.id == id);
    if (i < 0) return;
    foundations[i] = foundations[i].copyWith(approved: approved);
    notifyListeners();
  }

  String newId(String prefix) => _newId(prefix);

  // ------------------------------------------------------- ข้อมูลตัวอย่าง
  void _seed() {
    LatLng near(double dLat, double dLng) => LatLng(
        defaultLocation.latitude + dLat, defaultLocation.longitude + dLng);
    final now = DateTime.now();

    strays.addAll([
      StrayReport(
        id: _newId('s'),
        type: AnimalType.dog,
        description: 'สีน้ำตาล',
        status: StrayStatus.normal,
        location: near(0.0025, 0.0015),
        reportedAt: now.subtract(const Duration(minutes: 15)),
      ),
      StrayReport(
        id: _newId('s'),
        type: AnimalType.cat,
        description: 'สีส้มลายเสือ',
        symptoms: 'ขาหลังเจ็บ เดินกะเผลก',
        status: StrayStatus.injured,
        location: near(-0.004, 0.003),
        reportedAt: now.subtract(const Duration(hours: 2)),
      ),
      StrayReport(
        id: _newId('s'),
        type: AnimalType.dog,
        description: 'สีดำ ปลอกคอแดง',
        status: StrayStatus.normal,
        location: near(0.006, -0.004),
        reportedAt: now.subtract(const Duration(hours: 5)),
      ),
      StrayReport(
        id: _newId('s'),
        type: AnimalType.dog,
        description: 'สีขาว',
        symptoms: 'ผอมมาก มีแผลที่หลัง',
        status: StrayStatus.sick,
        location: near(-0.002, -0.006),
        reportedAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    lostPets.addAll([
      LostPet(
        id: _newId('l'),
        name: 'สุนัขสีน้ำตาล',
        type: AnimalType.dog,
        breed: 'ไทยหลังอาน',
        lostAt: now.subtract(const Duration(days: 2)),
        lastSeenPlace: 'ซอยพหลโยธิน 7',
        contact: '081-234-5678',
        seedColor: 0x8B5A2B,
      ),
      LostPet(
        id: _newId('l'),
        name: 'สุนัขสีน้ำตาลอ่อน',
        type: AnimalType.dog,
        breed: 'โกลเด้น รีทรีฟเวอร์',
        lostAt: now.subtract(const Duration(days: 4)),
        lastSeenPlace: 'สวนสันติภาพ',
        contact: '089-111-2222',
        seedColor: 0xC8A27A,
      ),
      LostPet(
        id: _newId('l'),
        name: 'สุนัขพันธุ์ผสม',
        type: AnimalType.dog,
        breed: 'พันธุ์ผสม',
        lostAt: now.subtract(const Duration(days: 6)),
        lastSeenPlace: 'ตลาดรางน้ำ',
        contact: '086-333-4444',
        seedColor: 0x6B6B6B,
      ),
      LostPet(
        id: _newId('l'),
        name: 'แมวสีขาว "มะลิ"',
        type: AnimalType.cat,
        breed: 'ขาวมณี',
        lostAt: now.subtract(const Duration(days: 1)),
        lastSeenPlace: 'คอนโดใกล้ BTS สนามเป้า',
        contact: '090-555-6666',
        seedColor: 0xF2EFEA,
      ),
    ]);

    final f1 = Foundation(
      id: _newId('f'),
      name: 'มูลนิธิรักษ์น้องจร',
      address: 'แขวงพญาไท เขตพญาไท กรุงเทพฯ',
      licenseNo: 'มน.0001/2565',
      email: 'contact@rakjorn.org',
      location: near(0.008, 0.005),
      approved: true,
    );
    final f2 = Foundation(
      id: _newId('f'),
      name: 'มูลนิธิบ้านอุ่นสัตว์',
      address: 'แขวงสามเสนใน เขตพญาไท กรุงเทพฯ',
      licenseNo: 'มน.0042/2566',
      email: 'hello@baanoon.org',
      location: near(0.015, -0.006),
      approved: true,
    );
    final f3 = Foundation(
      id: _newId('f'),
      name: 'กลุ่มอาสาช่วยแมวจร',
      address: 'เขตราชเทวี กรุงเทพฯ',
      licenseNo: 'มน.0107/2568',
      email: 'catvolunteer@example.com',
      location: near(-0.012, 0.004),
    );
    foundations.addAll([f1, f2, f3]);

    adoptions.addAll([
      AdoptionPet(
        id: _newId('a'),
        name: 'ข้าวตัง',
        type: AnimalType.dog,
        breed: 'พันธุ์ผสม',
        age: '1 ปี',
        sex: 'ผู้',
        vaccinated: true,
        sterilized: false,
        health: 'แข็งแรง ร่าเริง เข้ากับเด็กได้ดี',
        foundationId: f1.id,
        location: f1.location,
      ),
      AdoptionPet(
        id: _newId('a'),
        name: 'ส้มจี๊ด',
        type: AnimalType.cat,
        breed: 'แมวส้ม',
        age: '6 เดือน',
        sex: 'เมีย',
        vaccinated: true,
        sterilized: true,
        health: 'สุขภาพดี ขี้อ้อน',
        foundationId: f2.id,
        location: f2.location,
      ),
      AdoptionPet(
        id: _newId('a'),
        name: 'ถั่วดำ',
        type: AnimalType.dog,
        breed: 'ไทย',
        age: '3 ปี',
        sex: 'เมีย',
        vaccinated: false,
        sterilized: true,
        health: 'ขาหน้าซ้ายเคยหัก รักษาหายแล้ว',
        foundationId: f1.id,
        location: f1.location,
      ),
    ]);

    userPets.addAll([
      UserPet(
        id: _newId('up'),
        petCode: 'HJ-2569-001',
        name: 'ลัคกี้',
        type: AnimalType.dog,
        breed: 'ชิบะอินุ',
        microchipNo: '900115002348912',
        physicalFeatures: 'สีส้ม หางม้วน ปลายหูดำ มีปานดำที่ลิ้น',
      ),
    ]);

    registeredUsers.addAll([
      AppUser(
        id: _newId('u'),
        name: 'คุณใจดี รักสัตว์',
        email: 'user@hugjorn.com',
        password: 'password123',
        role: UserRole.member,
        phone: '081-234-5678',
      ),
      AppUser(
        id: _newId('u'),
        name: 'สมศรี มีเมตตา',
        email: 'foundation@hugjorn.com',
        password: 'password123',
        role: UserRole.foundation,
        foundationName: 'มูลนิธิรักษ์น้องจร',
        phone: '089-876-5432',
      ),
      AppUser(
        id: _newId('u'),
        name: 'ผู้ดูแลระบบ HUG JORN',
        email: 'admin@hugjorn.com',
        password: 'admin123',
        role: UserRole.admin,
        phone: '02-111-9999',
      ),
    ]);

    // เข้าสู่ระบบเริ่มต้นด้วยผู้ใช้ตัวอย่าง
    currentUser = registeredUsers.first;
    role = currentUser!.role;
  }
}
