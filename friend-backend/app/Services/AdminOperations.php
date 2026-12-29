<?php

namespace App\Services;

use App\Models\Appointment;
use App\Models\Payout;
use App\Models\TherapyGroupMeeting;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Notifications\AdminMessageNotification;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

/**
 * Everything the admin panel does that moves money or changes an account.
 * Kept out of the Filament classes so each operation is one transaction,
 * has one set of rules, and is covered by tests.
 */
class AdminOperations
{
    public function __construct(
        private readonly WalletService $wallet,
        private readonly EarningsService $earnings,
    ) {}

    /* ---------------------------------------------------------------- */
    /* Bookings                                                           */
    /* ---------------------------------------------------------------- */

    /**
     * Staff cancel a booking. The client always gets back everything they
     * paid that has not already been refunded, and any earning the
     * professional booked for it is reversed. $leaving is closing their
     * account, so they are not written to.
     */
    public function cancelBooking(Appointment $appt, string $reason, ?User $leaving = null): int
    {
        if (! in_array($appt->status, ['pending', 'confirmed', 'rescheduled', 'in_progress'], true)) {
            throw new \DomainException('This booking can no longer be cancelled.');
        }

        return DB::transaction(function () use ($appt, $reason, $leaving) {
            $appt = Appointment::whereKey($appt->id)->lockForUpdate()->firstOrFail();
            $refund = max(0, (int) $appt->price_cents - (int) $appt->refunded_cents);

            $appt->update([
                'status'              => 'cancelled',
                'cancelled_at'        => now(),
                'cancelled_by'        => Auth::id(),
                'cancellation_reason' => 'Cancelled by Akilil support: '.$reason,
                'refunded_cents'      => (int) $appt->refunded_cents + $refund,
            ]);

            if ($refund > 0 && $appt->client) {
                $this->wallet->credit($appt->client, $refund, $appt->currency, 'refund', $appt, 'admin_cancel');
            }
            $this->earnings->reverse($appt);

            $when = $appt->scheduled_at?->format('M j, g:i A');
            $money = $refund > 0 ? ' '.$this->money($refund, $appt->currency).' is back in your wallet.' : '';
            $tell = fn (?User $u) => $u && $u->id !== $leaving?->id ? $u : null;
            $tell($appt->client)?->notify(new AdminMessageNotification(
                'Your session was cancelled',
                "Your session on {$when} was cancelled by Akilil support. Reason: {$reason}.{$money}",
            ));
            $tell($appt->professional)?->notify(new AdminMessageNotification(
                'A session was cancelled',
                "Your session on {$when} was cancelled by Akilil support. Reason: {$reason}.",
            ));

            return $refund;
        });
    }

    /** Staff cancel a group meeting: every reserved seat is refunded. */
    public function cancelGroupMeeting(TherapyGroupMeeting $meeting, string $reason, ?User $leaving = null): int
    {
        if ($meeting->status !== 'scheduled') {
            throw new \DomainException('Only a scheduled meeting can be cancelled.');
        }

        return DB::transaction(function () use ($meeting, $reason, $leaving) {
            $refunded = 0;
            $meeting->update(['status' => 'cancelled']);
            foreach ($meeting->reservedSeats()->with('user')->get() as $seat) {
                if ($seat->price_cents > 0 && $seat->user) {
                    $this->wallet->credit($seat->user, $seat->price_cents, $seat->currency, 'refund', $seat, 'admin_meeting_cancel');
                    $refunded += $seat->price_cents;
                }
                $seat->update(['status' => 'refunded']);
                $seat->user?->notify(new AdminMessageNotification(
                    'A group meeting was cancelled',
                    "\"{$meeting->group?->title}\" on {$meeting->scheduled_at?->format('M j, g:i A')} was cancelled. Reason: {$reason}."
                        .($seat->price_cents > 0 ? ' Your seat has been refunded to your wallet.' : ''),
                ));
            }
            $host = $meeting->group?->professional;
            if ($host && $host->id !== $leaving?->id) {
                $host->notify(new AdminMessageNotification(
                    'Your group meeting was cancelled',
                    "Akilil support cancelled \"{$meeting->group->title}\". Reason: {$reason}. Everyone was refunded.",
                ));
            }

            return $refunded;
        });
    }

    /* ---------------------------------------------------------------- */
    /* Wallet                                                             */
    /* ---------------------------------------------------------------- */

    /**
     * Refund a wallet-paid charge (session, seat, gift) back into the
     * client's wallet. Card top-ups are refunded through the gateway.
     */
    public function refundTransaction(Transaction $tx, string $reason): Transaction
    {
        if ($tx->status !== 'succeeded') {
            throw new \DomainException('Only a succeeded transaction can be refunded.');
        }
        if (in_array($tx->type, ['refund', 'payout', 'adjustment'], true)) {
            throw new \DomainException('This kind of transaction cannot be refunded.');
        }
        $already = Transaction::where('type', 'refund')
            ->where('reference_type', Transaction::class)
            ->where('reference_id', $tx->id)
            ->exists();
        if ($already) {
            throw new \DomainException('This transaction was already refunded.');
        }

        return DB::transaction(function () use ($tx, $reason) {
            if ($tx->type === 'topup') {
                // Money goes back to the card, so it leaves the wallet.
                $wallet = Wallet::whereKey($tx->wallet_id)->lockForUpdate()->firstOrFail();
                if ($wallet->balance_cents < $tx->amount_cents) {
                    throw new \DomainException('The wallet no longer holds this amount; it has been spent.');
                }
                app(\App\Services\Payments\PaymentGateway::class)
                    ->refund($tx->gateway_reference ?? (string) $tx->id, $tx->charged_cents ?? (int) $tx->amount_cents);
                $wallet->update([
                    'balance_cents' => $wallet->balance_cents - $tx->amount_cents,
                    'version'       => $wallet->version + 1,
                ]);
                $refund = Transaction::create([
                    'wallet_id'      => $wallet->id,
                    'user_id'        => $tx->user_id,
                    'type'           => 'refund',
                    'status'         => 'succeeded',
                    'amount_cents'   => $tx->amount_cents,
                    'currency'       => $tx->currency,
                    'gateway'        => $tx->gateway,
                    'processed_at'   => now(),
                    'reference_type' => Transaction::class,
                    'reference_id'   => $tx->id,
                    'failure_reason' => 'To card: '.$reason,
                ]);
            } else {
                $refund = $this->wallet->credit($tx->user, (int) $tx->amount_cents, $tx->currency, 'refund', $tx, $reason);
                if ($tx->reference) {
                    $this->earnings->reverse($tx->reference);
                }
            }

            $tx->update(['status' => 'refunded']);
            $tx->user?->notify(new AdminMessageNotification(
                'You have been refunded',
                $this->money((int) $tx->amount_cents, $tx->currency).' was refunded'
                    .($tx->type === 'topup' ? ' to your card.' : ' to your Akilil wallet.'),
            ));

            return $refund;
        });
    }

    /** Goodwill credit or correction. Positive adds, negative removes. */
    public function adjustWallet(User $user, int $amountCents, string $reason): Transaction
    {
        if ($amountCents === 0) {
            throw new \DomainException('Enter an amount other than zero.');
        }

        return DB::transaction(function () use ($user, $amountCents, $reason) {
            $currency = config('akilil.currency');
            $this->wallet->walletFor($user, $currency);
            $wallet = Wallet::where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            if ($wallet->balance_cents + $amountCents < 0) {
                throw new \DomainException('That would make the balance negative.');
            }
            $wallet->update([
                'balance_cents' => $wallet->balance_cents + $amountCents,
                'version'       => $wallet->version + 1,
            ]);

            return Transaction::create([
                'wallet_id'      => $wallet->id,
                'user_id'        => $user->id,
                'type'           => 'adjustment',
                'status'         => 'succeeded',
                'amount_cents'   => $amountCents,
                'currency'       => $wallet->currency,
                'processed_at'   => now(),
                'failure_reason' => $reason,
            ]);
        });
    }

    /* ---------------------------------------------------------------- */
    /* Payouts                                                            */
    /* ---------------------------------------------------------------- */

    public function startPayout(Payout $payout): void
    {
        $this->requirePayoutStatus($payout, ['scheduled']);
        $payout->update(['status' => 'processing']);
    }

    public function completePayout(Payout $payout, string $reference, ?string $method = null): void
    {
        $this->requirePayoutStatus($payout, ['scheduled', 'processing']);
        $payout->update([
            'status'            => 'succeeded',
            'gateway'           => $method ?: $payout->gateway,
            'gateway_payout_id' => $reference,
            'processed_at'      => now(),
        ]);
        $payout->professional?->notify(new AdminMessageNotification(
            'Your payout was sent',
            $this->money((int) $payout->amount_cents, $payout->currency)." is on its way. Reference: {$reference}.",
        ));
    }

    /** A failed payout no longer counts as withdrawn, so the money is available again. */
    public function failPayout(Payout $payout, string $reason): void
    {
        $this->requirePayoutStatus($payout, ['scheduled', 'processing']);
        $payout->update(['status' => 'failed', 'failure_reason' => $reason, 'processed_at' => now()]);
        $payout->professional?->notify(new AdminMessageNotification(
            'Your payout could not be sent',
            "Reason: {$reason}. The money is back in your available balance; please check your payout details and request again.",
        ));
    }

    private function requirePayoutStatus(Payout $payout, array $allowed): void
    {
        // Sending it by hand as well would pay the person twice.
        if ($payout->status === 'processing' && in_array($payout->gateway, ['chapa', 'chapa_test'], true)) {
            throw new \DomainException('Chapa is sending this payout; it updates by itself. If it is stuck, resolve it in the Chapa dashboard.');
        }
        if (! in_array($payout->status, $allowed, true)) {
            throw new \DomainException('This payout is already '.$payout->status.'.');
        }
    }

    /* ---------------------------------------------------------------- */
    /* Accounts                                                           */
    /* ---------------------------------------------------------------- */

    /** Suspend: sign out everywhere and block sign-in. Reversible. */
    public function suspend(User $user, string $reason): void
    {
        if ($user->is(Auth::user())) {
            throw new \DomainException('You cannot suspend your own account.');
        }
        if ($user->hasRole('admin') && User::role('admin')->count() <= 1) {
            throw new \DomainException('This is the last admin account.');
        }
        DB::transaction(function () use ($user, $reason) {
            $user->tokens()->delete();
            $user->devices()->delete();
            DB::table('sessions')->where('user_id', $user->id)->delete();
            $user->professionalProfile?->update(['is_accepting_clients' => false]);
            $user->delete();
        });
        \App\Models\AuditLog::create([
            'admin_id'     => Auth::id(),
            'action'       => 'suspended:user',
            'subject_type' => User::class,
            'subject_id'   => $user->id,
            'after'        => ['reason' => $reason],
            'ip_address'   => request()->ip(),
            'route'        => request()->path(),
        ]);
    }

    public function reactivate(User $user): void
    {
        if ($user->account_deleted_at) {
            throw new \DomainException('This person deleted their account. It cannot be restored.');
        }
        $user->restore();
    }

    /** For a user who lost their phone. They set 2FA up again on next sign-in. */
    public function resetTwoFactor(User $user): void
    {
        $user->forceFill([
            'totp_secret'         => null,
            'totp_enabled'        => false,
            'totp_recovery_codes' => null,
            'totp_confirmed_at'   => null,
        ])->save();
        $user->tokens()->delete();
        $user->devices()->delete();
    }

    /** Give or take staff roles. An admin cannot demote the last admin. */
    public function setStaffRoles(User $user, array $roles): void
    {
        $roles = array_values(array_intersect($roles, ['admin', 'support', 'moderator']));
        if ($user->hasRole('admin') && ! in_array('admin', $roles, true) && User::role('admin')->count() <= 1) {
            throw new \DomainException('This is the last admin account.');
        }
        $before = $user->getRoleNames()->all();
        $user->syncRoles($roles);
        \App\Models\AuditLog::create([
            'admin_id'     => Auth::id(),
            'action'       => 'roles:user',
            'subject_type' => User::class,
            'subject_id'   => $user->id,
            'before'       => ['roles' => $before],
            'after'        => ['roles' => $roles],
            'ip_address'   => request()->ip(),
            'route'        => request()->path(),
        ]);
    }

    public function money(int $cents, ?string $currency): string
    {
        return number_format($cents / 100, 2).' '.($currency ?: config('akilil.currency'));
    }
}
