/// ₱10.00 = 1 hour (same rules as web/src/lib/pricing.ts).
const double ratePerHour = 10;
const int testSessionSeconds = 60;

const durationPresets = <(String, int)>[
  ('30m', 1800),
  ('1h', 3600),
  ('2h', 7200),
  ('3h', 10800),
  ('5h', 18000),
  ('12h', 43200),
];

const extendPresets = <(String, int)>[
  ('+15m', 900),
  ('+30m', 1800),
  ('+1h', 3600),
  ('+2h', 7200),
  ('+3h', 10800),
];

double _round2(double v) => (v * 100).roundToDouble() / 100;

/// Pro-rated to the minute: 30m = ₱5.00, 45m = ₱7.50.
double priceFor(int seconds) {
  final minutes = (seconds.clamp(0, 1 << 31) / 60).ceil();
  return _round2(minutes / 60 * ratePerHour);
}

String formatPeso(num v) {
  final s = v.toStringAsFixed(2);
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '₱$whole.${parts[1]}';
}

String formatClock(num totalSeconds, {bool compact = false}) {
  final s = totalSeconds.floor().clamp(0, 1 << 31);
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String p(int v) => v.toString().padLeft(2, '0');
  if (compact && h == 0) return '${p(m)}:${p(sec)}';
  return '${p(h)}:${p(m)}:${p(sec)}';
}

String formatDuration(int seconds) {
  final h = seconds ~/ 3600, m = ((seconds % 3600) / 60).round();
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  if (m > 0) return '${m}m';
  return '${seconds}s';
}

String dayKey([DateTime? d]) {
  final x = d ?? DateTime.now();
  return '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
}
