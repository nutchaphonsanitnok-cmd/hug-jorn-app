import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// โทนสีตามภาพออกแบบหน้าจอในบทที่ 3
class AppColors {
  static const cream = Color(0xFFFFFBF4); // พื้นหลัง
  static const green = Color(0xFF8BC34A); // แท็บแผนที่ / ผลลัพธ์สูง
  static const yellow = Color(0xFFF5D06F); // แท็บสัตว์หาย
  static const pink = Color(0xFFE3A4BD); // ปุ่มหลัก / แท็บหาบ้าน
  static const beige = Color(0xFFE9E1D3); // กรอบรูปภาพ
  static const olive = Color(0xFFD5D78F); // แท็กข้อมูลสัตว์
  static const brown = Color(0xFF4A3A2C); // ตัวอักษรหลัก
  static const muted = Color(0xFF8A7B6C); // ตัวอักษรรอง
  static const border = Color(0xFFEDE6DA);
  static const mapWater = Color(0xFFE3F0F4);
  static const berry = Color(0xFFB0476E); // ลิงก์ "ดูเคส" / ระยะทาง
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.green,
      surface: AppColors.cream,
    ),
    scaffoldBackgroundColor: AppColors.cream,
  );

  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c),
      );

  return base.copyWith(
    textTheme: GoogleFonts.promptTextTheme(base.textTheme).apply(
      bodyColor: AppColors.brown,
      displayColor: AppColors.brown,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: AppColors.muted),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.pink),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Colors.white,
      selectedColor: AppColors.pink,
      side: const BorderSide(color: AppColors.border),
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(color: AppColors.brown),
      showCheckmark: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.pink,
        foregroundColor: AppColors.brown,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.cream,
      foregroundColor: AppColors.brown,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
  );
}
