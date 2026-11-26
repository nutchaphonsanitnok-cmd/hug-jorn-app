/// แสดงเวลาที่ผ่านมา เช่น "15 นาทีที่แล้ว"
String timeAgo(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'เมื่อสักครู่';
  if (diff.inHours < 1) return '${diff.inMinutes} นาทีที่แล้ว';
  if (diff.inDays < 1) return '${diff.inHours} ชม.ที่แล้ว';
  return '${diff.inDays} วันที่แล้ว';
}

const _thaiMonths = [
  'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
  'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
];

/// แสดงวันที่แบบไทย (พ.ศ.) เช่น "26 พ.ย. 2569"
String thaiDate(DateTime d) =>
    '${d.day} ${_thaiMonths[d.month - 1]} ${d.year + 543}';
