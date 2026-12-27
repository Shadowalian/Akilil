<?php

namespace App\Services\Payments;

use App\Models\Appointment;
use App\Models\Earning;
use App\Models\Payout;
use App\Models\TherapyGroupMeetingSeat;
use App\Models\Transaction;
use App\Models\Wallet;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * Money from test mode sits in ordinary wallets and earnings. It must be gone
 * before real money is handled, or people could withdraw money that never
 * existed. `php artisan akilil:clear-test-money` removes it.
 */
class TestMoney
{
    private const GATEWAYS = ['simulated', 'chapa_test'];

    public static function exists(): bool
    {
        return Transaction::whereIn('gateway', self::GATEWAYS)->where('type', 'topup')->where('status', 'succeeded')->exists();
    }

    /** Real gateways refuse to work until test money is cleared. */
    public static function mustBeGone(PaymentGateway $gateway): void
    {
        if (! $gateway->isTest() && self::exists()) {
            Log::critical('Payments are off: run php artisan akilil:clear-test-money first');
            throw new GatewayException('Payments are not set up yet. Please try again later.');
        }
    }

    public static function realMoneyExists(): bool
    {
        return Transaction::whereIn('gateway', ['chapa', 'stripe'])->where('status', 'succeeded')->exists();
    }

    public static function clear(): void
    {
        DB::transaction(function () {
            Wallet::query()->update([
                'balance_cents' => 0, 'pending_cents' => 0, 'lifetime_topup_cents' => 0, 'lifetime_spent_cents' => 0,
                'version' => DB::raw('version + 1'),
            ]);
            Transaction::whereIn('status', ['pending', 'processing', 'succeeded'])
                ->update(['status' => 'cancelled', 'failure_reason' => 'test_money_cleared']);
            Earning::where('status', 'available')->update(['status' => 'reversed']);
            Payout::whereIn('status', ['scheduled', 'processing', 'succeeded'])
                ->update(['status' => 'cancelled', 'failure_reason' => 'test_money_cleared']);
            // Still-open bookings paid with test money must neither refund nor
            // earn real money later.
            Appointment::whereIn('status', ['pending', 'confirmed', 'rescheduled', 'in_progress'])->update(['price_cents' => 0]);
            TherapyGroupMeetingSeat::query()->update(['price_cents' => 0]);
        });
    }
}
