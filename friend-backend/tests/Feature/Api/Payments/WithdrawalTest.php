<?php

namespace Tests\Feature\Api\Payments;

use App\Models\Earning;
use App\Models\Payout;
use App\Models\PayoutAccount;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Services\EarningsService;
use App\Services\Payments\ChapaGateway;
use App\Services\Payments\PaymentGateway;
use App\Services\WithdrawalService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class WithdrawalTest extends TestCase
{
    use RefreshDatabase;

    private function pro(int $earned = 50000, bool $account = true): User
    {
        $pro = User::factory()->create(['role' => 'professional']);
        Earning::create([
            'professional_user_id' => $pro->id, 'kind' => 'session', 'source_type' => 'seed', 'source_id' => $pro->id,
            'gross_cents' => $earned, 'fee_cents' => 0, 'net_cents' => $earned, 'currency' => 'ETB', 'status' => 'available',
        ]);
        if ($account) {
            PayoutAccount::create(['user_id' => $pro->id, 'bank_slug' => 'telebirr', 'bank_name' => 'telebirr', 'account_name' => 'Hana T', 'account_number' => '251911234567']);
        }

        return $pro;
    }

    private function available(User $pro): int
    {
        return app(EarningsService::class)->availableCents($pro);
    }

    private function live(): void
    {
        $this->app->instance(PaymentGateway::class, new ChapaGateway('CHAPA_LIVE_x', 'hook'));
    }

    private function withdraw(User $pro, int $cents = 20000)
    {
        return $this->actingAs($pro)->postJson('/api/professional/payouts', ['amount_cents' => $cents]);
    }

    public function test_a_test_mode_withdrawal_succeeds_straight_away(): void
    {
        $pro = $this->pro();
        $this->withdraw($pro)->assertCreated()->assertJsonPath('status', 'succeeded')
            ->assertJsonPath('destination', 'telebirr •••• 4567');
        $this->assertSame(30000, $this->available($pro));
        $this->withdraw($pro, 30001)->assertStatus(422)->assertJsonPath('available_cents', 30000);
    }

    public function test_the_account_needs_the_password_and_is_stored_encrypted(): void
    {
        $pro = $this->pro(account: false);
        $this->withdraw($pro)->assertStatus(422)->assertJsonPath('code', 'no_payout_account');
        $this->getJson('/api/professional/payout-account')->assertOk()
            ->assertJsonPath('account', null)->assertJsonPath('banks.0.slug', 'telebirr');

        $form = ['bank_slug' => 'telebirr', 'account_name' => 'Hana Tesfaye', 'account_number' => '0911 234 567', 'password' => 'password'];
        $save = fn (array $change = []) => $this->putJson('/api/professional/payout-account', $change + $form);
        $save(['password' => 'wrong'])->assertStatus(422);
        $save(['account_number' => '12345'])->assertStatus(422);
        $save(['bank_slug' => 'nowhere'])->assertStatus(422);
        $this->assertSame(0, PayoutAccount::count());

        $save()->assertOk()->assertJsonPath('account.account_number', '•••• 4567');
        $this->assertSame('251911234567', PayoutAccount::first()->account_number);
        $this->assertStringNotContainsString('911234567', DB::table('payout_accounts')->value('account_number'));
        $this->assertSame(1, $pro->notifications()->count());
    }

    public function test_clients_cannot_withdraw(): void
    {
        $client = User::factory()->create(['role' => 'user']);
        $this->withdraw($client)->assertForbidden();
        $this->getJson('/api/professional/payout-account')->assertForbidden();
    }

    public function test_a_live_withdrawal_is_sent_once_and_confirmed_by_webhook(): void
    {
        $this->live();
        $pro = $this->pro();
        $status = 'PENDING';
        Http::fake([
            '*/v2/payouts' => Http::response(['status' => 'success', 'data' => ['status' => 'PENDING']]),
            '*/v2/payouts/*/verify' => function ($r) use (&$status) {
                return Http::response(['data' => ['merchant_reference' => basename(dirname($r->url())), 'status' => $status]]);
            },
        ]);
        $this->withdraw($pro)->assertCreated()->assertJsonPath('status', 'processing');
        $this->assertSame(30000, $this->available($pro));
        $payout = Payout::first();
        Http::assertSent(fn ($r) => $r['amount'] === 20000 && $r['account']['account_number'] === '251911234567'
            && $r['merchant_reference'] === $payout->gateway_payout_id && $r->hasHeader('Idempotency-Key', $payout->gateway_payout_id));

        $hook = function () use ($payout) {
            $body = json_encode(['webhook_type' => 'payout', 'event' => 'payout.success', 'merchant_reference' => $payout->gateway_payout_id]);
            $this->call('POST', '/api/webhooks/chapa', [], [], [], ['HTTP_X_CHAPA_SIGNATURE' => hash_hmac('sha256', $body, 'hook')], $body)->assertOk();

            return $payout->fresh()->status;
        };
        $this->assertSame('processing', $hook());   // Chapa's own answer decides
        $status = 'SUCCESS';
        $this->assertSame('succeeded', $hook());
        // The bank sent it back afterwards: the money is available again.
        $status = 'REVERSED';
        $this->assertSame('failed', $hook());
        $this->assertSame(50000, $this->available($pro));
    }

    public function test_a_refused_withdrawal_returns_the_money(): void
    {
        $this->live();
        $pro = $this->pro();
        Http::fake(['*' => Http::response(['status' => 'error', 'error' => ['code' => 'INVALID_FORMAT']], 400)]);
        $this->withdraw($pro)->assertStatus(503);
        $this->assertSame('failed', Payout::first()->status);
        $this->assertSame(50000, $this->available($pro));
    }

    public function test_an_unclear_answer_holds_the_money_until_it_is_known(): void
    {
        $this->live();
        $pro = $this->pro();
        Http::fake(['*/v2/payouts' => Http::response('', 500), '*/verify' => Http::response(['status' => 'error'], 404)]);
        $this->withdraw($pro)->assertCreated()->assertJsonPath('status', 'processing');
        $refresh = fn () => app(WithdrawalService::class)->refresh(Payout::first());
        $refresh();
        $this->assertSame(30000, $this->available($pro));   // too early to say it never arrived
        $this->travel(16)->minutes();
        $refresh();
        $this->assertSame('failed', Payout::first()->status);
        $this->assertSame(50000, $this->available($pro));
    }

    public function test_test_money_blocks_live_payments_until_it_is_cleared(): void
    {
        $client = User::factory()->create();
        $wallets = app(\App\Services\WalletService::class);
        $wallets->completeTopup($wallets->beginTopup($client, 50000)['session']->reference);
        $pro = $this->pro();

        $this->live();
        Http::fake(['*/v2/payments/hosted' => Http::response(['data' => ['checkout_url' => 'https://checkout.chapa.global/x']])]);
        $this->withdraw($pro)->assertStatus(503);
        $this->actingAs($client)->postJson('/api/wallet/topup', ['amount_cents' => 50000])->assertStatus(503);
        Http::assertNothingSent();

        $this->assertSame(0, Artisan::call('akilil:clear-test-money', ['--force' => true]));
        $this->assertSame(0, (int) Wallet::where('user_id', $client->id)->value('balance_cents'));
        $this->assertSame(0, $this->available($pro));
        $this->postJson('/api/wallet/topup', ['amount_cents' => 50000])->assertCreated();

        // With real payments in, the command refuses to touch anything.
        Transaction::latest('id')->first()->update(['status' => 'succeeded']);
        $this->assertSame(1, Artisan::call('akilil:clear-test-money', ['--force' => true]));
    }
}
