import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only our own return page ends the checkout', () {
    final back = Uri.parse('https://akilil.example/api/payments/return');
    expect(isCheckoutReturn(Uri.parse('https://akilil.example/api/payments/return?status=success&trx_ref=1'), back), isTrue);
    expect(isCheckoutReturn(Uri.parse('https://checkout.chapa.co/checkout/payment/x'), back), isFalse);
    expect(isCheckoutReturn(Uri.parse('https://evil.example/api/payments/return'), back), isFalse);
    expect(isCheckoutReturn(null, back), isFalse);
  });
}
