<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Payments\FakeGateway;
use App\Services\Payments\PaymentGateway;
use App\Services\Payments\VerifiedPayment;
use App\Services\WalletService;
use Illuminate\Contracts\View\View;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;

/** The simulated checkout (test mode only) and the "you can go back" page. */
class PaymentPageController extends Controller
{
    public function __construct(
        private readonly PaymentGateway $gateway,
        private readonly WalletService $wallets,
    ) {}

    /** GET /api/payments/return — the app closes its browser view here. */
    public function done(): View
    {
        return view('payments.return');
    }

    /** GET /api/payments/simulate/{reference} */
    public function show(string $reference): View
    {
        return view('payments.simulate', ['reference' => $reference, 'payment' => $this->payment($reference)]);
    }

    /** POST /api/payments/simulate/{reference} */
    public function submit(Request $request, string $reference): RedirectResponse
    {
        $this->payment($reference);
        $pay = $request->input('outcome') === 'pay';
        $this->gateway->settle($reference, $pay ? VerifiedPayment::SUCCEEDED : VerifiedPayment::FAILED);
        $this->wallets->settleTopup($reference);

        return redirect()->route('payments.return');
    }

    private function payment(string $reference): array
    {
        abort_unless($this->gateway instanceof FakeGateway, 404);
        $payment = $this->gateway->find($reference);
        abort_unless($payment !== null, 404);

        return $payment;
    }
}
