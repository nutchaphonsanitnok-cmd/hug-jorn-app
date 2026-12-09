import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../services/firebase_media_service.dart';
import '../services/similarity_service.dart';
import '../utils/haversine.dart';

/// ศูนย์กลางจัดการข้อมูลของแอป HUG JORN เชื่อมต่อ Firebase จริง:
/// - Firebase Authentication (ยืนยันตัวตนและแยกสิทธิ์ผู้ใช้ บทที่ 2.7.4.1)
/// - Cloud Firestore + Snapshot Listener (ซิงก์ข้อมูลแบบ Real-time บทที่ 2.7.4.2–2.7.4.3, 3.3.1)
/// - Firebase Storage (จัดเก็บรูปภาพและเอกสาร บทที่ 2.7.5, 3.3.2)
class AppStore extends ChangeNotifier {
  AppStore._();

  static final AppStore instance = AppStore._();

  /// ตำแหน่งเริ่มต้น (ม.รามคำแหง หัวหมาก ตามขอบเขตการศึกษาบทที่ 1)
  static const LatLng defaultLocation = LatLng(13.7554, 100.6174);

  bool firebaseReady = false;
  bool authInitializing = false;
  bool _syncingAuthProfile = false;
  String? lastError;

  LatLng userLocation = defaultLocation;
  bool hasRealLocation = false;
  UserRole role = UserRole.member;

  AppUser? currentUser;
  final List<AppUser> registeredUsers = [];

  final List<StrayReport> strays = [];
  final List<LostPet> lostPets = [];
  final List<AdoptionPet> adoptions = [];
  final List<AdoptionRequest> adoptionRequests = [];
  final List<Foundation> foundations = [];
  final List<UserPet> userPets = [];
  final Set<String> requestedAdoptionIds = {};

  int currentTab = 0;

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _straysSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _lostSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _adoptionsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _foundationsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _userPetsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _adoptionReqSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _usersSub;

  /// เริ่มต้นการเชื่อมต่อ Real-time Snapshot Listeners กับ Firebase
  Future<void> initFirebase() async {
    if (firebaseReady || Firebase.apps.isEmpty) return;
    firebaseReady = true;
    authInitializing = true;
    notifyListeners();

    if (kIsWeb) {
      // กำหนดให้จำสถานะการเข้าสู่ระบบไว้ในอุปกรณ์ (Local Persistence)
      try {
        await _auth.setPersistence(Persistence.LOCAL);
      } catch (e) {
        debugPrint('Set web persistence warning: $e');
      }
      // รองรับกรณีกลับมาจากการล็อกอิน Google แบบ Redirect (เมื่อเบราว์เซอร์บล็อก Popup)
      try {
        final redirectResult = await _auth.getRedirectResult();
        if (redirectResult.user != null) {
          await _syncUserProfileFromFirebaseUser(redirectResult.user!);
        }
      } catch (e) {
        debugPrint('Google redirect result warning: $e');
      }
    }

    _listenPublicCollections();

    _authSub = _auth.authStateChanges().listen(
      _handleAuthChanged,
      onError: (Object e) {
        debugPrint('Auth listener error: $e');
        authInitializing = false;
        notifyListeners();
      },
    );
  }

  void _listenPublicCollections() {
    _straysSub?.cancel();
    _straysSub = _db
        .collection('stray_reports')
        .orderBy('reportedAt', descending: true)
        .snapshots()
        .listen(
      (snap) {
        strays
          ..clear()
          ..addAll(snap.docs.map((d) => StrayReport.fromMap(d.id, d.data())));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('stray_reports stream error: $e'),
    );

    _lostSub?.cancel();
    _lostSub = _db
        .collection('lost_pets')
        .orderBy('lostAt', descending: true)
        .snapshots()
        .listen(
      (snap) {
        lostPets
          ..clear()
          ..addAll(snap.docs.map((d) => LostPet.fromMap(d.id, d.data())));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('lost_pets stream error: $e'),
    );

    _adoptionsSub?.cancel();
    _adoptionsSub = _db
        .collection('adoptions')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen(
      (snap) {
        adoptions
          ..clear()
          ..addAll(snap.docs.map((d) => AdoptionPet.fromMap(d.id, d.data())));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('adoptions stream error: $e'),
    );

    _foundationsSub?.cancel();
    _foundationsSub = _db.collection('foundations').snapshots().listen(
      (snap) {
        foundations
          ..clear()
          ..addAll(snap.docs.map((d) => Foundation.fromMap(d.id, d.data())));
        notifyListeners();
      },
      onError: (Object e) => debugPrint('foundations stream error: $e'),
    );
  }

  Future<void> _handleAuthChanged(User? firebaseUser) async {
    await _cancelUserScopedSubs();

    if (firebaseUser == null) {
      currentUser = null;
      role = UserRole.member;
      userPets.clear();
      adoptionRequests.clear();
      requestedAdoptionIds.clear();
      registeredUsers.clear();
      authInitializing = false;
      notifyListeners();
      return;
    }

    final userDocRef = _db.collection('users').doc(firebaseUser.uid);

    // ฟังการเปลี่ยนแปลงโปรไฟล์และบทบาทของตัวเองแบบ Real-time
    _profileSub = userDocRef.snapshots().listen(
      (doc) async {
        if (!doc.exists || doc.data() == null) {
          // หากกำลังลงทะเบียนหรือซิงก์ข้อมูลจาก Google อยู่ รอให้เขียนข้อมูลครบก่อน
          if (_syncingAuthProfile) return;

          // กรณีสร้างบัญชีใน Firebase Console หรือล็อกอินด้วย Google โดยยังไม่มีเอกสารใน users/{uid}
          final fallbackUser = AppUser(
            id: firebaseUser.uid,
            name: _resolveDisplayName(firebaseUser),
            email: (firebaseUser.email ?? '').trim().toLowerCase(),
            role: UserRole.member,
            phone: firebaseUser.phoneNumber ?? '',
            photoUrl: firebaseUser.photoURL ?? '',
            authProvider: _detectAuthProvider(firebaseUser),
          );
          try {
            await userDocRef.set({
              ...fallbackUser.toMap(),
              'createdAt': FieldValue.serverTimestamp(),
              'lastLoginAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          } catch (e) {
            debugPrint('Create default user doc error: $e');
          }
          final changed = currentUser?.id != fallbackUser.id ||
              currentUser?.role != fallbackUser.role;
          currentUser = fallbackUser;
          role = fallbackUser.role;
          if (changed) {
            _listenUserScopedCollections(fallbackUser);
          }
        } else {
          final loaded = AppUser.fromMap(doc.id, doc.data()!);
          final roleChanged = currentUser?.role != loaded.role ||
              currentUser?.id != loaded.id;
          currentUser = loaded;
          role = loaded.role;
          if (roleChanged) {
            _listenUserScopedCollections(loaded);
          }
        }
        authInitializing = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('User profile listener error: $e');
        currentUser ??= AppUser(
          id: firebaseUser.uid,
          name: _resolveDisplayName(firebaseUser),
          email: (firebaseUser.email ?? '').trim().toLowerCase(),
          role: UserRole.member,
          phone: firebaseUser.phoneNumber ?? '',
          photoUrl: firebaseUser.photoURL ?? '',
          authProvider: _detectAuthProvider(firebaseUser),
        );
        authInitializing = false;
        notifyListeners();
      },
    );

    // เริ่มฟังข้อมูลเฉพาะผู้ใช้ทันทีด้วยค่าเบื้องต้น
    _listenUserPets(firebaseUser.uid);
  }

  void _listenUserPets(String uid) {
    _userPetsSub?.cancel();
    _userPetsSub = _db
        .collection('user_pets')
        .where('ownerUid', isEqualTo: uid)
        .snapshots()
        .listen(
      (snap) {
        final list =
            snap.docs.map((d) => UserPet.fromMap(d.id, d.data())).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        userPets
          ..clear()
          ..addAll(list);
        notifyListeners();
      },
      onError: (Object e) => debugPrint('user_pets stream error: $e'),
    );
  }

  void _listenUserScopedCollections(AppUser user) {
    _listenUserPets(user.id);

    // คำขอรับเลี้ยง: มูลนิธิและแอดมินเห็นคำขอทั้งหมด สมาชิกเห็นคำขอของตัวเอง
    _adoptionReqSub?.cancel();
    final reqQuery = (user.role == UserRole.admin ||
            user.role == UserRole.foundation)
        ? _db.collection('adoption_requests')
        : _db
            .collection('adoption_requests')
            .where('requesterUid', isEqualTo: user.id);

    _adoptionReqSub = reqQuery.snapshots().listen(
      (snap) {
        final list = snap.docs
            .map((d) => AdoptionRequest.fromMap(d.id, d.data()))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        adoptionRequests
          ..clear()
          ..addAll(list);
        requestedAdoptionIds
          ..clear()
          ..addAll(
            list
                .where((r) => r.requesterUid == user.id)
                .map((r) => r.adoptionId),
          );
        notifyListeners();
      },
      onError: (Object e) => debugPrint('adoption_requests stream error: $e'),
    );

    // รายชื่อผู้ใช้ทั้งหมด (เฉพาะ Admin Portal)
    _usersSub?.cancel();
    if (user.role == UserRole.admin) {
      _usersSub = _db.collection('users').snapshots().listen(
        (snap) {
          registeredUsers
            ..clear()
            ..addAll(snap.docs.map((d) => AppUser.fromMap(d.id, d.data())));
          notifyListeners();
        },
        onError: (Object e) => debugPrint('users stream error: $e'),
      );
    } else {
      registeredUsers.clear();
    }
  }

  Future<void> _cancelUserScopedSubs() async {
    await _profileSub?.cancel();
    await _userPetsSub?.cancel();
    await _adoptionReqSub?.cancel();
    await _usersSub?.cancel();
    _profileSub = null;
    _userPetsSub = null;
    _adoptionReqSub = null;
    _usersSub = null;
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _straysSub?.cancel();
    _lostSub?.cancel();
    _adoptionsSub?.cancel();
    _foundationsSub?.cancel();
    _cancelUserScopedSubs();
    super.dispose();
  }

  void setTab(int index) {
    currentTab = index;
    notifyListeners();
  }

  int _counter = 0;
  String _newId(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}-${_counter++}';

  String newId(String prefix) => _newId(prefix);

  // ------------------------------------------------------------- Authentication
  String _resolveDisplayName(User firebaseUser) {
    final dn = firebaseUser.displayName?.trim() ?? '';
    if (dn.isNotEmpty) return dn;
    final email = firebaseUser.email?.trim() ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'ผู้ใช้งาน HUG JORN';
  }

  String _detectAuthProvider(User firebaseUser) {
    final isGoogle =
        firebaseUser.providerData.any((p) => p.providerId == 'google.com');
    return isGoogle ? 'google' : 'password';
  }

  /// ดึงชื่อ อีเมล รูปโปรไฟล์ และเบอร์โทรจากบัญชี Firebase/Google มาซิงก์ลง Firestore
  /// - ถ้ายังไม่มีบัญชีใน HUG JORN จะลงทะเบียนอัตโนมัติให้ทันที
  /// - ถ้าเคยมีบัญชีอยู่แล้ว จะคงสิทธิ์ (role) และข้อมูลเดิมไว้ พร้อมอัปเดตข้อมูลที่ขาด
  Future<bool> _syncUserProfileFromFirebaseUser(
    User firebaseUser, {
    UserRole preferredRole = UserRole.member,
    String phone = '',
    String foundationName = '',
  }) async {
    final uid = firebaseUser.uid;
    final userDocRef = _db.collection('users').doc(uid);
    final googleName = _resolveDisplayName(firebaseUser);
    final googleEmail = (firebaseUser.email ?? '').trim().toLowerCase();
    final googlePhoto = (firebaseUser.photoURL ?? '').trim();
    final googlePhone = phone.trim().isNotEmpty
        ? phone.trim()
        : (firebaseUser.phoneNumber ?? '').trim();
    final provider = _detectAuthProvider(firebaseUser);
    final safeRole = preferredRole == UserRole.foundation
        ? UserRole.foundation
        : UserRole.member;

    final existingDoc = await userDocRef.get();
    final isNewUser = !existingDoc.exists || existingDoc.data() == null;

    if (isNewUser) {
      final newUser = AppUser(
        id: uid,
        name: googleName,
        email: googleEmail,
        role: safeRole,
        phone: googlePhone,
        foundationName:
            safeRole == UserRole.foundation ? foundationName.trim() : '',
        photoUrl: googlePhoto,
        authProvider: provider,
      );
      await userDocRef.set({
        ...newUser.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'lastLoginAt': FieldValue.serverTimestamp(),
      });
      final changed =
          currentUser?.id != newUser.id || currentUser?.role != newUser.role;
      currentUser = newUser;
      role = newUser.role;
      if (changed) _listenUserScopedCollections(newUser);
      notifyListeners();
      return true;
    }

    final existing = AppUser.fromMap(existingDoc.id, existingDoc.data()!);
    final mergedName = (existing.name.trim().isEmpty ||
            existing.name == 'ผู้ใช้งาน HUG JORN')
        ? googleName
        : existing.name;
    final mergedEmail =
        existing.email.trim().isEmpty ? googleEmail : existing.email;
    final mergedPhoto =
        googlePhoto.isNotEmpty ? googlePhoto : existing.photoUrl;
    final mergedPhone =
        existing.phone.trim().isEmpty ? googlePhone : existing.phone;

    final updatedUser = existing.copyWith(
      name: mergedName,
      email: mergedEmail,
      phone: mergedPhone,
      photoUrl: mergedPhoto,
      authProvider: provider,
    );

    await userDocRef.update({
      'name': updatedUser.name,
      'email': updatedUser.email,
      'role': existing.role.name, // คงสิทธิ์เดิมไว้เสมอ (ผ่าน Firestore Rules)
      'phone': updatedUser.phone,
      'photoUrl': updatedUser.photoUrl,
      'authProvider': updatedUser.authProvider,
      'lastLoginAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final changed = currentUser?.id != updatedUser.id ||
        currentUser?.role != updatedUser.role;
    currentUser = updatedUser;
    role = updatedUser.role;
    if (changed) _listenUserScopedCollections(updatedUser);
    notifyListeners();
    return false;
  }

  /// เข้าสู่ระบบ / ลงทะเบียนอัตโนมัติด้วยบัญชี Google และจำสถานะการล็อกอินไว้
  Future<({String? error, bool isNewUser, bool redirected})> loginWithGoogle({
    UserRole preferredRole = UserRole.member,
    String phone = '',
    String foundationName = '',
  }) async {
    if (!firebaseReady) {
      return (
        error: 'ยังไม่ได้เชื่อมต่อ Firebase กรุณาตรวจสอบการตั้งค่า',
        isNewUser: false,
        redirected: false,
      );
    }

    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile')
      ..setCustomParameters({'prompt': 'select_account'});

    _syncingAuthProfile = true;
    try {
      UserCredential cred;
      if (kIsWeb) {
        try {
          await _auth.setPersistence(Persistence.LOCAL);
        } catch (e) {
          debugPrint('Set web persistence warning: $e');
        }
        try {
          cred = await _auth.signInWithPopup(provider);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'popup-blocked') {
            await _auth.signInWithRedirect(provider);
            return (error: null, isNewUser: false, redirected: true);
          }
          rethrow;
        }
      } else if (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) {
        cred = await _auth.signInWithProvider(provider);
      } else {
        return (
          error:
              'การเข้าสู่ระบบด้วย Google รองรับบน Web, Android และ iOS (กรุณาใช้อีเมล/รหัสผ่านบนแพลตฟอร์มนี้)',
          isNewUser: false,
          redirected: false,
        );
      }

      final firebaseUser = cred.user;
      if (firebaseUser == null) {
        return (
          error: 'ไม่พบข้อมูลบัญชี Google กรุณาลองใหม่อีกครั้ง',
          isNewUser: false,
          redirected: false,
        );
      }

      final isNewUser = await _syncUserProfileFromFirebaseUser(
        firebaseUser,
        preferredRole: preferredRole,
        phone: phone,
        foundationName: foundationName,
      );
      return (error: null, isNewUser: isNewUser, redirected: false);
    } on FirebaseAuthException catch (e) {
      return (
        error: _thaiAuthError(e),
        isNewUser: false,
        redirected: false,
      );
    } catch (e) {
      return (
        error: 'เข้าสู่ระบบด้วย Google ไม่สำเร็จ: $e',
        isNewUser: false,
        redirected: false,
      );
    } finally {
      _syncingAuthProfile = false;
    }
  }

  Future<String?> login(String email, String password) async {
    if (!firebaseReady) {
      return 'ยังไม่ได้เชื่อมต่อ Firebase กรุณาตรวจสอบการตั้งค่า';
    }
    try {
      if (kIsWeb) {
        try {
          await _auth.setPersistence(Persistence.LOCAL);
        } catch (_) {}
      }
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return null;
    } on FirebaseAuthException catch (e) {
      return _thaiAuthError(e);
    } catch (e) {
      return 'เข้าสู่ระบบไม่สำเร็จ: $e';
    }
  }

  Future<String?> register({
    required String name,
    required String email,
    required String password,
    required UserRole userRole,
    String phone = '',
    String foundationName = '',
  }) async {
    if (!firebaseReady) {
      return 'ยังไม่ได้เชื่อมต่อ Firebase กรุณาตรวจสอบการตั้งค่า';
    }
    _syncingAuthProfile = true;
    try {
      if (kIsWeb) {
        try {
          await _auth.setPersistence(Persistence.LOCAL);
        } catch (_) {}
      }
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = cred.user!.uid;
      await cred.user!.updateDisplayName(name.trim());

      final newUser = AppUser(
        id: uid,
        name: name.trim(),
        email: email.trim().toLowerCase(),
        role: userRole,
        phone: phone.trim(),
        foundationName: foundationName.trim(),
        authProvider: 'password',
      );

      await _db.collection('users').doc(uid).set({
        ...newUser.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'lastLoginAt': FieldValue.serverTimestamp(),
      });

      final changed =
          currentUser?.id != newUser.id || currentUser?.role != newUser.role;
      currentUser = newUser;
      role = newUser.role;
      if (changed) _listenUserScopedCollections(newUser);
      notifyListeners();
      return null;
    } on FirebaseAuthException catch (e) {
      return _thaiAuthError(e);
    } catch (e) {
      return 'ลงทะเบียนไม่สำเร็จ: $e';
    } finally {
      _syncingAuthProfile = false;
    }
  }

  Future<String?> updateProfile({
    required String name,
    String phone = '',
    String foundationName = '',
  }) async {
    final user = currentUser;
    if (!firebaseReady || user == null) {
      return 'ยังไม่ได้เข้าสู่ระบบหรือเชื่อมต่อ Firebase';
    }
    try {
      final cleanName = name.trim();
      final cleanPhone = phone.trim();
      final cleanFoundation = foundationName.trim();
      await _db.collection('users').doc(user.id).update({
        'name': cleanName,
        'phone': cleanPhone,
        'foundationName': cleanFoundation,
        'role': user.role.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await _auth.currentUser?.updateDisplayName(cleanName);
      currentUser = user.copyWith(
        name: cleanName,
        phone: cleanPhone,
        foundationName: cleanFoundation,
      );
      notifyListeners();
      return null;
    } catch (e) {
      return 'อัปเดตโปรไฟล์ไม่สำเร็จ: $e';
    }
  }

  Future<String?> sendPasswordReset(String email) async {
    if (!firebaseReady) return 'ยังไม่ได้เชื่อมต่อ Firebase';
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return null;
    } on FirebaseAuthException catch (e) {
      return _thaiAuthError(e);
    } catch (e) {
      return 'ไม่สามารถส่งอีเมลรีเซ็ตรหัสผ่านได้: $e';
    }
  }

  Future<void> logout() async {
    if (firebaseReady) {
      await _auth.signOut();
    } else {
      currentUser = null;
      role = UserRole.member;
      notifyListeners();
    }
  }

  Future<String?> updateUserRole(String uid, UserRole newRole) async {
    if (!firebaseReady) return 'ยังไม่ได้เชื่อมต่อ Firebase';
    try {
      await _db.collection('users').doc(uid).update({
        'role': newRole.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'อัปเดตบทบาทไม่สำเร็จ: $e';
    }
  }

  String _thaiAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
        return 'ไม่พบบัญชีอีเมลนี้ในระบบ กรุณาลงทะเบียนใหม่';
      case 'wrong-password':
      case 'invalid-credential':
        return 'อีเมลหรือรหัสผ่านไม่ถูกต้อง';
      case 'email-already-in-use':
        return 'อีเมลนี้ถูกลงทะเบียนใช้งานแล้ว';
      case 'account-exists-with-different-credential':
        return 'อีเมลนี้เคยลงทะเบียนด้วยวิธีอื่นแล้ว กรุณาเข้าสู่ระบบด้วยอีเมลและรหัสผ่าน';
      case 'invalid-email':
        return 'รูปแบบอีเมลไม่ถูกต้อง';
      case 'weak-password':
        return 'รหัสผ่านอ่อนเกินไป (ต้องมีอย่างน้อย 6 ตัวอักษร)';
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
      case 'canceled':
      case 'user-cancelled':
        return 'ยกเลิกการเข้าสู่ระบบด้วย Google';
      case 'popup-blocked':
        return 'เบราว์เซอร์บล็อกหน้าต่างเข้าสู่ระบบ Google กรุณาอนุญาตป๊อปอัปแล้วลองใหม่';
      case 'unauthorized-domain':
        return 'โดเมนนี้ยังไม่ได้รับอนุญาตใน Firebase Console (Authentication > Settings > Authorized domains)';
      case 'operation-not-allowed':
        return 'ยังไม่ได้เปิดใช้งาน Google Sign-In หรือ Email/Password ใน Firebase Console > Authentication > Sign-in method';
      case 'network-request-failed':
        return 'ไม่สามารถเชื่อมต่ออินเทอร์เน็ตได้ กรุณาลองใหม่';
      case 'too-many-requests':
        return 'ลองเข้าสู่ระบบหลายครั้งเกินไป กรุณารอสักครู่';
      default:
        return e.message ?? 'เกิดข้อผิดพลาดในการยืนยันตัวตน (${e.code})';
    }
  }

  // ------------------------------------------------------- ระบบสัตว์เลี้ยงผู้ใช้
  Future<String?> addUserPet(UserPet pet) async {
    final uid = currentUser?.id ?? '';
    if (!firebaseReady) {
      userPets.insert(0, pet);
      notifyListeners();
      return null;
    }
    try {
      String? imageUrl = pet.imageUrl;
      if (pet.image != null) {
        imageUrl = await FirebaseMediaService.uploadImage(
          bytes: pet.image!,
          storagePath: 'user_pets/$uid/${pet.id}.jpg',
        );
      }
      final toSave = UserPet(
        id: pet.id,
        petCode: pet.petCode,
        name: pet.name,
        type: pet.type,
        breed: pet.breed,
        microchipNo: pet.microchipNo,
        physicalFeatures: pet.physicalFeatures,
        ownerUid: uid,
        imageUrl: imageUrl,
        createdAt: pet.createdAt,
      );
      await _db.collection('user_pets').doc(pet.id).set(toSave.toMap());
      return null;
    } catch (e) {
      return 'ลงทะเบียนสัตว์เลี้ยงไม่สำเร็จ: $e';
    }
  }

  // ---------------------------------------------------------------- ตำแหน่ง GPS
  void setUserLocation(LatLng loc) {
    userLocation = loc;
    hasRealLocation = true;
    notifyListeners();
  }

  /// คำนวณวงพื้นที่ความหนาแน่นแบบไดนามิกจากตำแหน่งหมุดสัตว์จรจัดจริงทั้งหมด
  List<DensityZone> computeDensityZones(List<StrayReport> items) {
    if (items.isEmpty) return const [];

    const clusterDistanceMeters = 450.0;
    final visited = List<bool>.filled(items.length, false);
    final zones = <DensityZone>[];

    for (var i = 0; i < items.length; i++) {
      if (visited[i]) continue;
      visited[i] = true;

      final cluster = <StrayReport>[items[i]];
      final queue = <int>[i];
      while (queue.isNotEmpty) {
        final cur = queue.removeAt(0);
        for (var j = 0; j < items.length; j++) {
          if (visited[j]) continue;
          final d = distanceBetween(items[cur].location, items[j].location);
          if (d <= clusterDistanceMeters) {
            visited[j] = true;
            cluster.add(items[j]);
            queue.add(j);
          }
        }
      }

      var sumLat = 0.0;
      var sumLng = 0.0;
      for (final s in cluster) {
        sumLat += s.location.latitude;
        sumLng += s.location.longitude;
      }
      final center = LatLng(sumLat / cluster.length, sumLng / cluster.length);

      var maxSpread = 0.0;
      for (final s in cluster) {
        final d = distanceBetween(center, s.location);
        if (d > maxSpread) maxSpread = d;
      }

      final hasUrgent = cluster.any((s) => s.status == StrayStatus.urgent);
      final hasNeedCare = cluster.any(
        (s) => s.status == StrayStatus.injured || s.status == StrayStatus.sick,
      );

      final String level;
      final String name;
      final double minRadius;
      if (cluster.length >= 3 || hasUrgent) {
        level = 'high';
        name = 'พื้นที่พบสัตว์จำนวนมาก (${cluster.length} เคส)';
        minRadius = 280;
      } else if (cluster.length == 2 || hasNeedCare) {
        level = 'medium';
        name = 'พื้นที่ความหนาแน่นปานกลาง (${cluster.length} เคส)';
        minRadius = 230;
      } else {
        level = 'low';
        name = 'พื้นที่ความหนาแน่นน้อย (${cluster.length} เคส)';
        minRadius = 180;
      }

      final radius = math.min(600.0, math.max(minRadius, maxSpread + 120.0));
      zones.add(DensityZone(
        name: name,
        center: center,
        radiusMeters: radius,
        densityLevel: level,
        animalCount: cluster.length,
      ));
    }

    return zones;
  }

  List<DensityZone> get densityZones => computeDensityZones(strays);

  double distanceTo(LatLng p) => distanceBetween(userLocation, p);

  // ------------------------------------------------------- UC1 สัตว์จรจัด
  Future<String?> addStray(StrayReport r) async {
    if (!firebaseReady) {
      strays.insert(0, r);
      notifyListeners();
      return null;
    }
    try {
      String? imageUrl = r.imageUrl;
      if (r.image != null) {
        imageUrl = await FirebaseMediaService.uploadImage(
          bytes: r.image!,
          storagePath: 'stray_reports/${r.id}.jpg',
        );
      }
      final toSave = StrayReport(
        id: r.id,
        type: r.type,
        description: r.description,
        symptoms: r.symptoms,
        status: r.status,
        location: r.location,
        reportedAt: r.reportedAt,
        imageUrl: imageUrl,
        reportedByUid: currentUser?.id ?? '',
        reportedByName: currentUser?.name ?? '',
        isSample: r.isSample,
      );
      await _db.collection('stray_reports').doc(r.id).set(toSave.toMap());
      return null;
    } catch (e) {
      return 'บันทึกตำแหน่งสัตว์จรจัดไม่สำเร็จ: $e';
    }
  }

  Future<String?> removeStray(String id) async {
    final target = strays.where((s) => s.id == id).firstOrNull;
    if (!firebaseReady) {
      strays.removeWhere((s) => s.id == id);
      notifyListeners();
      return null;
    }
    try {
      await _db.collection('stray_reports').doc(id).delete();
      await FirebaseMediaService.deleteByUrl(target?.imageUrl);
      return null;
    } catch (e) {
      return 'ลบรายงานไม่สำเร็จ: $e';
    }
  }

  /// สัตว์จรจัดเรียงจากใกล้ไปไกล
  List<StrayReport> strayByDistance() =>
      [...strays]..sort((a, b) =>
          distanceTo(a.location).compareTo(distanceTo(b.location)));

  // --------------------------------------------------------- UC2 สัตว์หาย
  Future<String?> addLostPet(LostPet p) async {
    if (!firebaseReady) {
      lostPets.insert(0, p);
      notifyListeners();
      return null;
    }
    try {
      final rawImages = p.allImages;
      var imageUrls = p.allImageUrls;
      if (rawImages.isNotEmpty) {
        imageUrls = await FirebaseMediaService.uploadMultipleImages(
          images: rawImages,
          folderPath: 'lost_pets/${p.id}',
        );
      }

      // คำนวณลายเซ็นภาพ (Color Histogram + aHash) เพื่อเก็บลง Firestore
      // ช่วยให้ระบบวิเคราะห์ความคล้ายคลึงทำงานได้ทันทีบนทุกอุปกรณ์โดยไม่ติด CORS
      Map<String, dynamic>? sigMap = p.signatureData;
      if (sigMap == null && p.primaryImage != null) {
        final sig = await compute(SimilarityService.fromBytes, p.primaryImage!);
        sigMap = sig?.toMap();
      }

      final toSave = LostPet(
        id: p.id,
        name: p.name,
        type: p.type,
        breed: p.breed,
        age: p.age,
        disease: p.disease,
        lostAt: p.lostAt,
        lastSeenPlace: p.lastSeenPlace,
        contact: p.contact,
        imageUrl: imageUrls.isNotEmpty ? imageUrls.first : null,
        imageUrls: imageUrls,
        ownerUid: currentUser?.id ?? '',
        status: p.status,
        signatureData: sigMap,
        seedColor: p.seedColor,
      );

      await _db.collection('lost_pets').doc(p.id).set(toSave.toMap());
      return null;
    } catch (e) {
      return 'สร้างประกาศสัตว์หายไม่สำเร็จ: $e';
    }
  }

  Future<String?> removeLostPet(String id) async {
    final target = lostPets.where((p) => p.id == id).firstOrNull;
    if (!firebaseReady) {
      lostPets.removeWhere((p) => p.id == id);
      notifyListeners();
      return null;
    }
    try {
      await _db.collection('lost_pets').doc(id).delete();
      for (final url in target?.allImageUrls ?? const <String>[]) {
        await FirebaseMediaService.deleteByUrl(url);
      }
      return null;
    } catch (e) {
      return 'ลบประกาศไม่สำเร็จ: $e';
    }
  }

  // ------------------------------------------------------- UC3 หาบ้าน
  Future<String?> addAdoption(AdoptionPet p) async {
    if (!firebaseReady) {
      adoptions.insert(0, p);
      notifyListeners();
      return null;
    }
    try {
      String? imageUrl = p.imageUrl;
      if (p.image != null) {
        imageUrl = await FirebaseMediaService.uploadImage(
          bytes: p.image!,
          storagePath: 'adoptions/${p.id}.jpg',
        );
      }
      final toSave = AdoptionPet(
        id: p.id,
        name: p.name,
        type: p.type,
        breed: p.breed,
        age: p.age,
        sex: p.sex,
        vaccinated: p.vaccinated,
        sterilized: p.sterilized,
        health: p.health,
        foundationId: p.foundationId,
        location: p.location,
        imageUrl: imageUrl,
        createdByUid: currentUser?.id ?? '',
        status: p.status,
        createdAt: p.createdAt,
      );
      await _db.collection('adoptions').doc(p.id).set(toSave.toMap());
      return null;
    } catch (e) {
      return 'สร้างประกาศหาบ้านไม่สำเร็จ: $e';
    }
  }

  Future<String?> removeAdoption(String id) async {
    final target = adoptions.where((a) => a.id == id).firstOrNull;
    if (!firebaseReady) {
      adoptions.removeWhere((a) => a.id == id);
      requestedAdoptionIds.remove(id);
      notifyListeners();
      return null;
    }
    try {
      await _db.collection('adoptions').doc(id).delete();
      await FirebaseMediaService.deleteByUrl(target?.imageUrl);
      return null;
    } catch (e) {
      return 'ลบประกาศหาบ้านไม่สำเร็จ: $e';
    }
  }

  bool hasRequestedAdoption(String adoptionId) =>
      requestedAdoptionIds.contains(adoptionId);

  Future<String?> submitAdoptionRequest({
    required AdoptionPet pet,
    required String requesterName,
    required String phone,
    String note = '',
  }) async {
    final req = AdoptionRequest(
      id: _newId('req'),
      adoptionId: pet.id,
      petName: pet.name,
      foundationId: pet.foundationId,
      requesterUid: currentUser?.id ?? '',
      requesterName: requesterName.trim(),
      phone: phone.trim(),
      note: note.trim(),
    );

    if (!firebaseReady) {
      adoptionRequests.insert(0, req);
      requestedAdoptionIds.add(pet.id);
      notifyListeners();
      return null;
    }
    try {
      await _db.collection('adoption_requests').doc(req.id).set(req.toMap());
      requestedAdoptionIds.add(pet.id);
      notifyListeners();
      return null;
    } catch (e) {
      return 'ส่งคำขอรับเลี้ยงไม่สำเร็จ: $e';
    }
  }

  Future<String?> updateAdoptionRequestStatus(
    String requestId,
    String status,
  ) async {
    if (!firebaseReady) return null;
    try {
      await _db.collection('adoption_requests').doc(requestId).update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'อัปเดตสถานะคำขอไม่สำเร็จ: $e';
    }
  }

  // ---------------------------------------------------- UC4 มูลนิธิ (Admin)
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

  /// คืนค่าข้อความผิดพลาด หรือ null ถ้าบันทึกสำเร็จ
  Future<String?> saveFoundation(Foundation f) async {
    final dup = foundations.any((o) =>
        o.id != f.id &&
        (o.name.trim() == f.name.trim() ||
            o.licenseNo.trim() == f.licenseNo.trim()));
    if (dup) return 'ข้อมูลซ้ำ: ชื่อมูลนิธิหรือเลขที่ใบอนุญาตมีอยู่ในระบบแล้ว';

    if (!firebaseReady) {
      final i = foundations.indexWhere((o) => o.id == f.id);
      if (i >= 0) {
        foundations[i] = f;
      } else {
        foundations.add(f);
      }
      notifyListeners();
      return null;
    }

    try {
      String? documentUrl = f.documentUrl;
      if (f.document != null) {
        documentUrl = await FirebaseMediaService.uploadImage(
          bytes: f.document!,
          storagePath: 'foundation_docs/${f.id}.jpg',
        );
      }
      final toSave = f.copyWith(
        documentUrl: documentUrl,
        createdByUid: f.createdByUid.isEmpty
            ? (currentUser?.id ?? '')
            : f.createdByUid,
      );
      await _db.collection('foundations').doc(f.id).set(toSave.toMap());
      return null;
    } catch (e) {
      return 'บันทึกข้อมูลมูลนิธิไม่สำเร็จ: $e';
    }
  }

  Future<String?> setFoundationApproved(String id, bool approved) async {
    if (!firebaseReady) {
      final i = foundations.indexWhere((o) => o.id == id);
      if (i >= 0) {
        foundations[i] = foundations[i].copyWith(approved: approved);
        notifyListeners();
      }
      return null;
    }
    try {
      await _db.collection('foundations').doc(id).update({
        'approved': approved,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'อัปเดตสถานะมูลนิธิไม่สำเร็จ: $e';
    }
  }

  Future<String?> removeFoundation(String id) async {
    final target = foundations.where((f) => f.id == id).firstOrNull;
    if (!firebaseReady) {
      foundations.removeWhere((f) => f.id == id);
      notifyListeners();
      return null;
    }
    try {
      await _db.collection('foundations').doc(id).delete();
      await FirebaseMediaService.deleteByUrl(target?.documentUrl);
      return null;
    } catch (e) {
      return 'ลบข้อมูลมูลนิธิไม่สำเร็จ: $e';
    }
  }

  // ------------------------------------------------ เติมข้อมูลตั้งต้นลง Firestore
  /// สำหรับผู้ดูแลระบบเติมข้อมูลตัวอย่างเริ่มต้น (พื้นที่ ม.รามคำแหง หัวหมาก)
  Future<String?> seedSampleDataToFirestore() async {
    if (!firebaseReady) return 'ยังไม่ได้เชื่อมต่อ Firebase';
    try {
      final batch = _db.batch();
      final center = defaultLocation;
      LatLng at(double dLat, double dLng) =>
          LatLng(center.latitude + dLat, center.longitude + dLng);
      final now = DateTime.now();

      final f1 = Foundation(
        id: 'foundation-rakjorn',
        name: 'มูลนิธิรักษ์น้องจร',
        address: 'แขวงหัวหมาก เขตบางกะปิ กรุงเทพฯ',
        licenseNo: 'มน.0001/2565',
        email: 'contact@rakjorn.org',
        location: at(0.008, 0.005),
        approved: true,
        createdByUid: currentUser?.id ?? '',
      );
      final f2 = Foundation(
        id: 'foundation-baanoon',
        name: 'มูลนิธิบ้านอุ่นสัตว์',
        address: 'แขวงรามคำแหง เขตบางกะปิ กรุงเทพฯ',
        licenseNo: 'มน.0042/2566',
        email: 'hello@baanoon.org',
        location: at(0.015, -0.006),
        approved: true,
        createdByUid: currentUser?.id ?? '',
      );
      final f3 = Foundation(
        id: 'foundation-catvolunteer',
        name: 'กลุ่มอาสาช่วยแมวจร',
        address: 'เขตสวนหลวง กรุงเทพฯ',
        licenseNo: 'มน.0107/2568',
        email: 'catvolunteer@example.com',
        location: at(-0.012, 0.004),
        approved: false,
        createdByUid: currentUser?.id ?? '',
      );
      for (final f in [f1, f2, f3]) {
        batch.set(_db.collection('foundations').doc(f.id), f.toMap());
      }

      final sampleStrays = [
        StrayReport(
          id: 'sample-stray-1',
          type: AnimalType.dog,
          description: 'สีน้ำตาล หน้า ม.รามคำแหง',
          status: StrayStatus.normal,
          location: at(0.0022, 0.0020),
          reportedAt: now.subtract(const Duration(minutes: 15)),
          reportedByUid: currentUser?.id ?? '',
          reportedByName: currentUser?.name ?? 'ระบบตัวอย่าง',
          isSample: true,
        ),
        StrayReport(
          id: 'sample-stray-2',
          type: AnimalType.dog,
          description: 'สีขาวดำ ซอยรามคำแหง 24',
          symptoms: 'ผอม ไม่มีปลอกคอ ต้องการอาหาร',
          status: StrayStatus.sick,
          location: at(0.0028, 0.0026),
          reportedAt: now.subtract(const Duration(minutes: 45)),
          reportedByUid: currentUser?.id ?? '',
          reportedByName: currentUser?.name ?? 'ระบบตัวอย่าง',
          isSample: true,
        ),
        StrayReport(
          id: 'sample-stray-3',
          type: AnimalType.cat,
          description: 'สีเทา ขาหลังมีแผล',
          symptoms: 'มีแผลถลอกที่ขาหลังซ้าย',
          status: StrayStatus.injured,
          location: at(0.0019, 0.0029),
          reportedAt: now.subtract(const Duration(hours: 1)),
          reportedByUid: currentUser?.id ?? '',
          reportedByName: currentUser?.name ?? 'ระบบตัวอย่าง',
          isSample: true,
        ),
        StrayReport(
          id: 'sample-stray-4',
          type: AnimalType.cat,
          description: 'สีส้มลายเสือ หลัง กกท.',
          symptoms: 'ขาหลังเจ็บ เดินกะเผลก',
          status: StrayStatus.injured,
          location: at(-0.0032, 0.0025),
          reportedAt: now.subtract(const Duration(hours: 2)),
          reportedByUid: currentUser?.id ?? '',
          reportedByName: currentUser?.name ?? 'ระบบตัวอย่าง',
          isSample: true,
        ),
      ];
      for (final s in sampleStrays) {
        batch.set(_db.collection('stray_reports').doc(s.id), s.toMap());
      }

      final sampleAdoptions = [
        AdoptionPet(
          id: 'sample-adopt-1',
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
          createdByUid: currentUser?.id ?? '',
        ),
        AdoptionPet(
          id: 'sample-adopt-2',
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
          createdByUid: currentUser?.id ?? '',
        ),
      ];
      for (final a in sampleAdoptions) {
        batch.set(_db.collection('adoptions').doc(a.id), a.toMap());
      }

      await batch.commit();
      return null;
    } catch (e) {
      return 'เติมข้อมูลตัวอย่างไม่สำเร็จ: $e';
    }
  }
}
