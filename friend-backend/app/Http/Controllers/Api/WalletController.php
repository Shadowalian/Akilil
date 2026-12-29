<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Transaction;
use App\Services\Payments\FakeGateway;
use App\Services\Payments\PaymentGateway;
use App\Services\Payments\VerifiedPayment;
use App\Services\WalletService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class WalletController extends Controller
{
    public function __construct(
        private readonly WalletService $wallets,
        private readonly PaymentGateway $gateway,
    ) {}

    /** GET /api/me/wallet — current balance + lifetime totals. */
    public function show(Request $request): JsonResponse
    {
        $user = $request->user();
        $wallet = $this->wallets->walletFor($user);
        return response()->json([
            'currency' => $wallet->currency,
            'balance_cents'        => $wallet->balance_cents,
            'pending_cents'        => $wallet->pending_cents,
            'lifetime_topup_cents' => $wallet->lifetime_topup_cents,
            'lifetime_spent_cents' => $wallet->lifetime_spent_cents,
            // Birr cents for one US dollar when Visa and Mastercard from
            // abroad can be used; null hides the choice.
            'card_birr_cents_per_usd' => $this->wallets->cardRate($wallet->currency),
            // The app shows "Test mode" while this is true.
            'test_mode'            => $this->gateway->isTest(),
        ]);
    }

    /** GET /api/me/wallet/transactions — paginated ledger. */
    public function transactions(Request $request): JsonResponse
    {
        $user = $request->user();
        $list = Transaction::where('user_id', $user->id)
            ->orderBy('created_at', 'desc')
            ->limit(50)
            ->get();
        return response()->json(['data' => $list]);
    }

    /**
     * POST /api/wallet/topup — start a top-up.
     * Returns { url, transaction_id }.
     */
    public function topup(Request $request): JsonResponse
    {
        // Minors never pay: their guardian tops up and books.
        \App\Support\AgeGate::requireAdultPayer($request->user());

        $data = $request->validate([
            'amount_cents' => ['required', 'integer', 'min:100', 'max:10000000'],
            'currency'     => ['sometimes', 'string', Rule::in(['USD', 'ETB', 'EUR', 'GBP'])],
            'method'       => ['sometimes', Rule::in(['local', 'international_card'])],
        ]);
        $result = $this->wallets->beginTopup(
            user: $request->user(),
            amountCents: $data['amount_cents'],
            currency: $this->wallets->walletFor($request->user())->currency,
            internationalCard: ($data['method'] ?? 'local') === 'international_card',
        );
        return response()->json([
            'checkout_url'   => $result['session']->url,
            'transaction_id' => $result['transaction']->id,
            'reference'      => $result['session']->reference,
            'return_url'     => route('payments.return'),
            'test_mode'      => $this->gateway->isTest(),
        ], 201);
    }

    /**
     * POST /api/wallet/topup/{reference}/verify — called by the app when the
     * person comes back from the payment page. Asks the provider directly.
     */
    public function verify(Request $request, string $reference): JsonResponse
    {
        Transaction::where('gateway_reference', $reference)
            ->where('user_id', $request->user()->id)
            ->where('type', 'topup')
            ->firstOrFail();
        $tx = $this->wallets->settleTopup($reference);

        return response()->json([
            'status'        => $tx->status,
            'amount_cents'  => $tx->amount_cents,
            'currency'      => $tx->currency,
            'balance_cents' => $this->wallets->walletFor($request->user())->balance_cents,
        ]);
    }

    /**
     * POST /api/wallet/topup/{reference}/confirm — DEV ONLY.
     * When the fake gateway is in use, this is the URL the user
     * gets redirected to. Hitting it simulates a successful
     * checkout.session.completed webhook. Hidden behind
     * `app.debug` so it never appears in production.
     */
    public function fakeConfirm(Request $request, string $reference): JsonResponse
    {
        // Only on a developer machine or in tests, and only while the fake
        // gateway is the one in use. Debug mode alone is not enough.
        if (! app()->environment(['local', 'testing'])
            || ! $this->gateway instanceof FakeGateway) {
            abort(404);
        }
        $this->gateway->settle($reference, VerifiedPayment::SUCCEEDED);
        $tx = $this->wallets->settleTopup($reference);
        return response()->json([
            'status'   => $tx->status,
            'tx_id'    => $tx->id,
        ]);
    }
}