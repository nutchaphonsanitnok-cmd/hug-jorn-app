import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import '../services/firebase_media_service.dart';
import '../services/saved_accounts_service.dart';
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
  final List<ChatRoom> chatRooms = [];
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
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _chatRoomsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _foundationChatSub;
  final Map<String, ChatRoom> _directRoomMap = {};
  final Map<String, ChatRoom> _foundationRoomMap = {};
  final List<SavedAccount> savedAccounts = [];
  String? _pendingEmail;
  String? _pendingPassword;

  /// โหลดรายการบัญชีที่เคยเข้าสู่ระบบบนอุปกรณ์นี้
  Future<void> loadSavedAccounts() async {
    final loaded = await SavedAccountsService.load();
    savedAccounts
      ..clear()
      ..addAll(loaded);
    notifyListeners();
  }

  Future<void> _rememberAccount(AppUser user, {String? password}) async {
    final cleanEmail = user.email.trim().toLowerCase();
    String? effectivePass = password;
    if (effectivePass == null &&
        _pendingEmail != null &&
        _pendingEmail == cleanEmail) {
      effectivePass = _pendingPassword;
      _pendingEmail = null;
      _pendingPassword = null;
    }
    final updated = await SavedAccountsService.saveAccount(
      user,
      password: effectivePass,
    );
    savedAccounts
      ..clear()
      ..addAll(updated);
    notifyListeners();
  }

  Future<void> removeSavedAccount(String email) async {
    final updated = await SavedAccountsService.removeAccount(email);
    savedAccounts
      ..clear()
      ..addAll(updated);
    notifyListeners();
  }

  /// เริ่มต้นการเชื่อมต่อ Real-time Snapshot Listeners กับ Firebase
  Future<void> initFirebase() async {
    await loadSavedAccounts();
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
      chatRooms.clear();
      _directRoomMap.clear();
      _foundationRoomMap.clear();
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
          unawaited(_rememberAccount(loaded));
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

    _listenChatRooms(user);
  }

  void _rebuildChatRooms() {
    final merged = <String, ChatRoom>{
      ..._directRoomMap,
      ..._foundationRoomMap,
    };
    final list = merged.values.toList()
      ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    chatRooms
      ..clear()
      ..addAll(list);
    notifyListeners();
  }

  void _listenChatRooms(AppUser user) {
    _chatRoomsSub?.cancel();
    _foundationChatSub?.cancel();
    _directRoomMap.clear();
    _foundationRoomMap.clear();

    // ห้องแชทที่ผู้ใช้มีส่วนร่วมโดยตรง
    _chatRoomsSub = _db
        .collection('chat_rooms')
        .where('participantUids', arrayContains: user.id)
        .snapshots()
        .listen(
      (snap) {
        _directRoomMap
          ..clear()
          ..addEntries(
            snap.docs.map((d) => MapEntry(d.id, ChatRoom.fromMap(d.id, d.data()))),
          );
        _rebuildChatRooms();
      },
      onError: (Object e) => debugPrint('chat_rooms stream error: $e'),
    );

    // เจ้าหน้าที่มูลนิธิและแอดมินสามารถเห็นห้องแชทประสานงานมูลนิธิได้
    if (user.role == UserRole.foundation || user.role == UserRole.admin) {
      _foundationChatSub = _db
          .collection('chat_rooms')
          .where('roomType', isEqualTo: 'foundation')
          .snapshots()
          .listen(
        (snap) {
          _foundationRoomMap
            ..clear()
            ..addEntries(
              snap.docs
                  .map((d) => MapEntry(d.id, ChatRoom.fromMap(d.id, d.data()))),
            );
          _rebuildChatRooms();
        },
        onError: (Object e) =>
            debugPrint('foundation chat_rooms stream error: $e'),
      );
    }
  }

  Future<void> _cancelUserScopedSubs() async {
    await _profileSub?.cancel();
    await _userPetsSub?.cancel();
    await _adoptionReqSub?.cancel();
    await _usersSub?.cancel();
    await _chatRoomsSub?.cancel();
    await _foundationChatSub?.cancel();
    _profileSub = null;
    _userPetsSub = null;
    _adoptionReqSub = null;
    _usersSub = null;
    _chatRoomsSub = null;
    _foundationChatSub = null;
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
    String? loginHint,
  }) async {
    if (!firebaseReady) {
      return (
        error: 'ยังไม่ได้เชื่อมต่อ Firebase กรุณาตรวจสอบการตั้งค่า',
        isNewUser: false,
        redirected: false,
      );
    }

    final customParams = <String, String>{'prompt': 'select_account'};
    if (loginHint != null && loginHint.trim().isNotEmpty) {
      customParams['login_hint'] = loginHint.trim();
    }
    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile')
      ..setCustomParameters(customParams);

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
        final googleSignIn = GoogleSignIn(
          scopes: const ['email', 'profile'],
          serverClientId: defaultTargetPlatform == TargetPlatform.android
              ? '855757301228-c1sc02te35qp3u4cg29ggsojtsimoki9.apps.googleusercontent.com'
              : null,
        );
        // ล้างแคชบัญชีเดิมก่อนเพื่อให้หน้าเลือกบัญชี Google แสดงทุกครั้ง
        try {
          await googleSignIn.signOut();
        } catch (_) {}
        final googleUser = await googleSignIn.signIn();
        if (googleUser == null) {
          return (
            error: 'ยกเลิกการเข้าสู่ระบบด้วย Google',
            isNewUser: false,
            redirected: false,
          );
        }
        final googleAuth = await googleUser.authentication;
        if (googleAuth.idToken == null && googleAuth.accessToken == null) {
          return (
            error: 'ไม่สามารถรับโทเค็นยืนยันตัวตนจาก Google ได้ กรุณาลองใหม่',
            isNewUser: false,
            redirected: false,
          );
        }
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        cred = await _auth.signInWithCredential(credential);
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
      if (currentUser != null) {
        unawaited(_rememberAccount(currentUser!));
      }
      return (error: null, isNewUser: isNewUser, redirected: false);
    } on FirebaseAuthException catch (e) {
      return (
        error: _thaiAuthError(e),
        isNewUser: false,
        redirected: false,
      );
    } on PlatformException catch (e) {
      final msg = '${e.code} ${e.message ?? ''} ${e.details ?? ''}';
      if (e.code == 'sign_in_canceled') {
        return (
          error: 'ยกเลิกการเข้าสู่ระบบด้วย Google',
          isNewUser: false,
          redirected: false,
        );
      }
      if (msg.contains('ApiException: 10') ||
          msg.contains('12500') ||
          e.code == 'sign_in_failed') {
        return (
          error:
              'เข้าสู่ระบบด้วย Google ไม่สำเร็จ (รหัส 10): ยังไม่ได้ลงทะเบียนแอป Android และค่า SHA-1 ใน Firebase Console หรือยังไม่ได้ใส่ไฟล์ google-services.json',
          isNewUser: false,
          redirected: false,
        );
      }
      if (e.code == 'network_error' || msg.contains('ApiException: 7')) {
        return (
          error: 'ไม่สามารถเชื่อมต่ออินเทอร์เน็ตได้ กรุณาตรวจสอบสัญญาณแล้วลองใหม่',
          isNewUser: false,
          redirected: false,
        );
      }
      return (
        error: 'เข้าสู่ระบบด้วย Google ไม่สำเร็จ: ${e.message ?? e.code}',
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
      final cleanEmail = email.trim().toLowerCase();
      _pendingEmail = cleanEmail;
      _pendingPassword = password;
      if (kIsWeb) {
        try {
          await _auth.setPersistence(Persistence.LOCAL);
        } catch (_) {}
      }
      final cred = await _auth.signInWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );
      final fbUser = cred.user;
      if (fbUser != null) {
        unawaited(_rememberAccount(
          AppUser(
            id: fbUser.uid,
            name: fbUser.displayName ?? cleanEmail,
            email: cleanEmail,
            role: UserRole.member,
            photoUrl: fbUser.photoURL ?? '',
            authProvider: 'password',
          ),
          password: password,
        ));
      }
      return null;
    } on FirebaseAuthException catch (e) {
      _pendingEmail = null;
      _pendingPassword = null;
      return _thaiAuthError(e);
    } catch (e) {
      _pendingEmail = null;
      _pendingPassword = null;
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
      unawaited(_rememberAccount(newUser, password: password));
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

  /// อัปโหลดและเปลี่ยนรูปโปรไฟล์ (รองรับทั้ง Firebase Storage และ Base64 fallback บน Spark plan)
  Future<String?> updateProfilePhoto(Uint8List bytes) async {
    final user = currentUser;
    if (!firebaseReady || user == null) {
      return 'ยังไม่ได้เข้าสู่ระบบหรือเชื่อมต่อ Firebase';
    }
    try {
      final url = await FirebaseMediaService.uploadImage(
        bytes: bytes,
        storagePath:
            'user_avatars/${user.id}/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
        maxFallbackBytes: 120 * 1024,
      );
      if (url.isEmpty) {
        return 'ไม่สามารถอัปโหลดรูปโปรไฟล์ได้ กรุณาลองใหม่';
      }
      await _db.collection('users').doc(user.id).update({
        'photoUrl': url,
        'role': user.role.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (url.startsWith('http')) {
        try {
          await _auth.currentUser?.updatePhotoURL(url);
        } catch (_) {}
      }
      currentUser = user.copyWith(photoUrl: url);
      notifyListeners();
      return null;
    } catch (e) {
      return 'เปลี่ยนรูปโปรไฟล์ไม่สำเร็จ: $e';
    }
  }

  /// ลบรูปโปรไฟล์กลับเป็นค่าเริ่มต้น
  Future<String?> removeProfilePhoto() async {
    final user = currentUser;
    if (!firebaseReady || user == null) {
      return 'ยังไม่ได้เข้าสู่ระบบหรือเชื่อมต่อ Firebase';
    }
    try {
      await _db.collection('users').doc(user.id).update({
        'photoUrl': '',
        'role': user.role.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      try {
        await _auth.currentUser?.updatePhotoURL(null);
      } catch (_) {}
      currentUser = user.copyWith(photoUrl: '');
      notifyListeners();
      return null;
    } catch (e) {
      return 'ลบรูปโปรไฟล์ไม่สำเร็จ: $e';
    }
  }

  /// เปลี่ยนอีเมลบัญชีผู้ใช้ (ส่งลิงก์ยืนยันไปยังอีเมลใหม่ตามมาตรฐานความปลอดภัย Firebase Auth)
  Future<String?> changeEmail({
    required String newEmail,
    String currentPassword = '',
  }) async {
    final user = currentUser;
    final fbUser = _auth.currentUser;
    if (!firebaseReady || user == null || fbUser == null) {
      return 'ยังไม่ได้เข้าสู่ระบบหรือเชื่อมต่อ Firebase';
    }
    final cleanEmail = newEmail.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      return 'รูปแบบอีเมลไม่ถูกต้อง';
    }
    if (cleanEmail.toLowerCase() == user.email.toLowerCase()) {
      return 'อีเมลใหม่ต้องแตกต่างจากอีเมลเดิม';
    }
    if (user.authProvider == 'google') {
      return 'บัญชีนี้เข้าสู่ระบบด้วย Google ไม่สามารถเปลี่ยนอีเมลตรงนี้ได้ (สามารถเลือก "เปลี่ยนบัญชีผู้ใช้" เพื่อสลับบัญชี Google แทน)';
    }

    try {
      if (currentPassword.isNotEmpty && user.email.isNotEmpty) {
        final cred = EmailAuthProvider.credential(
          email: user.email,
          password: currentPassword,
        );
        await fbUser.reauthenticateWithCredential(cred);
      }
      await fbUser.verifyBeforeUpdateEmail(cleanEmail);
      await _db.collection('users').doc(user.id).update({
        'email': cleanEmail,
        'role': user.role.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      currentUser = user.copyWith(email: cleanEmail);
      notifyListeners();
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        return 'เพื่อความปลอดภัย กรุณากรอกรหัสผ่านปัจจุบันเพื่อยืนยันตัวตนก่อนเปลี่ยนอีเมล';
      }
      return _thaiAuthError(e);
    } catch (e) {
      return 'เปลี่ยนอีเมลไม่สำเร็จ: $e';
    }
  }

  /// สลับบัญชี Google ทันที (ออกจากเซสชันเดิมแล้วเปิดหน้าเลือกบัญชี Google ใหม่)
  Future<({String? error, bool isNewUser, bool redirected})>
      switchGoogleAccount({String? loginHint}) async {
    if (!firebaseReady) {
      return (
        error: 'ยังไม่ได้เชื่อมต่อ Firebase',
        isNewUser: false,
        redirected: false,
      );
    }
    await _auth.signOut();
    return loginWithGoogle(loginHint: loginHint);
  }

  /// สลับไปยังบัญชีที่เคยเข้าสู่ระบบไว้บนอุปกรณ์นี้ทันที (1 แตะไม่ต้องกรอกซ้ำ)
  Future<({String? error, bool needsPassword, bool redirected})>
      switchToSavedAccount(SavedAccount account) async {
    if (!firebaseReady) {
      return (
        error: 'ยังไม่ได้เชื่อมต่อ Firebase',
        needsPassword: false,
        redirected: false,
      );
    }
    final activeEmail = currentUser?.email.trim().toLowerCase() ?? '';
    if (activeEmail.isNotEmpty &&
        activeEmail == account.email.trim().toLowerCase()) {
      return (error: null, needsPassword: false, redirected: false);
    }

    if (account.isGoogle) {
      final res = await switchGoogleAccount(loginHint: account.email);
      return (
        error: res.error,
        needsPassword: false,
        redirected: res.redirected,
      );
    }

    final savedPass = SavedAccountsService.decodeSecret(account.encodedSecret);
    if (savedPass == null || savedPass.isEmpty) {
      return (error: null, needsPassword: true, redirected: false);
    }

    final err = await login(account.email, savedPass);
    if (err != null) {
      return (error: err, needsPassword: true, redirected: false);
    }
    return (error: null, needsPassword: false, redirected: false);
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
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
    }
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
      final payload = <String, dynamic>{
        'role': newRole.name,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (newRole == UserRole.member) {
        payload['foundationId'] = '';
      }
      await _db.collection('users').doc(uid).update(payload);
      return null;
    } catch (e) {
      return 'อัปเดตบทบาทไม่สำเร็จ: $e';
    }
  }

  /// ค้นหาข้อมูลมูลนิธิที่ผูกอยู่กับบัญชีผู้ใช้ (ใช้ในหน้าเพิ่มประกาศหาบ้านและหน้าโปรไฟล์)
  Foundation? foundationForUser(AppUser? user) {
    if (user == null) return null;
    if (user.foundationId.isNotEmpty) {
      final byId = foundationById(user.foundationId);
      if (byId != null) return byId;
    }
    for (final f in foundations) {
      if (f.createdByUid.isNotEmpty && f.createdByUid == user.id) return f;
    }
    final userEmail = user.email.trim().toLowerCase();
    if (userEmail.isNotEmpty) {
      for (final f in foundations) {
        if (f.email.trim().toLowerCase() == userEmail) return f;
      }
    }
    final fname = user.foundationName.trim();
    if (fname.isNotEmpty) {
      for (final f in foundations) {
        if (f.name.trim() == fname) return f;
      }
    }
    return null;
  }

  Foundation? get currentUserFoundation => foundationForUser(currentUser);

  /// Admin ตรวจสอบใบอนุญาต/ข้อมูลมูลนิธิ และอนุมัติให้สิทธิ์บัญชีผู้ใช้เป็นบัญชีมูลนิธิ
  Future<String?> grantFoundationAccess({
    required AppUser user,
    required Foundation foundation,
  }) async {
    if (!firebaseReady) return 'ยังไม่ได้เชื่อมต่อ Firebase';
    final fErr = await saveFoundation(foundation);
    if (fErr != null) return fErr;
    try {
      await _db.collection('users').doc(user.id).update({
        'role': UserRole.foundation.name,
        'foundationId': foundation.id,
        'foundationName': foundation.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'ให้สิทธิ์บัญชีมูลนิธิไม่สำเร็จ: $e';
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
  /// สร้างรหัสประจำตัวสัตว์รูปแบบ Animal ID (เช่น A0127) ตามสไลด์บทที่ 2.4 & หน้า 15
  String generateAnimalId() {
    final existingCodes = {for (final p in userPets) p.petCode};
    final seed = (DateTime.now().millisecondsSinceEpoch % 8999) + 100;
    var numCode = seed;
    while (existingCodes.contains('A${numCode.toString().padLeft(4, '0')}')) {
      numCode = (numCode + 1) % 9999;
      if (numCode == 0) numCode = 1;
    }
    return 'A${numCode.toString().padLeft(4, '0')}';
  }

  Future<String?> addUserPet(UserPet pet) async {
    final uid = currentUser?.id ?? '';
    final ownerName = currentUser?.name ?? '';
    if (!firebaseReady) {
      userPets.insert(0, pet);
      notifyListeners();
      return null;
    }
    try {
      final rawImages = pet.allImages;
      var imageUrls = pet.allImageUrls;
      if (rawImages.isNotEmpty) {
        final uploaded = await FirebaseMediaService.uploadMultipleImages(
          images: rawImages,
          folderPath: 'user_pets/$uid/${pet.id}',
        );
        imageUrls = [...imageUrls, ...uploaded].take(5).toList();
      }
      final toSave = UserPet(
        id: pet.id,
        petCode: pet.petCode.isEmpty ? generateAnimalId() : pet.petCode,
        name: pet.name,
        type: pet.type,
        otherAnimalType: pet.otherAnimalType,
        breed: pet.breed,
        sex: pet.sex,
        age: pet.age,
        bodySize: pet.bodySize,
        coatColor: pet.coatColor,
        pattern: pet.pattern,
        furLength: pet.furLength,
        earType: pet.earType,
        tailType: pet.tailType,
        distinctiveMark: pet.distinctiveMark,
        microchipNo: pet.microchipNo,
        physicalFeatures: pet.physicalFeatures,
        ownerUid: uid,
        ownerName: ownerName,
        imageUrl: imageUrls.isNotEmpty ? imageUrls.first : null,
        imageUrls: imageUrls,
        createdAt: pet.createdAt,
      );
      await _db.collection('user_pets').doc(pet.id).set(toSave.toMap());
      return null;
    } catch (e) {
      return 'ลงทะเบียนสัตว์เลี้ยงไม่สำเร็จ: $e';
    }
  }

  /// แก้ไขคุณลักษณะสัตว์เลี้ยงโดยคงรหัสประจำตัว (Animal ID) เดิม (สไลด์บทที่ 2.4 หน้า 8)
  Future<String?> updateUserPet(UserPet updated) async {
    final uid = currentUser?.id ?? '';
    if (!firebaseReady) {
      final i = userPets.indexWhere((p) => p.id == updated.id);
      if (i >= 0) {
        userPets[i] = updated;
        notifyListeners();
      }
      return null;
    }
    try {
      final rawImages = updated.allImages;
      var imageUrls = updated.allImageUrls;
      if (rawImages.isNotEmpty) {
        final uploaded = await FirebaseMediaService.uploadMultipleImages(
          images: rawImages,
          folderPath:
              'user_pets/$uid/${updated.id}_${DateTime.now().millisecondsSinceEpoch}',
        );
        imageUrls = [...imageUrls, ...uploaded].take(5).toList();
      }
      final toSave = updated.copyWith(
        ownerName: currentUser?.name ?? updated.ownerName,
        imageUrl: imageUrls.isNotEmpty ? imageUrls.first : '',
        imageUrls: imageUrls,
        updatedAt: DateTime.now(),
      );
      await _db.collection('user_pets').doc(updated.id).update({
        'petCode': toSave.petCode, // คงรหัสเดิมเสมอ
        'ownerUid': toSave.ownerUid.isEmpty ? uid : toSave.ownerUid,
        'name': toSave.name,
        'type': toSave.type.name,
        'otherAnimalType': toSave.otherAnimalType,
        'breed': toSave.breed,
        'sex': toSave.sex,
        'age': toSave.age,
        'bodySize': toSave.bodySize,
        'coatColor': toSave.coatColor,
        'pattern': toSave.pattern,
        'furLength': toSave.furLength,
        'earType': toSave.earType,
        'tailType': toSave.tailType,
        'distinctiveMark': toSave.distinctiveMark,
        'microchipNo': toSave.microchipNo,
        'physicalFeatures': toSave.physicalFeatures,
        'ownerName': toSave.ownerName,
        'imageUrl': imageUrls.isNotEmpty ? imageUrls.first : '',
        'imageUrls': imageUrls,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'แก้ไขข้อมูลสัตว์เลี้ยงไม่สำเร็จ: $e';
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

      final hasUrgent = cluster.any((s) => s.status.isRedCase);
      final hasNeedCare = cluster.any(
        (s) => s.status == StrayStatus.malnourished,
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
      final rawImages = r.allImages;
      var imageUrls = r.allImageUrls;
      if (rawImages.isNotEmpty) {
        imageUrls = await FirebaseMediaService.uploadMultipleImages(
          images: rawImages,
          folderPath: 'stray_reports/${r.id}',
        );
      }
      final toSave = StrayReport(
        id: r.id,
        type: r.type,
        otherAnimalType: r.otherAnimalType,
        description: r.description,
        symptoms: r.symptoms,
        status: r.status,
        location: r.location,
        reportedAt: r.reportedAt,
        animalId: r.animalId,
        age: r.age,
        sex: r.sex,
        bodySize: r.bodySize,
        coatColor: r.coatColor,
        pattern: r.pattern,
        furLength: r.furLength,
        earType: r.earType,
        tailType: r.tailType,
        caseStatus: r.caseStatus,
        confirmCount: r.confirmCount,
        lastVerifiedAt: r.reportedAt,
        lastUpdatedByName: currentUser?.name ?? '',
        assignedFoundationId: r.assignedFoundationId,
        assignedFoundationName: r.assignedFoundationName,
        handledByUid: r.handledByUid,
        handledByName: r.handledByName,
        caseNote: r.caseNote,
        imageUrl: imageUrls.isNotEmpty ? imageUrls.first : null,
        imageUrls: imageUrls,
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

  /// Crowdsourcing: ผู้ใช้ช่วยยืนยันว่ายังพบสัตว์ในพื้นที่นี้ (ลดข้อมูลล้าสมัย บทที่ 2.1)
  Future<String?> confirmStrayReport(String id) async {
    final target = strays.where((s) => s.id == id).firstOrNull;
    if (target == null) return 'ไม่พบข้อมูลรายงานนี้';
    if (!firebaseReady) return null;
    try {
      await _db.collection('stray_reports').doc(id).update({
        'confirmCount': FieldValue.increment(1),
        'lastVerifiedAt': FieldValue.serverTimestamp(),
        'lastUpdatedByName': currentUser?.name ?? 'ผู้ใช้งาน',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'ยืนยันข้อมูลไม่สำเร็จ: $e';
    }
  }

  /// ส่งต่อเคสสัตว์จรจัดให้มูลนิธิ (Dispatch Case -> Foundation)
  Future<String?> assignStrayToFoundation(
    String reportId,
    Foundation foundation,
  ) async {
    if (!firebaseReady) return null;
    try {
      await _db.collection('stray_reports').doc(reportId).update({
        'assignedFoundationId': foundation.id,
        'assignedFoundationName': foundation.name,
        'lastUpdatedByName': currentUser?.name ?? 'ผู้ใช้งาน',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'ส่งต่อเคสให้มูลนิธิไม่สำเร็จ: $e';
    }
  }

  /// อัปเดตสถานะการช่วยเหลือเคสสัตว์จรจัด ('open' | 'in_progress' | 'helped')
  /// พร้อมอัปเดตสภาพสัตว์ ([animalStatus]) และสถานะหลังการช่วยเหลือ ([careOutcome])
  Future<String?> updateStrayCaseStatus(
    String id,
    String caseStatus, {
    String? caseNote,
    StrayStatus? animalStatus,
    String? careOutcome,
    String? adoptionId,
  }) async {
    final me = currentUser;
    final effectiveStatus =
        animalStatus ?? (caseStatus == 'helped' ? StrayStatus.normal : null);
    final isStaff =
        me != null && (me.role == UserRole.foundation || me.role == UserRole.admin);
    final handlerName = isStaff
        ? (me.foundationName.isNotEmpty
            ? '${me.name} (${me.foundationName})'
            : me.name)
        : null;

    // อัปเดตหน่วยความจำทันทีเพื่อให้ทุกหน้า (แผนที่ / มูลนิธิ / แอดมิน / โปรไฟล์) ตรงกันทันที
    final idx = strays.indexWhere((s) => s.id == id);
    final previous = idx >= 0 ? strays[idx] : null;
    if (idx >= 0) {
      strays[idx] = strays[idx].copyWith(
        caseStatus: caseStatus,
        status: effectiveStatus,
        caseNote: caseNote?.trim(),
        careOutcome: careOutcome,
        adoptionId: adoptionId,
        lastVerifiedAt: DateTime.now(),
        lastUpdatedByName: me?.name ?? 'ผู้ดูแล',
        handledByUid: isStaff ? me.id : null,
        handledByName: handlerName,
      );
      notifyListeners();
    }

    if (!firebaseReady) return null;
    try {
      final payload = <String, dynamic>{
        'caseStatus': caseStatus,
        if (effectiveStatus != null) 'status': effectiveStatus.name,
        if (careOutcome != null) 'careOutcome': careOutcome,
        if (adoptionId != null) 'adoptionId': adoptionId,
        'lastVerifiedAt': FieldValue.serverTimestamp(),
        'lastUpdatedByName': me?.name ?? 'ผู้ดูแล',
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (isStaff) {
        payload['handledByUid'] = me.id;
        payload['handledByName'] = handlerName;
      }
      if (caseNote != null) {
        payload['caseNote'] = caseNote.trim();
      }
      await _db.collection('stray_reports').doc(id).update(payload);
      return null;
    } catch (e) {
      // คืนค่าเดิมหากเขียน Firestore ไม่สำเร็จ
      if (previous != null) {
        final rollbackIdx = strays.indexWhere((s) => s.id == id);
        if (rollbackIdx >= 0) {
          strays[rollbackIdx] = previous;
          notifyListeners();
        }
      }
      return 'อัปเดตสถานะเคสไม่สำเร็จ: $e';
    }
  }

  /// อัปเดตสถานะการดูแลหลังช่วยเหลือของมูลนิธิ (อยู่ที่มูลนิธิ / พร้อมประกาศหาบ้าน / ดูแลในพื้นที่เดิม)
  Future<String?> updateStrayCareOutcome(
    String id, {
    required String careOutcome,
    String? adoptionId,
    String? caseNote,
  }) {
    final target = strays.where((s) => s.id == id).firstOrNull;
    return updateStrayCaseStatus(
      id,
      target?.isHelped == true ? target!.caseStatus : 'helped',
      animalStatus: target?.status ?? StrayStatus.normal,
      careOutcome: careOutcome,
      adoptionId: adoptionId,
      caseNote: caseNote,
    );
  }

  /// เคสสีแดง (บาดเจ็บ / ฉุกเฉิน) ที่ส่งให้มูลนิธิที่ใกล้ที่สุด (รวมเคสที่รับแล้ว/ช่วยแล้ว)
  List<StrayReport> urgentFoundationCases() {
    final list = strays
        .where((s) =>
            (s.assignedFoundationId.isNotEmpty || s.handledByUid.isNotEmpty) &&
            (s.status.isRedCase || s.isInProgress || s.isHelped))
        .toList();
    list.sort((a, b) {
      final aDone = a.isHelped ? 1 : 0;
      final bDone = b.isHelped ? 1 : 0;
      if (aDone != bDone) return aDone.compareTo(bDone);
      final aUrg = a.status == StrayStatus.urgent ? 0 : 1;
      final bUrg = b.status == StrayStatus.urgent ? 0 : 1;
      if (aUrg != bUrg) return aUrg.compareTo(bUrg);
      return b.reportedAt.compareTo(a.reportedAt);
    });
    return list;
  }

  /// เคสสีแดงทั้งหมดบนแผนที่ (รวมเคสเก่าที่ยังไม่ได้ผูกมูลนิธิและเคสที่ช่วยแล้ว)
  List<StrayReport> allUrgentCases() {
    final list = strays
        .where((s) => s.status.isRedCase || s.isInProgress || s.isHelped)
        .toList();
    list.sort((a, b) {
      final aDone = a.isHelped ? 1 : 0;
      final bDone = b.isHelped ? 1 : 0;
      if (aDone != bDone) return aDone.compareTo(bDone);
      final aUrg = a.status == StrayStatus.urgent ? 0 : 1;
      final bUrg = b.status == StrayStatus.urgent ? 0 : 1;
      if (aUrg != bUrg) return aUrg.compareTo(bUrg);
      return b.reportedAt.compareTo(a.reportedAt);
    });
    return list;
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
      for (final url in target?.allImageUrls ?? const <String>[]) {
        await FirebaseMediaService.deleteByUrl(url);
      }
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
        final uploaded = await FirebaseMediaService.uploadMultipleImages(
          images: rawImages,
          folderPath: 'lost_pets/${p.id}',
        );
        imageUrls = [...imageUrls, ...uploaded].take(5).toList();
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
        otherAnimalType: p.otherAnimalType,
        breed: p.breed,
        age: p.age,
        disease: p.disease,
        animalId: p.animalId,
        sex: p.sex,
        bodySize: p.bodySize,
        coatColor: p.coatColor,
        pattern: p.pattern,
        furLength: p.furLength,
        earType: p.earType,
        tailType: p.tailType,
        distinctiveMark: p.distinctiveMark,
        lostAt: p.lostAt,
        lastSeenPlace: p.lastSeenPlace,
        contact: p.contact,
        imageUrl: imageUrls.isNotEmpty ? imageUrls.first : null,
        imageUrls: imageUrls,
        ownerUid: currentUser?.id ?? '',
        ownerName: currentUser?.name ?? '',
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

  /// เปลี่ยนสถานะประกาศสัตว์หาย ('searching' | 'found')
  Future<String?> updateLostPetStatus(String id, String status) async {
    if (!firebaseReady) return null;
    try {
      await _db.collection('lost_pets').doc(id).update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'อัปเดตสถานะประกาศไม่สำเร็จ: $e';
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
      final rawImages = p.allImages;
      var imageUrls = p.allImageUrls;
      if (rawImages.isNotEmpty) {
        final uploaded = await FirebaseMediaService.uploadMultipleImages(
          images: rawImages,
          folderPath: 'adoptions/${p.id}',
        );
        imageUrls = [...imageUrls, ...uploaded].take(5).toList();
      }
      final toSave = AdoptionPet(
        id: p.id,
        name: p.name,
        type: p.type,
        otherAnimalType: p.otherAnimalType,
        breed: p.breed,
        age: p.age,
        sex: p.sex,
        vaccinated: p.vaccinated,
        sterilized: p.sterilized,
        health: p.health,
        foundationId: p.foundationId,
        location: p.location,
        animalId: p.animalId,
        bodySize: p.bodySize,
        coatColor: p.coatColor,
        pattern: p.pattern,
        furLength: p.furLength,
        earType: p.earType,
        tailType: p.tailType,
        distinctiveMark: p.distinctiveMark,
        imageUrl: imageUrls.isNotEmpty ? imageUrls.first : null,
        imageUrls: imageUrls,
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
      for (final url in target?.allImageUrls ?? const <String>[]) {
        await FirebaseMediaService.deleteByUrl(url);
      }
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

  /// จัดลำดับมูลนิธิใกล้เคียงจำนวน K รายการด้วย Haversine + KNN (สไลด์บทที่ 2.2–2.3)
  List<KnnFoundationMatch> knnFoundationsNear(
    LatLng origin, {
    int k = 3,
    bool prioritizeReady = false,
  }) =>
      knnNearestFoundations(
        origin,
        approvedFoundations,
        k: k,
        prioritizeReady: prioritizeReady,
      );

  String _clipText(String value, int maxLen) {
    final trimmed = value.trim();
    if (trimmed.length <= maxLen) return trimmed;
    return trimmed.substring(0, maxLen);
  }

  // --------------------------------------------------- ระบบแชทประสานงาน (บทที่ 1)
  Future<({ChatRoom? room, String? error})> openFoundationChat(
    Foundation foundation, {
    String? contextTitle,
  }) async {
    final me = currentUser;
    if (!firebaseReady || me == null) {
      return (room: null, error: 'กรุณาเข้าสู่ระบบก่อนเริ่มการสนทนา');
    }
    final safeFoundationId = _clipText(foundation.id, 80);
    final roomId = 'foundation_${safeFoundationId}_${me.id}';

    // ถ้ามีห้องแชทนี้อยู่ในแคชแบบ Real-time แล้ว เปิดทันทีโดยไม่ต้อง get ซ้ำ
    for (final existing in chatRooms) {
      if (existing.id == roomId) {
        return (room: existing, error: null);
      }
    }

    final ref = _db.collection('chat_rooms').doc(roomId);
    try {
      try {
        final snap = await ref.get();
        if (snap.exists && snap.data() != null) {
          return (room: ChatRoom.fromMap(snap.id, snap.data()!), error: null);
        }
      } on FirebaseException catch (e) {
        // Firestore Rules ที่เช็ก resource.data จะคืน permission-denied เมื่อเอกสารยังไม่มีอยู่
        // จึงข้ามไปสร้างห้องใหม่ด้วย ref.set(...) (ใช้กฎ allow create)
        if (e.code != 'permission-denied') rethrow;
      }

      final safeTitle = _clipText(
        foundation.name.isEmpty ? 'มูลนิธิช่วยเหลือสัตว์' : foundation.name,
        150,
      );
      final safeSubtitle = _clipText(
        contextTitle ?? 'ประสานงานกับ$safeTitle',
        200,
      );
      final room = ChatRoom(
        id: roomId,
        roomType: 'foundation',
        title: safeTitle,
        subtitle: safeSubtitle,
        foundationId: safeFoundationId,
        participantUids: [me.id, _clipText('foundation:$safeFoundationId', 128)],
        participantNames: {
          me.id: _clipText(me.name, 100),
          safeFoundationId: safeTitle,
        },
        createdByUid: me.id,
        lastMessage: _clipText('เริ่มต้นการสนทนากับ$safeTitle', 1000),
      );
      await ref.set(room.toMap());
      _directRoomMap[room.id] = room;
      _rebuildChatRooms();
      return (room: room, error: null);
    } catch (e) {
      return (room: null, error: 'ไม่สามารถเปิดห้องแชทได้: $e');
    }
  }

  Future<({ChatRoom? room, String? error})> openDirectChat({
    required String peerUid,
    required String peerName,
    String subtitle = 'สนทนาระหว่างผู้ใช้',
  }) async {
    final me = currentUser;
    if (!firebaseReady || me == null) {
      return (room: null, error: 'กรุณาเข้าสู่ระบบก่อนเริ่มการสนทนา');
    }
    final cleanPeerUid = _clipText(peerUid, 128);
    if (cleanPeerUid.isEmpty || cleanPeerUid == me.id) {
      return (room: null, error: 'ไม่สามารถส่งข้อความหาบัญชีของตัวเองได้');
    }
    final pair = [me.id, cleanPeerUid]..sort();
    final roomId = 'direct_${pair[0]}_${pair[1]}';

    for (final existing in chatRooms) {
      if (existing.id == roomId) {
        return (room: existing, error: null);
      }
    }

    final ref = _db.collection('chat_rooms').doc(roomId);
    try {
      try {
        final snap = await ref.get();
        if (snap.exists && snap.data() != null) {
          return (room: ChatRoom.fromMap(snap.id, snap.data()!), error: null);
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }

      final safePeerName = _clipText(
        peerName.trim().isEmpty ? 'ผู้ใช้งาน HUG JORN' : peerName,
        150,
      );
      final room = ChatRoom(
        id: roomId,
        roomType: 'direct',
        title: safePeerName,
        subtitle: _clipText(subtitle, 200),
        participantUids: pair,
        participantNames: {
          me.id: _clipText(me.name, 100),
          cleanPeerUid: safePeerName,
        },
        createdByUid: me.id,
        lastMessage: 'เริ่มต้นการสนทนา',
      );
      await ref.set(room.toMap());
      _directRoomMap[room.id] = room;
      _rebuildChatRooms();
      return (room: room, error: null);
    } catch (e) {
      return (room: null, error: 'ไม่สามารถเปิดห้องแชทได้: $e');
    }
  }

  Stream<List<ChatMessage>> chatMessagesStream(String roomId) {
    if (!firebaseReady) return const Stream.empty();
    return _db
        .collection('chat_rooms')
        .doc(roomId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => ChatMessage.fromMap(d.id, d.data())).toList());
  }

  Future<String?> sendChatMessage(
    String roomId,
    String text, {
    Uint8List? imageBytes,
    LatLng? location,
    String? locationLabel,
  }) async {
    final me = currentUser;
    if (!firebaseReady || me == null) return 'กรุณาเข้าสู่ระบบก่อนส่งข้อความ';

    final cleanText = _clipText(text, 1000);
    if (cleanText.isEmpty && imageBytes == null && location == null) {
      return null;
    }

    try {
      String uploadedImageUrl = '';
      String msgType = 'text';
      String finalText = cleanText;
      String roomPreview = cleanText;

      if (imageBytes != null) {
        uploadedImageUrl = await FirebaseMediaService.uploadImage(
          bytes: imageBytes,
          storagePath:
              'stray_reports/chat_${roomId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
          maxFallbackBytes: 120 * 1024,
        );
        if (uploadedImageUrl.isEmpty) {
          return 'ไม่สามารถอัปโหลดรูปภาพได้ กรุณาลองใหม่';
        }
        msgType = 'image';
        finalText = cleanText.isNotEmpty ? cleanText : '[รูปภาพ]';
        roomPreview = cleanText.isNotEmpty ? '📷 $cleanText' : '📷 ส่งรูปภาพ';
      } else if (location != null) {
        finalText = _clipText(
          ChatMessage.encodeLocationText(location, label: locationLabel),
          1000,
        );
        roomPreview = _clipText(
          (locationLabel != null && locationLabel.trim().isNotEmpty)
              ? '📍 ${locationLabel.trim()}'
              : '📍 แชร์ตำแหน่งพิกัด',
          1000,
        );
      }

      final msgId = _newId('msg');
      final msg = ChatMessage(
        id: msgId,
        senderUid: me.id,
        senderName: _clipText(me.name, 100),
        senderRole: me.role.name,
        text: finalText,
        imageUrl: uploadedImageUrl,
        type: msgType,
      );
      final roomRef = _db.collection('chat_rooms').doc(roomId);
      await roomRef.collection('messages').doc(msgId).set(msg.toMap());
      try {
        await roomRef.update({
          'lastMessage': roomPreview,
          'lastMessageAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        debugPrint('Update chat room lastMessage warning: $e');
      }
      return null;
    } catch (e) {
      return 'ส่งข้อความไม่สำเร็จ: $e';
    }
  }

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
        phone: '02-310-1122',
        location: at(0.008, 0.005),
        approved: true,
        maxCapacity: 60,
        currentAnimals: 34,
        acceptingCases: true,
        resourceNote: 'มีสัตวแพทย์ประจำและรถรับส่งฉุกเฉิน',
        createdByUid: currentUser?.id ?? '',
      );
      final f2 = Foundation(
        id: 'foundation-baanoon',
        name: 'มูลนิธิบ้านอุ่นสัตว์',
        address: 'แขวงรามคำแหง เขตบางกะปิ กรุงเทพฯ',
        licenseNo: 'มน.0042/2566',
        email: 'hello@baanoon.org',
        phone: '02-310-3344',
        location: at(0.015, -0.006),
        approved: true,
        maxCapacity: 40,
        currentAnimals: 36,
        acceptingCases: true,
        resourceNote: 'รับพักพิงและจัดหาบ้าน (ใกล้เต็ม)',
        createdByUid: currentUser?.id ?? '',
      );
      final f3 = Foundation(
        id: 'foundation-catvolunteer',
        name: 'กลุ่มอาสาช่วยแมวจร',
        address: 'เขตสวนหลวง กรุงเทพฯ',
        licenseNo: 'มน.0107/2568',
        email: 'catvolunteer@example.com',
        phone: '089-555-7890',
        location: at(-0.012, 0.004),
        approved: false,
        maxCapacity: 25,
        currentAnimals: 15,
        acceptingCases: true,
        resourceNote: 'เน้นดูแลแมวจรและทำหมัน',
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
          sex: 'ผู้',
          bodySize: 'กลาง',
          coatColor: 'น้ำตาล',
          pattern: 'สีล้วน',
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
          sex: 'เมีย',
          bodySize: 'กลาง',
          coatColor: 'ขาว-ดำ',
          pattern: 'ด่าง',
          status: StrayStatus.malnourished,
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
          symptoms: 'มีแผลถลอกที่ขาหลังซ้าย ต้องการความช่วยเหลือเร่งด่วน',
          sex: 'ผู้',
          bodySize: 'เล็ก',
          coatColor: 'เทา',
          pattern: 'สีล้วน',
          status: StrayStatus.urgent,
          assignedFoundationId: f1.id,
          assignedFoundationName: f1.name,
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
          symptoms: 'ผอมโซ ขาดอาหาร ต้องการอาหารและน้ำ',
          sex: 'เมีย',
          bodySize: 'เล็ก',
          coatColor: 'ส้ม',
          pattern: 'ลายเสือ',
          status: StrayStatus.malnourished,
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
          animalId: 'A0101',
          name: 'ข้าวตัง',
          type: AnimalType.dog,
          breed: 'พันธุ์ผสม',
          age: '1 ปี',
          sex: 'ผู้',
          bodySize: 'กลาง',
          coatColor: 'น้ำตาล',
          pattern: 'สีล้วน',
          furLength: 'ขนสั้น',
          earType: 'หูตก',
          tailType: 'หางม้วน',
          vaccinated: true,
          sterilized: false,
          health: 'แข็งแรง ร่าเริง เข้ากับเด็กได้ดี',
          foundationId: f1.id,
          location: f1.location,
          createdByUid: currentUser?.id ?? '',
        ),
        AdoptionPet(
          id: 'sample-adopt-2',
          animalId: 'A0102',
          name: 'ส้มจี๊ด',
          type: AnimalType.cat,
          breed: 'แมวส้ม',
          age: '6 เดือน',
          sex: 'เมีย',
          bodySize: 'เล็ก',
          coatColor: 'ส้ม',
          pattern: 'ลายเสือ',
          furLength: 'ขนสั้น',
          earType: 'หูตั้ง',
          tailType: 'หางยาวตรง',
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
