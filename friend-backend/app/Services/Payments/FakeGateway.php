<?php

namespace App\Services\Payments;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Str;

/**
 * Simulated payments for test mode: no account, no keys, no real money.
 *
 * The checkout URL is our own page with a "Pay" button. The result is
 * remembered here and read back through verify(), so a test payment goes
 * through exactly the same checks as a real one. Payouts always arrive.
 */
class FakeGateway implements PaymentGateway, PayoutGateway
{
    public function name(): string
    {
        return 'simulated';
    }

    public function isTest(): bool
    {
        return true;
    }

    public function accepts(string $currency): bool
    {
        return true;
    }

    public function createCheckoutSession(
        int $amountCents,
        string $currency,
        string $successUrl,
        string $cancelUrl,
        array $metadata = [],
    ): CheckoutSession {
        $reference = 'fake_' . Str::random(24);
        $currency = strtoupper($currency);
        $this->remember($reference, [
            'status' => VerifiedPayment::PENDING, 'amount_cents' => $amountCents, 'currency' => $currency,
        ]);

        return new CheckoutSession(
            url: route('payments.simulate', ['reference' => $reference]),
            reference: $reference,
            amountCents: $amountCents,
            currency: $currency,
        );
    }

    /** @return array{status:string, amount_cents:int, currency:string}|null */
    public function find(string $reference): ?array
    {
        return Cache::get("simulated-payment:{$reference}");
    }

    /** Record what the tester chose. A paid payment cannot change. */
    public function settle(string $reference, string $status): void
    {
        $payment = $this->find($reference);
        if ($payment && $payment['status'] !== VerifiedPayment::SUCCEEDED) {
            $this->remember($reference, ['status' => $status] + $payment);
        }
    }

    public function verify(string $reference): VerifiedPayment
    {
        $payment = $this->find($reference);

        return $payment
            ? new VerifiedPayment($payment['status'], $payment['amount_cents'], $payment['currency'], ['mode' => 'simulated'])
            : new VerifiedPayment(VerifiedPayment::PENDING);
    }

    public function parseWebhook(string $rawPayload, ?string $signatureHeader): ParsedEvent
    {
        // Nobody sends webhooks for simulated payments, so any that arrive
        // are not genuine.
        throw new GatewayException('Simulated payments have no webhooks');
    }

    public function refund(string $gatewayReference, int $amountCents): string
    {
        return 'fake_re_' . Str::random(16);
    }

    public function banks(string $currency): array
    {
        return [
            ['slug' => 'telebirr', 'name' => 'telebirr', 'type' => 'mobile_money'],
            ['slug' => 'cbebirr', 'name' => 'CBE Birr', 'type' => 'mobile_money'],
            ['slug' => 'mpesa', 'name' => 'M-Pesa', 'type' => 'mobile_money'],
            ['slug' => 'cbe', 'name' => 'Commercial Bank of Ethiopia', 'type' => 'bank'],
            ['slug' => 'abyssinia', 'name' => 'Bank of Abyssinia', 'type' => 'bank'],
            ['slug' => 'awash', 'name' => 'Awash Bank', 'type' => 'bank'],
            ['slug' => 'dashen', 'name' => 'Dashen Bank', 'type' => 'bank'],
        ];
    }

    public function payout(string $reference, int $amountCents, string $currency, array $account): PayoutState
    {
        return PayoutState::Sent;
    }

    public function checkPayout(string $reference): PayoutState
    {
        return PayoutState::Sent;
    }

    private function remember(string $reference, array $payment): void
    {
        Cache::put("simulated-payment:{$reference}", $payment, now()->addDay());
    }
}
