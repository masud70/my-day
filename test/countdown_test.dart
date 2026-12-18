import 'package:flutter_test/flutter_test.dart';
import 'package:my_day/ui/components.dart';

void main() {
  test('countdown always shows minutes and seconds', () {
    expect(fmtCountdown(const Duration(minutes: 12, seconds: 5)), '12m 05s');
    expect(fmtCountdown(const Duration(minutes: 5, seconds: 9)), '05m 09s');
    expect(fmtCountdown(const Duration(seconds: 42)), '00m 42s');
    expect(fmtCountdown(const Duration(hours: 1, minutes: 2, seconds: 3)), '1h 02m 03s');
    expect(fmtCountdown(const Duration(seconds: -3)), '00m 00s');
  });
}
