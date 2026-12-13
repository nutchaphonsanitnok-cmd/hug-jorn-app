import 'package:flutter/material.dart';

import '../data/app_store.dart';
import '../models/models.dart';
import '../services/saved_accounts_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// หน้าจอเข้าสู่ระบบและลงทะเบียนสมาชิก HUG JORN (เชื่อมต่อ Firebase Authentication)
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.onSuccess});
  final VoidCallback? onSuccess;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _store = AppStore.instance;
  bool _isLogin = true; // true = Login, false = Register
  bool _loading = false;
  bool _googleLoading = false;

  bool get _busy => _loading || _googleLoading;

  // Login controllers
  final _loginEmailCtrl = TextEditingController();
  final _loginPassCtrl = TextEditingController();
  bool _hideLoginPass = true;

  // Register controllers
  final _regNameCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regPhoneCtrl = TextEditingController();
  final _regFoundationCtrl = TextEditingController();
  final _regPassCtrl = TextEditingController();
  final _regConfirmPassCtrl = TextEditingController();
  UserRole _selectedRole = UserRole.member;
  bool _hideRegPass = true;

  @override
  void dispose() {
    _loginEmailCtrl.dispose();
    _loginPassCtrl.dispose();
    _regNameCtrl.dispose();
    _regEmailCtrl.dispose();
    _regPhoneCtrl.dispose();
    _regFoundationCtrl.dispose();
    _regPassCtrl.dispose();
    _regConfirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    final email = _loginEmailCtrl.text.trim();
    final pass = _loginPassCtrl.text;

    if (email.isEmpty || pass.isEmpty) {
      showSnack(context, 'กรุณากรอกอีเมลและรหัสผ่าน');
      return;
    }

    setState(() => _loading = true);
    final err = await _store.login(email, pass);
    if (!mounted) return;
    setState(() => _loading = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }

    showSnack(context, 'เข้าสู่ระบบสำเร็จ ยินดีต้อนรับสู่ HUG JORN 🐾');
    widget.onSuccess?.call();
  }

  Future<void> _submitRegister() async {
    final name = _regNameCtrl.text.trim();
    final email = _regEmailCtrl.text.trim();
    final phone = _regPhoneCtrl.text.trim();
    final foundation = _regFoundationCtrl.text.trim();
    final pass = _regPassCtrl.text;
    final confirm = _regConfirmPassCtrl.text;

    if (name.isEmpty || email.isEmpty || pass.isEmpty) {
      showSnack(context, 'กรุณากรอกข้อมูลที่จำเป็น (*) ให้ครบถ้วน');
      return;
    }

    if (_selectedRole == UserRole.foundation && foundation.isEmpty) {
      showSnack(context, 'กรุณากรอกชื่อมูลนิธิ / องค์กรที่สังกัด');
      return;
    }

    if (!RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(email)) {
      showSnack(context, 'รูปแบบอีเมลไม่ถูกต้อง');
      return;
    }

    if (pass.length < 6) {
      showSnack(context, 'รหัสผ่านต้องมีความยาวอย่างน้อย 6 ตัวอักษร');
      return;
    }

    if (pass != confirm) {
      showSnack(context, 'รหัสผ่านและการยืนยันรหัสผ่านไม่ตรงกัน');
      return;
    }

    setState(() => _loading = true);
    final err = await _store.register(
      name: name,
      email: email,
      password: pass,
      userRole: _selectedRole,
      phone: phone,
      foundationName:
          _selectedRole == UserRole.foundation ? foundation : '',
    );
    if (!mounted) return;
    setState(() => _loading = false);

    if (err != null) {
      showSnack(context, err);
      return;
    }

    showSnack(context, 'ลงทะเบียนสำเร็จ! ยินดีต้อนรับสู่ HUG JORN 🐾');
    widget.onSuccess?.call();
  }

  Future<void> _submitGoogleSignIn() async {
    setState(() => _googleLoading = true);
    final result = await _store.loginWithGoogle(
      preferredRole: _isLogin ? UserRole.member : _selectedRole,
      phone: _isLogin ? '' : _regPhoneCtrl.text.trim(),
      foundationName: (!_isLogin && _selectedRole == UserRole.foundation)
          ? _regFoundationCtrl.text.trim()
          : '',
    );
    if (!mounted) return;
    setState(() => _googleLoading = false);

    if (result.redirected) return;
    if (result.error != null) {
      showSnack(context, result.error!);
      return;
    }

    final displayName = _store.currentUser?.name ?? '';
    final greeting = displayName.isNotEmpty ? 'คุณ $displayName ' : '';
    showSnack(
      context,
      result.isNewUser
          ? 'ลงทะเบียนและเข้าสู่ระบบด้วย Google สำเร็จ! ยินดีต้อนรับ$greeting🐾'
          : 'เข้าสู่ระบบด้วย Google สำเร็จ ยินดีต้อนรับ$greeting🐾',
    );
    widget.onSuccess?.call();
  }

  Future<void> _forgotPassword() async {
    final ctrl = TextEditingController(text: _loginEmailCtrl.text.trim());
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: const Text('กู้คืนรหัสผ่าน'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'กรอกอีเมลที่ใช้ลงทะเบียน ระบบจะส่งลิงก์ตั้งรหัสผ่านใหม่ไปให้ทางอีเมล',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                hintText: 'example@email.com',
                prefixIcon: Icon(Icons.email_outlined, size: 20),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 42)),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('ส่งลิงก์'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (email == null || email.isEmpty || !mounted) return;
    final err = await _store.sendPasswordReset(email);
    if (!mounted) return;
    if (err != null) {
      showSnack(context, err);
    } else {
      showSnack(context, 'ส่งลิงก์รีเซ็ตรหัสผ่านไปที่ $email แล้ว');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFCFAF6),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Hero(
                    tag: 'app_logo',
                    child: Image.asset(
                      'assets/images/logo.png',
                      height: 110,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.pets,
                        size: 70,
                        color: Color(0xFFBED37F),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'HUG JORN (ฮักจร)',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.brown,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'ระบบช่วยเหลือและจัดการข้อมูลสัตว์จรจัดแบบมีส่วนร่วม',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Color(0xFF8A7B6C)),
                  ),
                  const SizedBox(height: 24),

                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFEBE5D8)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F1E9),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _toggleTab(
                                  title: 'เข้าสู่ระบบ',
                                  isActive: _isLogin,
                                  onTap: () => setState(() => _isLogin = true),
                                ),
                              ),
                              Expanded(
                                child: _toggleTab(
                                  title: 'ลงทะเบียนใหม่',
                                  isActive: !_isLogin,
                                  onTap: () =>
                                      setState(() => _isLogin = false),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        _isLogin ? _buildLoginForm() : _buildRegisterForm(),
                        const SizedBox(height: 18),
                        _buildGoogleSection(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggleTab({
    required String title,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: _busy ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
            color: isActive ? AppColors.brown : const Color(0xFF8A7B6C),
          ),
        ),
      ),
    );
  }

  Future<void> _quickLoginSaved(SavedAccount acc) async {
    setState(() => _loading = true);
    final res = await _store.switchToSavedAccount(acc);
    if (!mounted) return;
    setState(() => _loading = false);
    if (res.needsPassword) {
      _loginEmailCtrl.text = acc.email;
      showSnack(
        context,
        res.error ?? 'กรุณากรอกรหัสผ่านของ ${acc.email} 1 ครั้งเพื่อจำบัญชีไว้',
      );
      return;
    }
    if (res.error != null) {
      showSnack(context, res.error!);
    }
  }

  // ------------------------------------------------------------- Login Form
  Widget _buildLoginForm() {
    final saved = _store.savedAccounts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (saved.isNotEmpty) ...[
          const Text(
            'บัญชีที่เคยเข้าสู่ระบบ (แตะเพื่อเข้าทันที)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8A7B6C),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final acc in saved)
                InputChip(
                  avatar: Icon(
                    acc.isGoogle ? Icons.g_mobiledata : Icons.person_outline,
                    size: 18,
                    color: acc.isGoogle
                        ? const Color(0xFF4285F4)
                        : AppColors.brown,
                  ),
                  label: Text(
                    '${acc.name} (${acc.role.label})',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: _busy ? null : () => _quickLoginSaved(acc),
                  onDeleted: _busy
                      ? null
                      : () async {
                          await _store.removeSavedAccount(acc.email);
                          if (mounted) setState(() {});
                        },
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        _label('อีเมลเข้าสู่ระบบ'),
        TextField(
          controller: _loginEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            hintText: 'example@email.com',
            prefixIcon: Icon(Icons.email_outlined, size: 20),
          ),
        ),
        _label('รหัสผ่าน'),
        TextField(
          controller: _loginPassCtrl,
          obscureText: _hideLoginPass,
          onSubmitted: (_) => _busy ? null : _submitLogin(),
          decoration: InputDecoration(
            hintText: 'กรอกรหัสผ่านของคุณ',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _hideLoginPass
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _hideLoginPass = !_hideLoginPass),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _busy ? null : _forgotPassword,
            child: const Text(
              'ลืมรหัสผ่าน?',
              style: TextStyle(fontSize: 12, color: AppColors.berry),
            ),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: const Color(0xFFBED37F),
            foregroundColor: AppColors.brown,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _busy ? null : _submitLogin,
          child: _loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : const Text('เข้าสู่ระบบ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  // ---------------------------------------------------------- Register Form
  Widget _buildRegisterForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('ชื่อ-นามสกุล *'),
        TextField(
          controller: _regNameCtrl,
          decoration: const InputDecoration(
            hintText: 'เช่น นายมานะ ใจดี',
            prefixIcon: Icon(Icons.person_outline, size: 20),
          ),
        ),
        _label('อีเมล *'),
        TextField(
          controller: _regEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            hintText: 'yourname@email.com',
            prefixIcon: Icon(Icons.email_outlined, size: 20),
          ),
        ),
        _label('เบอร์โทรศัพท์'),
        TextField(
          controller: _regPhoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            hintText: '08x-xxx-xxxx',
            prefixIcon: Icon(Icons.phone_outlined, size: 20),
          ),
        ),
        _label('ประเภทบัญชีผู้ใช้ *'),
        Wrap(
          spacing: 8,
          children: [
            for (final r in const [UserRole.member, UserRole.foundation])
              ChoiceChip(
                label: Text(r.label),
                selected: _selectedRole == r,
                selectedColor: const Color(0xFFBED37F),
                onSelected: (_) => setState(() => _selectedRole = r),
              ),
          ],
        ),
        if (_selectedRole == UserRole.foundation) ...[
          _label('ชื่อมูลนิธิ / องค์กรที่สังกัด *'),
          TextField(
            controller: _regFoundationCtrl,
            decoration: const InputDecoration(
              hintText: 'เช่น มูลนิธิช่วยเหลือสัตว์หัวหมาก',
              prefixIcon: Icon(Icons.home_work_outlined, size: 20),
            ),
          ),
        ],
        _label('รหัสผ่าน *'),
        TextField(
          controller: _regPassCtrl,
          obscureText: _hideRegPass,
          decoration: InputDecoration(
            hintText: 'กำหนดรหัสผ่าน (อย่างน้อย 6 ตัว)',
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _hideRegPass
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _hideRegPass = !_hideRegPass),
            ),
          ),
        ),
        _label('ยืนยันรหัสผ่าน *'),
        TextField(
          controller: _regConfirmPassCtrl,
          obscureText: _hideRegPass,
          decoration: const InputDecoration(
            hintText: 'กรอกรหัสผ่านอีกครั้ง',
            prefixIcon: Icon(Icons.lock_reset_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: const Color(0xFFE3A4BD),
            foregroundColor: AppColors.brown,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _busy ? null : _submitRegister,
          child: _loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : const Text('สมัครสมาชิกและเข้าสู่ระบบ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  Widget _buildGoogleSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Expanded(child: Divider(color: Color(0xFFEBE5D8))),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'หรือ',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF8A7B6C),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Expanded(child: Divider(color: Color(0xFFEBE5D8))),
          ],
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            backgroundColor: Colors.white,
            foregroundColor: AppColors.brown,
            side: const BorderSide(color: Color(0xFFDADCE0), width: 1.2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          onPressed: _busy ? null : _submitGoogleSignIn,
          child: _googleLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const _GoogleLogoIcon(size: 20),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        _isLogin
                            ? 'เข้าสู่ระบบด้วย Google'
                            : 'ลงทะเบียนด้วย Google',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brown,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        const Text(
          'ดึงชื่อ อีเมล และรูปโปรไฟล์จากบัญชี Google เพื่อลงทะเบียนเข้า HUG JORN และจดจำการเข้าสู่ระบบให้อัตโนมัติ',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: Color(0xFF8A7B6C)),
        ),
      ],
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF5A4D40),
        ),
      ),
    );
  }
}

/// ไอคอนตัว G 4 สีมาตรฐานของ Google (ไม่ต้องโหลดไฟล์ภาพภายนอก)
class _GoogleLogoIcon extends StatelessWidget {
  const _GoogleLogoIcon({this.size = 20});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.19;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      s - stroke,
      s - stroke,
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // แดง (บน-ซ้ายบน)
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.55, 1.85, false, paint);

    // เหลือง (ซ้าย)
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.55, 1.25, false, paint);

    // เขียว (ล่าง)
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.9, false, paint);

    // น้ำเงิน (ขวา + ขีดกลางของตัว G)
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.05, 0.85, false, paint);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(s * 0.50, s * 0.42, s * 0.46, stroke * 0.92),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
