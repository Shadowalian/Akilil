<?php

namespace Tests\Feature\Admin;

use App\Filament\Pages\PlatformSettings;
use App\Filament\Resources\AppointmentResource\Pages\ListAppointments;
use App\Filament\Resources\PayoutResource\Pages\ListPayouts;
use App\Filament\Resources\UserResource\Pages\ListUsers;
use App\Models\Earning;
use App\Models\PlatformSetting;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Services\AdminOperations;
use App\Services\EarningsService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Livewire\Livewire;
use Tests\Support\SeedsAdminWorld;
use Tests\TestCase;

class AdminOperationsTest extends TestCase
{
    use RefreshDatabase, SeedsAdminWorld;

    private function ops(): AdminOperations
    {
        return app(AdminOperations::class);
    }

    public function test_cancelling_a_booking_refunds_the_client_and_reverses_the_earning(): void
    {
        $this->actingAs($this->staff('support'));
        $w = $this->seedWorld();

        Livewire::test(ListAppointments::class)
            ->callTableAction('cancel', $w['appt'], ['reason' => 'Professional is ill'])
            ->assertHasNoTableActionErrors();

        $this->assertSame('cancelled', $w['appt']->fresh()->status);
        $this->assertSame(50000, $w['appt']->fresh()->refunded_cents);
        $this->assertSame(150000, Wallet::where('user_id', $w['client']->id)->value('balance_cents'));
        $this->assertSame('reversed', Earning::where('source_id', $w['appt']->id)->value('status'));

        // A second cancel is refused and pays nothing more.
        $this->expectException(\DomainException::class);
        $this->ops()->cancelBooking($w['appt']->fresh(), 'again');
    }

    public function test_refunding_a_wallet_payment_credits_the_wallet_once(): void
    {
        $this->actingAs($this->staff('admin'));
        $w = $this->seedWorld();

        $this->ops()->refundTransaction($w['payment'], 'Goodwill');

        $this->assertSame('refunded', $w['payment']->fresh()->status);
        $this->assertSame(150000, Wallet::where('user_id', $w['client']->id)->value('balance_cents'));
        $this->assertSame(1, Transaction::where('type', 'refund')->where('reference_id', $w['payment']->id)->count());

        try {
            $this->ops()->refundTransaction($w['payment']->fresh(), 'again');
            $this->fail('Refunded twice');
        } catch (\DomainException) {
        }
        $this->assertSame(150000, Wallet::where('user_id', $w['client']->id)->value('balance_cents'));
    }

    public function test_payout_lifecycle_and_failure_returns_the_money(): void
    {
        $this->actingAs($this->staff('admin'));
        $w = $this->seedWorld();
        $earnings = app(EarningsService::class);

        $this->assertSame(30000, $earnings->availableCents($w['proUser']));   // 40000 earned − 10000 requested

        Livewire::test(ListPayouts::class)
            ->callTableAction('start', $w['payout'])
            ->callTableAction('fail', $w['payout'], ['reason' => 'Wrong account number']);

        $this->assertSame('failed', $w['payout']->fresh()->status);
        $this->assertSame(40000, $earnings->availableCents($w['proUser']));

        $second = $w['payout']->replicate()->fill(['status' => 'scheduled']);
        $second->save();
        Livewire::test(ListPayouts::class)
            ->callTableAction('complete', $second, ['method' => 'telebirr', 'reference' => 'TB-123']);
        $this->assertSame('succeeded', $second->fresh()->status);
        $this->assertSame('TB-123', $second->fresh()->gateway_payout_id);
        $this->assertSame(30000, $earnings->availableCents($w['proUser']));
    }

    public function test_wallet_adjustment_cannot_go_negative(): void
    {
        $this->actingAs($this->staff('admin'));
        $w = $this->seedWorld();

        $this->ops()->adjustWallet($w['client'], -40000, 'Correction');
        $this->assertSame(60000, Wallet::where('user_id', $w['client']->id)->value('balance_cents'));

        $this->expectException(\DomainException::class);
        $this->ops()->adjustWallet($w['client'], -70000, 'Too much');
    }

    public function test_suspending_signs_the_person_out_and_blocks_the_api(): void
    {
        $this->actingAs($this->staff('support'));
        $w = $this->seedWorld();
        $token = $w['proUser']->createToken('app')->plainTextToken;

        Livewire::test(ListUsers::class)
            ->callTableAction('suspend', $w['proUser'], ['reason' => 'Fraud report']);

        $this->assertSoftDeleted('users', ['id' => $w['proUser']->id]);
        $this->assertFalse((bool) $w['profile']->fresh()->is_accepting_clients);
        $this->assertDatabaseHas('audit_logs', ['action' => 'suspended:user', 'subject_id' => $w['proUser']->id]);

        auth()->forgetGuards();
        $this->withToken($token)->getJson('/api/me')->assertUnauthorized();
    }

    public function test_the_last_admin_cannot_be_removed(): void
    {
        $admin = $this->staff('admin');
        $this->actingAs($admin);

        $this->expectException(\DomainException::class);
        $this->ops()->setStaffRoles($admin, ['support']);
    }

    public function test_support_cannot_adjust_wallets_or_change_roles(): void
    {
        $this->actingAs($this->staff('support'));
        $w = $this->seedWorld();

        Livewire::test(ListUsers::class)
            ->assertTableActionHidden('adjust_wallet', $w['client'])
            ->assertTableActionHidden('staff_roles', $w['client']);
    }

    public function test_settings_change_the_fee_and_close_sign_ups(): void
    {
        $this->actingAs($this->staff('admin'));

        Livewire::test(PlatformSettings::class)
            ->set('data.akilil__fees__session_percent', 15)
            ->set('data.akilil__registrations_open', false)
            ->call('save')
            ->assertHasNoErrors();

        $this->assertSame(15.0, (float) PlatformSetting::find('akilil.fees.session_percent')->value);
        $this->assertSame(15.0, (float) config('akilil.fees.session_percent'));

        $this->postJson('/api/auth/register', [
            'name' => 'New', 'email' => 'new@example.com', 'password' => 'Pass-word-9',
            'password_confirmation' => 'Pass-word-9', 'date_of_birth' => '1990-01-01', 'terms_accepted' => true,
        ])->assertStatus(503);
        $this->getJson('/api/platform-status')->assertOk()->assertJson(['registrations_open' => false]);
    }

    public function test_an_admin_sets_and_changes_the_dollar_rate(): void
    {
        config(['akilil.currency' => 'ETB']);
        $client = User::factory()->create();
        $rate = fn () => $this->actingAs($client)->getJson('/api/me/wallet')->assertOk()->json('card_birr_cents_per_usd');
        $this->assertNull($rate());

        // Typed in birr, kept in cents, shown again in birr.
        foreach (['150.25' => 15025, '160' => 16000, '0' => null] as $typed => $expected) {
            $this->actingAs($this->staff('admin'));
            Livewire::test(PlatformSettings::class)
                ->set('data.akilil__cards__birr_cents_per_usd', $typed)->call('save')->assertHasNoErrors();
            Livewire::test(PlatformSettings::class)->assertSet('data.akilil__cards__birr_cents_per_usd', (float) $typed);
            $this->assertSame($expected, $rate());
        }
    }

    public function test_audit_log_never_stores_secrets(): void
    {
        $this->actingAs($this->staff('admin'));
        $user = User::factory()->create();
        $user->forceFill(['password' => 'Another-pass-1', 'totp_secret' => 'SECRET'])->save();

        $row = \App\Models\AuditLog::where('subject_id', $user->id)->where('action', 'updated:user')->latest('id')->first();
        $this->assertSame('[redacted]', $row->after['password']);
        $this->assertSame('[redacted]', $row->after['totp_secret']);
    }
}
