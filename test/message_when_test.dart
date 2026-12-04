// A message's time beside its date once it is from before today (GMFB-96), as lib/ui/common.dart's messageWhen gives it.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ui/common.dart';

void main() {
  final now = DateTime(2026, 12, 4, 10, 30);

  test('today, the time alone', () {
    expect(messageWhen(DateTime(2026, 12, 4, 3, 59), now), '3:59 AM');
    expect(messageWhen(DateTime(2026, 12, 4, 0, 1), now), '12:01 AM');
  });

  test('before today, the date beside the time', () {
    expect(messageWhen(DateTime(2026, 12, 3, 23, 59), now), 'Dec 3 · 11:59 PM');
    expect(messageWhen(DateTime(2026, 5, 12, 15, 4), now), 'May 12 · 3:04 PM');
  });

  test('another year, with its year', () {
    expect(messageWhen(DateTime(2025, 12, 31, 12, 0), now), 'Dec 31, 2025 · 12:00 PM');
  });
}
