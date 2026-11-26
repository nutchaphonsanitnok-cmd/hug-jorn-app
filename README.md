# 🐾 น้องจร — ระบบบริหารจัดการข้อมูลและช่วยเหลือสัตว์จรจัดแบบมีส่วนร่วม

แอป Flutter ที่สร้างตามเอกสาร "บทที่ 3 วิธีดำเนินการศึกษา"

## สิ่งที่มีในเวอร์ชันนี้ (ต้นแบบ v0.1)

| ส่วน | Use Case ในเอกสาร | ไฟล์ |
|---|---|---|
| หน้าแผนที่ หมุดสัตว์จรจัด + ระยะห่างจากผู้ใช้ | — (รูปหน้าจอที่ 1) | `lib/screens/map_screen.dart` |
| แจ้งพบสัตว์จรจัด: ปักหมุด → รูป → ประเภท/อาการ → สถานะ | UC1 | `lib/screens/report_screen.dart` |
| ประกาศตามหาสัตว์หาย | UC2 | `lib/screens/report_screen.dart` |
| ค้นหาสัตว์หายจากภาพ แสดง % ความคล้าย | ระบบที่ 8 (รูปหน้าจอที่ 2) | `lib/screens/lost_pet_screen.dart`, `lib/services/similarity_service.dart` |
| หาบ้าน กรอง ทั้งหมด/สุนัข/แมว | (รูปหน้าจอที่ 3) | `lib/screens/adoption_screen.dart` |
| มูลนิธิเพิ่มประกาศหาบ้าน (เฉพาะมูลนิธิที่อนุมัติแล้ว) | UC3 | `lib/screens/adoption_form_screen.dart` |
| Admin เพิ่ม/แก้ไข/อนุมัติมูลนิธิ ตรวจข้อมูลซ้ำ ตรวจรูปแบบอีเมล | UC4 | `lib/screens/foundation_admin_screen.dart` |
| สูตร Haversine + unit test (Algorithm Validation 3.4.2) | 3.4.2 | `lib/utils/haversine.dart`, `test/haversine_test.dart` |

> หน้าโปรไฟล์มีปุ่ม **สลับบทบาท (สมาชิก / มูลนิธิ / แอดมิน)** สำหรับทดลองทุก Use Case

> [!NOTE]
> ตอนนี้ข้อมูลเก็บในหน่วยความจำ (`lib/data/app_store.dart`) พร้อมข้อมูลตัวอย่าง ปิดแอปแล้วข้อมูลจะหาย
> ขั้นถัดไปคือต่อ **Firebase (Auth, Cloud Firestore, Storage)** ตามหัวข้อ 3.3

## วิธีรัน

1. ติดตั้ง Flutter SDK: https://docs.flutter.dev/get-started/install/windows/mobile
   และ Android Studio (สำหรับ Android Emulator) แล้วรัน `flutter doctor` ให้ผ่าน
2. เปิด terminal ในโฟลเดอร์นี้ แล้วสร้างโฟลเดอร์ platform (android/ios):
   ```
   flutter create . --platforms=android,ios --org com.example
   flutter pub get
   ```
3. เพิ่ม permission (ดูด้านล่าง)
4. รัน: `flutter run`  ·  ทดสอบสูตร Haversine: `flutter test`

### Android — `android/app/src/main/AndroidManifest.xml`
เพิ่มเหนือแท็ก `<application>`:
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
```

### iOS — `ios/Runner/Info.plist`
```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>ใช้ตำแหน่งเพื่อแสดงสัตว์จรจัดและมูลนิธิใกล้คุณ</string>
<key>NSCameraUsageDescription</key>
<string>ใช้กล้องถ่ายรูปสัตว์จรจัด</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>ใช้เลือกรูปสัตว์จากคลังภาพ</string>
```

## โครงสร้างโปรเจกต์
```
lib/
  main.dart                 จุดเริ่มแอป
  theme.dart                สี/ฟอนต์ตามภาพออกแบบ
  models/models.dart        StrayReport, LostPet, AdoptionPet, Foundation
  data/app_store.dart       แหล่งข้อมูล (ตอนนี้: ข้อมูลจำลอง → อนาคต: Firestore)
  services/                 GPS, ระบบวิเคราะห์ความคล้ายคลึงของภาพ
  utils/                    Haversine, รูปแบบวันที่ไทย
  widgets/common.dart       การ์ด, แท็ก, ช่องอัปโหลดรูป, แถบนำทาง
  screens/                  หน้าจอทั้งหมด
```

## ระบบวิเคราะห์ความคล้ายคลึง (เวอร์ชันต้นแบบ)
ใช้ Color Histogram (สีขน) 60% + Average Hash (โครงภาพ) 40% ทำงานในเครื่อง ไม่ต้องใช้เซิร์ฟเวอร์
ความแม่นยำยังจำกัด — ถ้าต้องการให้แม่นขึ้น แนะนำใช้ Image Embedding จากโมเดล ML (เช่น MobileNet / TFLite) แล้วเทียบด้วย Cosine Similarity

## งานถัดไป
- [ ] ต่อ Firebase: `flutterfire configure` → Firestore, Storage, Authentication (ระบบลงทะเบียน/ยืนยันตัวตน)
- [ ] ระบบรับบริจาคมูลนิธิ (ระบบที่ 5)
- [ ] ระบบแชทผู้ใช้–มูลนิธิ (ระบบที่ 6)
- [ ] ระบบลงทะเบียนสัตว์เลี้ยงของผู้ใช้ (ระบบที่ 7)
