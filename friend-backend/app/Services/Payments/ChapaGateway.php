<?php

namespace App\Services\Payments;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

/**
 * Chapa API v2 (https://docs.chapa.global/docs/v2). Amounts are whole cents.
 *
 * Our own merchant reference identifies every payment and payout. Neither the
 * redirect back nor a webhook is proof of payment: money is only credited
 * after verify() asks Chapa directly.
 *
 * The client's name and email are not sent. Chapa does not need them, and
 * who uses a mental health service is private.
 */
class ChapaGateway implements PaymentGateway, PayoutGateway
{
    public function __construct(
        private readonly string $secretKey,
        private readonly string $webhookSecret = '',
        private readonly string $apiBase = 'https://api.chapa.global/v2',
    ) {}

    public static function isTestKey(string $key): bool
    {
        return str_starts_with($key, 'CHAPA_TEST_');
    }

    public static function isLiveKey(string $key): bool
    {
        return str_starts_with($key, 'CHAPA_LIVE_');
    }

    public function name(): string
    {
        return $this->isTest() ? 'chapa_test' : 'chapa';
    }

    public function isTest(): bool
    {
        return ! self::isLiveKey($this->secretKey);
    }

    /**
     * Chapa opens a checkout in any currency, even one no payment method is
     * switched on for, so ask which methods this account really has.
     */
    public function accepts(string $currency): bool
    {
        $currency = strtoupper($currency);

        return (bool) Cache::remember("chapa-accepts:{$this->name()}:{$currency}", now()->addMinutes(10), function () use ($currency) {
            try {
                $rows = $this->get('/payments/methods', timeout: 6)->json('data');
            } catch (GatewayException) {
                return 0;
            }

            return (int) collect(is_array($rows) ? $rows : [])->contains(fn ($m) => ($m['can_process_payments'] ?? false)
                && collect($m['supported_currencies'][$currency]['countries'] ?? [])->contains(fn ($c) => $c['is_enabled'] ?? false));
        });
    }

    public function createCheckoutSession(
        int $amountCents,
        string $currency,
        string $successUrl,
        string $cancelUrl,
        array $metadata = [],
    ): CheckoutSession {
        $reference = 'ak'.Str::lower(Str::random(18));   // Chapa allows 20 characters
        $res = $this->post('/payments/hosted', $reference, [
            'amount'             => $amountCents,
            'currency'           => strtoupper($currency),
            'merchant_reference' => $reference,
            'return_url'         => $successUrl,
            'customization'      => ['title' => 'Akilil wallet', 'description' => 'Wallet top-up'],
        ]);

        $url = $res->json('data.checkout_url');
        if ($res->failed() || ! is_string($url) || $url === '') {
            $this->logFailure('checkout', $res);
            throw new GatewayException('The payment page could not be opened. Please try again.');
        }

        return new CheckoutSession($url, $reference, $amountCents, strtoupper($currency));
    }

    public function verify(string $reference): VerifiedPayment
    {
        $res = $this->get('/payments/'.rawurlencode($reference).'/verify');
        // Not found: the payment page was opened but nothing was paid yet.
        if ($res->status() === 404) {
            return new VerifiedPayment(VerifiedPayment::PENDING);
        }
        $data = $res->json('data');
        if ($res->failed() || ! is_array($data)) {
            $this->logFailure('verify', $res);
            throw new GatewayException('The payment could not be checked yet. Please try again.');
        }

        $status = match (strtoupper((string) ($data['status'] ?? ''))) {
            'SUCCESS' => VerifiedPayment::SUCCEEDED,
            'FAILED', 'CANCELLED', 'BLOCKED' => VerifiedPayment::FAILED,
            default => VerifiedPayment::PENDING,
        };
        // The answer must be about the checkout we asked about.
        if ($status === VerifiedPayment::SUCCEEDED && ($data['merchant_reference'] ?? null) !== $reference) {
            Log::critical('Chapa answered about another payment', ['asked' => $reference]);
            $status = VerifiedPayment::FAILED;
        }

        return new VerifiedPayment(
            status: $status,
            amountCents: (int) ($data['amount'] ?? 0),
            currency: strtoupper((string) ($data['currency'] ?? '')),
            details: array_intersect_key($data, array_flip(['chapa_reference', 'status', 'payment_method', 'service_fee'])),
        );
    }

    /** `x-chapa-signature` is the HMAC-SHA256 of the raw body. */
    public function parseWebhook(string $rawPayload, ?string $signatureHeader): ParsedEvent
    {
        if ($this->webhookSecret === '' || ! $signatureHeader) {
            throw new GatewayException('Missing webhook secret or signature');
        }
        if (! hash_equals(hash_hmac('sha256', $rawPayload, $this->webhookSecret), strtolower($signatureHeader))) {
            throw new GatewayException('Invalid webhook signature');
        }
        $event = json_decode($rawPayload, true);
        if (! is_array($event)) {
            throw new GatewayException('Invalid webhook payload');
        }

        return new ParsedEvent(
            type: (string) ($event['event'] ?? 'unknown'),
            reference: (string) ($event['merchant_reference'] ?? ''),
            amountCents: (int) ($event['amount'] ?? 0),
            currency: strtoupper((string) ($event['currency'] ?? '')),
            metadata: [],
        );
    }

    public function refund(string $gatewayReference, int $amountCents): string
    {
        // One full refund per top-up, so the same key on a retry is right.
        $res = $this->post('/refunds', 'refund-'.$gatewayReference, [
            'payment_reference' => $gatewayReference,
            'amount'            => $amountCents,
            'reason'            => 'Wallet top-up refund',
        ]);
        $reference = $res->json('data.chapa_reference');
        if ($res->failed() || ! is_string($reference)) {
            $this->logFailure('refund', $res);
            throw new GatewayException('Chapa did not accept the refund. Nothing was changed.');
        }

        return $reference;
    }

    public function banks(string $currency): array
    {
        $key = 'chapa-banks:'.$this->name();
        $rows = Cache::get($key);
        if ($rows === null) {
            $res = $this->get('/payouts/banks', ['country' => 'ET']);
            $rows = $res->json('data');
            if ($res->failed() || ! is_array($rows)) {
                $this->logFailure('banks', $res);
                throw new GatewayException('The list of banks could not be loaded. Please try again.');
            }
            Cache::put($key, $rows, now()->addHours(12));
        }

        return collect($rows)
            ->filter(fn ($b) => ($b['is_active'] ?? true)
                && isset($b['bank_slug'], $b['bank_name'])
                && (empty($b['supported_currencies']) || isset($b['supported_currencies'][strtoupper($currency)])))
            ->map(fn ($b) => [
                'slug' => (string) $b['bank_slug'],
                'name' => (string) $b['bank_name'],
                'type' => ($b['type'] ?? '') === 'mobile_money' ? 'mobile_money' : 'bank',
            ])
            ->sortBy([fn ($a, $b) => [$a['type'] === 'bank', $a['name']] <=> [$b['type'] === 'bank', $b['name']]])
            ->values()->all();
    }

    public function payout(string $reference, int $amountCents, string $currency, array $account): PayoutState
    {
        $res = $this->post('/payouts', $reference, [
            'amount'             => $amountCents,
            'currency'           => strtoupper($currency),
            'merchant_reference' => $reference,
            'reason'             => 'Akilil earnings',
            'account'            => $account,
        ]);
        if ($res->successful()) {
            return $this->payoutState($res->json('data.status'));
        }

        $this->logFailure('payout', $res);
        // A clear "no" to the request itself. Anything else (conflict, rate
        // limit, server error) may still have gone through: ask later.
        if (in_array($res->status(), [400, 401, 403, 404, 422], true)) {
            throw new PayoutRefused(in_array($res->status(), [400, 422], true)
                ? 'The bank details were not accepted. Check the account and try again.'
                : 'Withdrawals are not available right now. Please try again later.');
        }
        throw new GatewayException('The withdrawal is still being checked.');
    }

    public function checkPayout(string $reference): PayoutState
    {
        $res = $this->get('/payouts/'.rawurlencode($reference).'/verify');
        if ($res->status() === 404) {
            return PayoutState::Unknown;
        }
        if ($res->failed() || $res->json('data.merchant_reference') !== $reference) {
            $this->logFailure('payout check', $res);
            throw new GatewayException('The withdrawal could not be checked yet.');
        }

        return $this->payoutState($res->json('data.status'));
    }

    private function payoutState(mixed $status): PayoutState
    {
        return match (strtoupper((string) $status)) {
            'SUCCESS' => PayoutState::Sent,
            'FAILED', 'REVERSED', 'BLOCKED' => PayoutState::Failed,
            default => PayoutState::Pending,
        };
    }

    private function post(string $path, string $idempotencyKey, array $body): Response
    {
        return $this->send(fn (PendingRequest $http) => $http
            ->withHeaders(['Idempotency-Key' => $idempotencyKey])->post($path, $body));
    }

    private function get(string $path, array $query = [], int $timeout = 20): Response
    {
        return $this->send(fn (PendingRequest $http) => $http->timeout($timeout)->get($path, $query));
    }

    /** @param  callable(PendingRequest): Response  $call */
    private function send(callable $call): Response
    {
        try {
            return $call(Http::withToken($this->secretKey)->baseUrl($this->apiBase)->acceptJson()->timeout(20));
        } catch (ConnectionException $e) {
            Log::error('Chapa unreachable', ['error' => $e->getMessage()]);
            throw new GatewayException('The payment service cannot be reached. Please try again.');
        }
    }

    private function logFailure(string $what, Response $res): void
    {
        Log::error("Chapa {$what} failed", [
            'status' => $res->status(), 'message' => $res->json('message'), 'code' => $res->json('error.code'),
        ]);
    }
}
