<?php

namespace App\Http\Controllers\Api\Webhook;

use App\Http\Controllers\Controller;
use App\Models\Payout;
use App\Models\Transaction;
use App\Services\Payments\GatewayException;
use App\Services\Payments\PaymentGateway;
use App\Services\WalletService;
use App\Services\WithdrawalService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;

/**
 * POST /api/webhooks/chapa — signed news about payments and payouts. It is
 * only a hint to go and check: money moves on Chapa's own answer.
 */
class ChapaWebhookController extends Controller
{
    public function __construct(
        private readonly PaymentGateway $gateway,
        private readonly WalletService $wallets,
        private readonly WithdrawalService $withdrawals,
    ) {}

    public function handle(Request $request): JsonResponse
    {
        try {
            $reference = $this->gateway->parseWebhook(
                $request->getContent(),
                $request->header('x-chapa-signature'),
            )->reference;
        } catch (GatewayException $e) {
            Log::warning('Chapa webhook rejected', ['error' => $e->getMessage()]);

            return response()->json(['error' => 'invalid signature'], 400);
        }

        // Unknown references (other payments on the same Chapa account) are
        // acknowledged so Chapa does not keep retrying them.
        if ($reference !== '' && Transaction::where('gateway_reference', $reference)->where('type', 'topup')->exists()) {
            $this->wallets->settleTopup($reference);
        } elseif ($reference !== '' && $payout = Payout::where('gateway_payout_id', $reference)->first()) {
            $this->withdrawals->refresh($payout);
        }

        return response()->json(['received' => true]);
    }
}
