<?php

namespace Tests\Feature\Api\Payments;

use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Providers\PaymentsServiceProvider;
use App\Services\Payments\ChapaGateway;
use App\Services\Payments\FakeGateway;
use App\Services\Payments\PaymentGateway;
use App\Services\Payments\UnconfiguredGateway;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class ChapaPaymentTest extends TestCase
{
    use RefreshDatabase;

    private function gateway(string $env, ?string $mode, string $key, bool $pages = false): PaymentGateway
    {
        config([
            'akilil.payments_mode' => $mode, 'akilil.chapa_test_pages' => $pages,
            'services.chapa.secret' => $key, 'services.chapa.webhook_secret' => 'hook',
            'services.stripe.secret' => '', 'services.stripe.webhook_secret' => '',
        ]);
        $this->app['env'] = $env;
        $this->app->forgetInstance(PaymentGateway::class);
        (new PaymentsServiceProvider($this->app))->register();

        return $this->app->make(PaymentGateway::class);
    }

    /** Starts a 500.00 top-up through Chapa's test pages; verify answers with $data. */
    private function chapaTopup(User $user, ?array $data): string
    {
        $this->gateway('testing', 'test', 'CHAPA_TEST_abc', pages: true);
        Http::fake([
            '*/v2/payments/hosted' => Http::response(['status' => 'success', 'data' => ['checkout_url' => 'https://checkout.chapa.global/x']]),
            '*/v2/payments/*/verify' => fn ($request) => $data
                ? Http::response(['status' => 'success', 'data' => $data + [
                    'merchant_reference' => basename(dirname($request->url())), 'amount' => 50000, 'currency' => 'USD',
                ]])
                : Http::response(['status' => 'error', 'error' => ['code' => 'NOT_FOUND']], 404),
        ]);

        return $this->actingAs($user)->postJson('/api/wallet/topup', ['amount_cents' => 50000])
            ->assertCreated()
            ->assertJsonPath('checkout_url', 'https://checkout.chapa.global/x')
            ->assertJsonPath('test_mode', true)
            ->json('reference');
    }

    private function balance(User $user): int
    {
        return (int) Wallet::where('user_id', $user->id)->value('balance_cents');
    }

    public function test_the_mode_and_key_must_agree(): void
    {
        $this->assertInstanceOf(FakeGateway::class, $this->gateway('production', 'test', ''));
        $this->assertInstanceOf(ChapaGateway::class, $this->gateway('production', 'test', 'CHAPA_TEST_a', pages: true));
        // Simulated unless Chapa's test pages are asked for.
        $this->assertInstanceOf(FakeGateway::class, $this->gateway('production', 'test', 'CHAPA_TEST_a'));
        // A live key is never used in test mode, nor a test key in live mode.
        $this->assertInstanceOf(FakeGateway::class, $this->gateway('production', 'test', 'CHAPA_LIVE_a', pages: true));
        $this->assertInstanceOf(UnconfiguredGateway::class, $this->gateway('production', 'live', 'CHAPA_TEST_a'));
        $this->assertInstanceOf(UnconfiguredGateway::class, $this->gateway('production', 'tset', 'CHAPA_LIVE_a'));
        $this->assertInstanceOf(UnconfiguredGateway::class, $this->gateway('production', null, ''));
        $live = $this->gateway('production', null, 'CHAPA_LIVE_a');
        $this->assertInstanceOf(ChapaGateway::class, $live);
        $this->assertFalse($live->isTest());
    }

    public function test_a_verified_payment_is_credited_once(): void
    {
        $user = User::factory()->create();
        $ref = $this->chapaTopup($user, ['status' => 'SUCCESS']);

        $this->postJson("/api/wallet/topup/{$ref}/verify")->assertOk()
            ->assertJson(['status' => 'succeeded', 'balance_cents' => 50000]);
        $this->postJson("/api/wallet/topup/{$ref}/verify")->assertOk();
        $this->assertSame(50000, $this->balance($user));

        Http::assertSent(fn ($r) => str_ends_with($r->url(), '/v2/payments/hosted')
            && $r['amount'] === 50000 && $r['merchant_reference'] === $ref && strlen($ref) <= 20
            && $r->hasHeader('Idempotency-Key', $ref)
            && ! str_contains($r->body(), $user->email));
        $this->assertDatabaseHas('transactions', ['gateway_reference' => $ref, 'gateway' => 'chapa_test']);
    }

    public static function notPaid(): array
    {
        return [
            'not paid yet'   => [null, 'pending'],
            'failed'         => [['status' => 'FAILED'], 'failed'],
            'still paying'   => [['status' => 'INCOMPLETE'], 'pending'],
            'too little'     => [['status' => 'SUCCESS', 'amount' => 500], 'failed'],
            'wrong currency' => [['status' => 'SUCCESS', 'currency' => 'ETB'], 'failed'],
            'other payment'  => [['status' => 'SUCCESS', 'merchant_reference' => 'someone-else'], 'failed'],
        ];
    }

    #[DataProvider('notPaid')]
    public function test_anything_but_a_full_confirmed_payment_is_not_credited(?array $data, string $expected): void
    {
        $user = User::factory()->create();
        $ref = $this->chapaTopup($user, $data);
        $this->postJson("/api/wallet/topup/{$ref}/verify")->assertOk()->assertJsonPath('status', $expected);
        $this->assertSame(0, $this->balance($user));
    }

    public function test_webhooks_need_a_valid_signature(): void
    {
        $user = User::factory()->create();
        $ref = $this->chapaTopup($user, ['status' => 'SUCCESS']);
        $body = json_encode(['webhook_type' => 'payment', 'event' => 'payment.success', 'status' => 'success', 'amount' => '50000', 'merchant_reference' => $ref]);
        $send = fn (string $sig) => $this->call('POST', '/api/webhooks/chapa', [], [], [],
            ['HTTP_X_CHAPA_SIGNATURE' => $sig, 'CONTENT_TYPE' => 'application/json'], $body);

        $send('nope')->assertStatus(400);
        $this->assertSame(0, $this->balance($user));
        $send(hash_hmac('sha256', $body, 'hook'))->assertOk();
        $this->assertSame(50000, $this->balance($user));
    }

    public function test_nobody_can_check_someone_elses_top_up(): void
    {
        $ref = $this->chapaTopup(User::factory()->create(), ['status' => 'SUCCESS']);
        $this->actingAs(User::factory()->create())->postJson("/api/wallet/topup/{$ref}/verify")->assertNotFound();
    }

    public function test_a_refunded_top_up_is_not_credited_again(): void
    {
        $user = User::factory()->create();
        $ref = $this->chapaTopup($user, ['status' => 'SUCCESS']);
        Transaction::where('gateway_reference', $ref)->update(['status' => 'refunded']);
        $this->postJson("/api/wallet/topup/{$ref}/verify")->assertOk()->assertJsonPath('status', 'refunded');
        $this->assertSame(0, $this->balance($user));
    }

    public function test_the_simulated_payment_page_works_in_test_mode_on_a_server(): void
    {
        $this->gateway('production', 'test', '');
        $user = User::factory()->create();
        $this->actingAs($user)->getJson('/api/me/wallet')->assertJsonPath('test_mode', true);

        $paid = $this->postJson('/api/wallet/topup', ['amount_cents' => 50000])->json();
        $this->get($paid['checkout_url'])->assertOk()->assertSee('No real money moves')->assertSee('500.00')->assertDontSee('fail');
        $this->post($paid['checkout_url'], ['outcome' => 'pay'])->assertRedirect(route('payments.return'));
        $this->get(route('payments.return'))->assertOk();
        $this->assertSame(50000, $this->balance($user));
    }

    public function test_the_simulated_payment_page_is_gone_in_live_mode(): void
    {
        $this->gateway('production', 'test', '');
        $user = User::factory()->create();
        $topup = $this->actingAs($user)->postJson('/api/wallet/topup', ['amount_cents' => 50000])->json();

        $this->gateway('production', 'live', 'CHAPA_LIVE_a');
        $this->get($topup['checkout_url'])->assertNotFound();
        $this->post($topup['checkout_url'], ['outcome' => 'pay'])->assertNotFound();
        $this->assertSame(0, $this->balance($user));
    }

    /** A client with a birr wallet; Chapa's dollar payments are switched on or off. */
    private function cardClient(bool $usdOn, ?array $verify = null, int $rate = 15000): User
    {
        config(['akilil.currency' => 'ETB', 'akilil.cards.birr_cents_per_usd' => $rate]);
        $this->gateway('testing', 'test', 'CHAPA_TEST_abc', pages: true);
        Http::fake([
            '*/v2/payments/methods' => Http::response(['data' => [
                ['slug' => 'telebirr', 'can_process_payments' => true, 'supported_currencies' => ['ETB' => ['countries' => ['ET' => ['is_enabled' => true]]]]],
                ['slug' => 'card', 'can_process_payments' => true, 'supported_currencies' => ['USD' => ['countries' => ['ET' => ['is_enabled' => $usdOn]]]]],
            ]]),
            '*/v2/payments/hosted' => Http::response(['data' => ['checkout_url' => 'https://checkout.chapa.global/x']]),
            '*/v2/payments/*/verify' => fn ($r) => Http::response(['data' => ($verify ?? []) + [
                'merchant_reference' => basename(dirname($r->url())), 'status' => 'SUCCESS', 'amount' => 667, 'currency' => 'USD',
            ]]),
            '*/v2/refunds' => Http::response(['data' => ['chapa_reference' => 'r1']]),
        ]);
        $user = User::factory()->create();
        $this->actingAs($user);

        return $user;
    }

    public function test_a_card_from_abroad_pays_dollars_and_fills_the_wallet_in_birr(): void
    {
        $user = $this->cardClient(usdOn: true);
        $this->getJson('/api/me/wallet')->assertJsonPath('card_birr_cents_per_usd', 15000);
        // 1,000 birr at 150 is 6.666… dollars, rounded up.
        $ref = $this->postJson('/api/wallet/topup', ['amount_cents' => 100000, 'method' => 'international_card'])->assertCreated()->json('reference');
        Http::assertSent(fn ($r) => str_ends_with($r->url(), '/hosted') && $r['amount'] === 667 && $r['currency'] === 'USD');
        // A new rate does not change a payment already under way.
        config(['akilil.cards.birr_cents_per_usd' => 20000]);
        $this->postJson("/api/wallet/topup/{$ref}/verify")->assertOk()->assertJson(['status' => 'succeeded', 'amount_cents' => 100000, 'currency' => 'ETB']);
        $this->assertSame(100000, $this->balance($user));

        // A refund returns the dollars that were charged.
        app(\App\Services\AdminOperations::class)->refundTransaction(Transaction::where('gateway_reference', $ref)->first(), 'test');
        Http::assertSent(fn ($r) => str_ends_with($r->url(), '/refunds') && $r['amount'] === 667);
        $this->assertSame(0, $this->balance($user));
    }

    public function test_dollars_must_match_exactly_what_was_asked(): void
    {
        foreach ([['amount' => 666], ['amount' => 100000, 'currency' => 'ETB']] as $wrong) {
            $user = $this->cardClient(usdOn: true, verify: $wrong);
            $ref = $this->postJson('/api/wallet/topup', ['amount_cents' => 100000, 'method' => 'international_card'])->json('reference');
            $this->postJson("/api/wallet/topup/{$ref}/verify")->assertJsonPath('status', 'failed');
            $this->assertSame(0, $this->balance($user));
            Http::swap(new \Illuminate\Http\Client\Factory());
        }
    }

    public function test_the_card_choice_is_hidden_until_it_can_work(): void
    {
        foreach ([[false, 15000], [true, 0]] as [$usdOn, $rate]) {
            \Illuminate\Support\Facades\Cache::flush();
            Http::swap(new \Illuminate\Http\Client\Factory());
            $this->cardClient($usdOn, rate: $rate);
            $this->getJson('/api/me/wallet')->assertOk()->assertJsonPath('card_birr_cents_per_usd', null);
            $this->postJson('/api/wallet/topup', ['amount_cents' => 100000, 'method' => 'international_card'])->assertStatus(503);
            // Birr payments are not affected.
            $this->postJson('/api/wallet/topup', ['amount_cents' => 100000])->assertCreated();
        }
    }

    public function test_a_card_payment_is_at_least_one_dollar(): void
    {
        $this->cardClient(usdOn: true);
        $this->postJson('/api/wallet/topup', ['amount_cents' => 14000, 'method' => 'international_card'])->assertStatus(503);
        $this->postJson('/api/wallet/topup', ['amount_cents' => 15000, 'method' => 'international_card'])->assertCreated();
    }
}
