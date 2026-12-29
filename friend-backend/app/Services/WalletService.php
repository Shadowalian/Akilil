<?php

namespace App\Services;

use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Services\Payments\GatewayException;
use App\Services\Payments\PaymentGateway;
use App\Services\Payments\TestMoney;
use App\Services\Payments\VerifiedPayment;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * WalletService — the single entry point for moving money into /
 * out of a user's wallet.
 *
 * Why a service: every state change involves a wallet (read),
 * a transaction (write), and a gateway call (side effect). Keeping
 * this in one place ensures:
 *   - DB::transaction wraps every mutation (no double-credit)
 *   - Optimistic locking via the `version` column
 *   - Wallet is auto-created on first use (lazy)
 *   - Refunds always create a NEW transaction (no mutation in place)
 */
class WalletService
{
    public function __construct(private readonly PaymentGateway $gateway) {}

    /**
     * The user's wallet, created on first use. A user has exactly one
     * wallet (wallets.user_id is unique) in the platform currency.
     */
    public function walletFor(User $user, ?string $currency = null): Wallet
    {
        return Wallet::firstOrCreate(
            ['user_id' => $user->id],
            ['currency' => $currency ?: config('akilil.currency'), 'balance_cents' => 0, 'pending_cents' => 0],
        );
    }

    /** True when the wallet can cover a charge in this currency. */
    public function canAfford(User $user, int $amountCents, string $currency): bool
    {
        $wallet = $this->walletFor($user, $currency);

        return $wallet->currency === $currency && $wallet->balance_cents >= $amountCents;
    }

    /**
     * Birr cents per US dollar for cards from abroad, or null while they
     * cannot be used (no rate set, or the provider has no dollar payments).
     */
    public function cardRate(string $walletCurrency): ?int
    {
        $rate = (int) config('akilil.cards.birr_cents_per_usd');

        return $rate > 0 && $walletCurrency === 'ETB' && $this->gateway->accepts('USD') ? $rate : null;
    }

    /**
     * Begin a top-up: creates a Transaction in `pending` and returns
     * a CheckoutSession the user is redirected to. On webhook
     * `checkout.session.completed`, the controller calls
     * [completeTopup] to flip the transaction to `succeeded` and
     * credit the wallet.
     *
     * $internationalCard: charge US dollars; the wallet still gets
     * $amountCents in its own currency.
     */
    public function beginTopup(User $user, int $amountCents, string $currency = 'USD', bool $internationalCard = false): array
    {
        TestMoney::mustBeGone($this->gateway);
        $wallet = $this->walletFor($user, $currency);

        [$charge, $chargeCurrency] = [$amountCents, $currency];
        if ($internationalCard) {
            $rate = $this->cardRate($currency)
                ?? throw new GatewayException('International cards are not available right now. Please choose another way to pay.');
            // Rounded up to the cent, and at least Chapa's minimum of 1 dollar.
            [$charge, $chargeCurrency] = [intdiv($amountCents * 100 + $rate - 1, $rate), 'USD'];
            if ($charge < 100) {
                throw new GatewayException('Card payments start at 1 US dollar. Please choose a larger amount.');
            }
        }

        $tx = DB::transaction(function () use ($user, $wallet, $amountCents, $currency, $charge, $chargeCurrency) {
            return Transaction::create([
                'wallet_id'   => $wallet->id,
                'user_id'     => $user->id,
                'type'        => 'topup',
                'status'      => 'pending',
                'amount_cents' => $amountCents,
                'currency'    => $currency,
                'charged_cents'    => $charge,
                'charged_currency' => $chargeCurrency,
            ]);
        });

        try {
            $session = $this->gateway->createCheckoutSession(
                amountCents: $charge,
                currency: $chargeCurrency,
                successUrl: route('payments.return'),
                cancelUrl:  route('payments.return', ['status' => 'cancel']),
                metadata: ['transaction_id' => $tx->id, 'user_id' => $user->id],
            );
        } catch (GatewayException $e) {
            $tx->update(['status' => 'failed', 'failure_reason' => 'checkout_not_created']);
            throw $e;
        }

        $tx->update([
            'gateway'           => $this->gateway->name(),
            'gateway_reference' => $session->reference,
        ]);

        return ['transaction' => $tx, 'session' => $session];
    }

    /**
     * Check a top-up with the provider and credit the wallet only if the
     * provider confirms it, for the full amount and in the right currency.
     * Safe to call any number of times, from the app, callback or webhook.
     */
    public function settleTopup(string $gatewayReference): Transaction
    {
        $tx = Transaction::where('gateway_reference', $gatewayReference)->where('type', 'topup')->firstOrFail();
        // Already settled, or started with another gateway (e.g. a simulated
        // payment after going live): nothing to ask this one about.
        if (in_array($tx->status, ['succeeded', 'refunded'], true) || $tx->gateway !== $this->gateway->name()) {
            return $tx;
        }

        $payment = $this->gateway->verify($gatewayReference);
        if ($payment->status === VerifiedPayment::PENDING) {
            return $tx;
        }

        $reason = 'payment_failed';
        if ($payment->status === VerifiedPayment::SUCCEEDED) {
            // Older top-ups were always charged in the wallet's own currency.
            if ($payment->amountCents >= ($tx->charged_cents ?? $tx->amount_cents)
                && $payment->currency === ($tx->charged_currency ?? $tx->currency)) {
                return $this->completeTopup($gatewayReference, $payment->details);
            }
            $reason = 'amount_mismatch';
            Log::critical('Top-up paid with the wrong amount or currency; not credited', [
                'transaction_id' => $tx->id, 'paid_cents' => $payment->amountCents, 'currency' => $payment->currency,
            ]);
        }

        // Only if nothing else completed it in the meantime.
        Transaction::whereKey($tx->id)->where('status', 'pending')
            ->update(['status' => 'failed', 'failure_reason' => $reason]);

        return $tx->fresh();
    }

    /**
     * Webhook landing: the user paid. Flip the pending transaction
     * to `succeeded`, credit the wallet, and bump the version (so
     * any concurrent debits retry).
     */
    public function completeTopup(string $gatewayReference, array $metadata = []): Transaction
    {
        return DB::transaction(function () use ($gatewayReference, $metadata) {
            $tx = Transaction::where('gateway_reference', $gatewayReference)
                ->lockForUpdate()
                ->firstOrFail();
            if (in_array($tx->status, ['succeeded', 'refunded'], true)) {
                return $tx; // idempotent
            }
            $tx->update([
                'status'        => 'succeeded',
                'failure_reason' => null,
                'processed_at'  => now(),
                'gateway_payload' => $metadata,
            ]);
            // Optimistic wallet credit. If the row version changed
            // between read and write we retry up to 3 times.
            for ($i = 0; $i < 3; $i++) {
                $wallet = Wallet::where('id', $tx->wallet_id)->lockForUpdate()->first();
                $newVersion = $wallet->version + 1;
                $updated = Wallet::where('id', $wallet->id)
                    ->where('version', $wallet->version)
                    ->update([
                        'balance_cents'         => $wallet->balance_cents + $tx->amount_cents,
                        'lifetime_topup_cents'  => $wallet->lifetime_topup_cents + $tx->amount_cents,
                        'version'               => $newVersion,
                    ]);
                if ($updated) break;
            }
            return $tx;
        });
    }

    /**
     * Spend from the user's wallet (e.g. to pay a pro). Returns
     * the resulting transaction or throws if balance is insufficient.
     */
    public function debit(User $user, int $amountCents, string $currency, string $type, $reference = null): Transaction
    {
        return DB::transaction(function () use ($user, $amountCents, $currency, $type, $reference) {
            $this->walletFor($user, $currency);
            $wallet = Wallet::where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            if ($wallet->currency !== $currency) {
                throw new \DomainException('Wallet currency does not match this charge');
            }
            if ($wallet->balance_cents < $amountCents) {
                throw new \DomainException('Insufficient wallet balance');
            }
            $tx = Transaction::create([
                'wallet_id'   => $wallet->id,
                'user_id'     => $user->id,
                'type'        => $type,
                'status'      => 'succeeded',
                'amount_cents' => $amountCents,
                'currency'    => $currency,
                'processed_at' => now(),
                'reference_type' => $reference ? get_class($reference) : null,
                'reference_id'   => $reference?->getKey(),
            ]);
            Wallet::where('id', $wallet->id)
                ->where('version', $wallet->version)
                ->update([
                    'balance_cents'        => $wallet->balance_cents - $amountCents,
                    'lifetime_spent_cents' => $wallet->lifetime_spent_cents + $amountCents,
                    'version'              => $wallet->version + 1,
                ]);
            return $tx;
        });
    }

    /**
     * Put money back into a wallet without touching the gateway — used for
     * cancellation refunds of wallet-paid sessions and seats. The money
     * never left the platform, so this is a pure ledger entry.
     */
    public function credit(User $user, int $amountCents, string $currency, string $type = 'refund', $reference = null, ?string $reason = null): Transaction
    {
        return DB::transaction(function () use ($user, $amountCents, $currency, $type, $reference, $reason) {
            $this->walletFor($user, $currency);
            $wallet = Wallet::where('user_id', $user->id)->lockForUpdate()->firstOrFail();
            $tx = Transaction::create([
                'wallet_id'    => $wallet->id,
                'user_id'      => $user->id,
                'type'         => $type,
                'status'       => 'succeeded',
                'amount_cents' => $amountCents,
                'currency'     => $currency,
                'processed_at' => now(),
                'reference_type' => $reference ? get_class($reference) : null,
                'reference_id'   => $reference?->getKey(),
                'failure_reason' => $reason,
            ]);
            $wallet->update([
                'balance_cents' => $wallet->balance_cents + $amountCents,
                'version'       => $wallet->version + 1,
            ]);

            return $tx;
        });
    }

    /**
     * Refund a previously-succeeded transaction. Creates a NEW
     * transaction (positive amount) and credits the wallet. Calls
     * the gateway for the actual money movement; if the gateway
     * call fails the local credit is rolled back.
     */
    public function refund(Transaction $original, string $reason = 'admin_refund'): Transaction
    {
        return DB::transaction(function () use ($original, $reason) {
            $ref = $this->gateway->refund(
                gatewayReference: $original->gateway_reference ?? $original->id,
                amountCents: $original->charged_cents ?? $original->amount_cents,
            );
            $tx = Transaction::create([
                'wallet_id'   => $original->wallet_id,
                'user_id'     => $original->user_id,
                'type'        => 'refund',
                'status'      => 'succeeded',
                'amount_cents' => $original->amount_cents,
                'currency'    => $original->currency,
                'gateway'     => $original->gateway,
                'gateway_reference' => $ref,
                'reference_type' => Transaction::class,
                'reference_id'   => $original->id,
                'processed_at' => now(),
                'failure_reason' => $reason,
            ]);
            $wallet = Wallet::where('id', $original->wallet_id)->lockForUpdate()->first();
            Wallet::where('id', $wallet->id)
                ->where('version', $wallet->version)
                ->update([
                    'balance_cents' => $wallet->balance_cents + $original->amount_cents,
                    'version'       => $wallet->version + 1,
                ]);
            $original->update(['status' => 'refunded']);
            return $tx;
        });
    }
}