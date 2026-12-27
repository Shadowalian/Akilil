<?php

namespace App\Services;

use App\Models\Payout;
use App\Models\PayoutAccount;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Notifications\PayoutProcessedNotification;
use App\Services\Payments\GatewayException;
use App\Services\Payments\PaymentGateway;
use App\Services\Payments\PayoutGateway;
use App\Services\Payments\PayoutRefused;
use App\Services\Payments\PayoutState;
use App\Services\Payments\TestMoney;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Professionals withdrawing what they earned, whenever they like.
 *
 * The payout is written down before the provider is called, under a lock, so
 * the same money can never be sent twice. If we cannot tell whether the
 * provider took it, it stays "processing" (and off the balance) until
 * refresh() gets a clear answer.
 */
class WithdrawalService
{
    public function __construct(
        private readonly PaymentGateway $gateway,
        private readonly EarningsService $earnings,
    ) {}

    /** @return list<array{slug:string, name:string, type:string}> */
    public function banks(string $currency): array
    {
        return $this->payouts()->banks($currency);
    }

    public function withdraw(User $user, int $amountCents, string $currency): Payout
    {
        $gateway = $this->payouts();
        TestMoney::mustBeGone($this->gateway);
        $account = PayoutAccount::where('user_id', $user->id)->first();
        if (! $account) {
            throw new \DomainException('Add where to send your money first.');
        }

        $payout = DB::transaction(function () use ($user, $amountCents, $currency, $account) {
            User::whereKey($user->id)->lockForUpdate()->first();
            if ($amountCents > $this->earnings->availableCents($user)) {
                throw new \DomainException('That is more than your available balance.');
            }

            return Payout::create([
                'professional_user_id' => $user->id,
                'amount_cents'         => $amountCents,
                'currency'             => $currency,
                'platform_fee_cents'   => 0,
                'status'               => 'processing',
                'gateway'              => $this->gateway->name(),
                'gateway_payout_id'    => 'ap'.Str::lower(Str::random(18)),
                'destination'          => $account->bank_name.' '.$account->masked(),
                'scheduled_for'        => now()->toDateString(),
            ]);
        });

        try {
            $state = $gateway->payout($payout->gateway_payout_id, $amountCents, $currency, [
                'bank_slug'      => $account->bank_slug,
                'bank_name'      => $account->bank_name,
                'account_name'   => $account->account_name,
                'account_number' => $account->account_number,
            ]);
        } catch (PayoutRefused $e) {
            $this->fail($payout, $e->getMessage(), notify: false);
            throw $e;
        } catch (GatewayException) {
            return $payout;   // Unclear: refresh() finds out.
        }
        $this->apply($payout, $state);

        return $payout->fresh();
    }

    /** Ask the provider about a payout that is on its way, or was sent and may have bounced. */
    public function refresh(Payout $payout): void
    {
        if (! in_array($payout->status, ['processing', 'succeeded'], true)
            || $payout->gateway !== $this->gateway->name() || ! $this->gateway instanceof PayoutGateway) {
            return;
        }
        $this->apply($payout, $this->gateway->checkPayout($payout->gateway_payout_id));
    }

    private function apply(Payout $payout, PayoutState $state): void
    {
        if ($state === PayoutState::Sent) {
            $sent = Payout::whereKey($payout->id)->where('status', 'processing')
                ->update(['status' => 'succeeded', 'processed_at' => now()]);
            if ($sent) {
                $payout->professional?->notify(new PayoutProcessedNotification($payout->fresh()));
            }
        } elseif ($state === PayoutState::Failed
            // Never arrived at the provider, and has had time to.
            || ($state === PayoutState::Unknown && $payout->status === 'processing' && $payout->created_at->lt(now()->subMinutes(15)))) {
            $this->fail($payout, 'The bank did not accept it. Check your account details.');
        }
    }

    /** A failed payout no longer counts as withdrawn, so the money is available again. */
    private function fail(Payout $payout, string $reason, bool $notify = true): void
    {
        $failed = Payout::whereKey($payout->id)->whereIn('status', ['processing', 'succeeded'])
            ->update(['status' => 'failed', 'failure_reason' => $reason, 'processed_at' => now()]);
        if ($failed && $notify) {
            $payout->professional?->notify(new AdminMessageNotification(
                'Your withdrawal could not be sent',
                "{$reason} The money is back in your available balance.",
            ));
        }
    }

    private function payouts(): PayoutGateway
    {
        return $this->gateway instanceof PayoutGateway
            ? $this->gateway
            : throw new GatewayException('Withdrawals are not set up yet. Please try again later.');
    }
}
