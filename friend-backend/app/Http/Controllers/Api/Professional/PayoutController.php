<?php

namespace App\Http\Controllers\Api\Professional;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\Professional\StorePayoutRequest;
use App\Http\Resources\PayoutResource;
use App\Models\Payout;
use App\Models\PayoutAccount;
use App\Models\User;
use App\Notifications\AdminMessageNotification;
use App\Services\EarningsService;
use App\Services\WithdrawalService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class PayoutController extends Controller
{
    /**
     * GET /api/professional/payouts
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        abort_unless($user->role === 'professional', 403, 'Only professionals can view payouts.');

        $page = Payout::where('professional_user_id', $user->id)
            ->orderByDesc('scheduled_for')
            ->orderByDesc('id')
            ->paginate((int) $request->query('per_page', 20));

        return response()->json([
            'data' => PayoutResource::collection($page->items())->resolve($request),
            'meta' => [
                'current_page' => $page->currentPage(),
                'last_page'    => $page->lastPage(),
                'per_page'     => $page->perPage(),
                'total'        => $page->total(),
            ],
        ]);
    }

    /**
     * POST /api/professional/payouts — withdraw now, to the saved account.
     */
    public function store(StorePayoutRequest $request, WithdrawalService $withdrawals, EarningsService $earnings): JsonResponse
    {
        $user = $this->professional($request);
        $amount = (int) $request->input('amount_cents');
        $available = $earnings->availableCents($user);
        if ($amount > $available) {
            return response()->json([
                'message'         => 'That is more than your available balance.',
                'code'            => 'insufficient_earnings',
                'available_cents' => $available,
            ], 422);
        }
        if (! PayoutAccount::where('user_id', $user->id)->exists()) {
            return response()->json(['message' => 'Add where to send your money first.', 'code' => 'no_payout_account'], 422);
        }

        try {
            $payout = $withdrawals->withdraw($user, $amount, $this->currency($user));
        } catch (\DomainException $e) {
            return response()->json(['message' => $e->getMessage(), 'code' => 'insufficient_earnings'], 422);
        }

        return (new PayoutResource($payout))->response()->setStatusCode(201);
    }

    /** GET /api/professional/payout-account — the saved account, and where money can go. */
    public function account(Request $request, WithdrawalService $withdrawals): JsonResponse
    {
        $user = $this->professional($request);

        return response()->json([
            'account' => $this->present(PayoutAccount::where('user_id', $user->id)->first()),
            'banks'   => $withdrawals->banks($this->currency($user)),
        ]);
    }

    /**
     * PUT /api/professional/payout-account — asks for the password, so an
     * unlocked phone is not enough to redirect someone's income.
     */
    public function saveAccount(Request $request, WithdrawalService $withdrawals): JsonResponse
    {
        $user = $this->professional($request);
        $banks = collect($withdrawals->banks($this->currency($user)))->keyBy('slug');
        $data = $request->validate([
            'bank_slug'      => ['required', 'string', Rule::in($banks->keys()->all())],
            'account_name'   => ['required', 'string', 'min:3', 'max:120'],
            'account_number' => ['required', 'string', 'max:40'],
            'password'       => ['required', 'current_password'],
        ]);
        $bank = $banks[$data['bank_slug']];
        $number = preg_replace('/\D/', '', $data['account_number']);
        if ($bank['type'] === 'mobile_money') {
            // 0911…, 911… and +251 911… are all the same phone.
            $number = preg_match('/^(?:251|0)?([79]\d{8})$/', $number, $m) ? '251'.$m[1] : null;
        } elseif (strlen($number) < 6 || strlen($number) > 20) {
            $number = null;
        }
        if ($number === null) {
            throw ValidationException::withMessages(['account_number' => $bank['type'] === 'mobile_money'
                ? 'Enter a valid phone number, like 0911 234 567.' : 'Enter a valid account number.']);
        }

        $account = PayoutAccount::updateOrCreate(['user_id' => $user->id], [
            'bank_slug' => $bank['slug'], 'bank_name' => $bank['name'],
            'account_name' => trim($data['account_name']), 'account_number' => $number,
        ]);
        $user->notify(new AdminMessageNotification(
            'Your withdrawal account was changed',
            "Your earnings will now go to {$account->bank_name} {$account->masked()}. If this was not you, change your password and contact support.",
        ));

        return response()->json(['account' => $this->present($account)]);
    }

    private function professional(Request $request): User
    {
        abort_unless($request->user()->role === 'professional', 403, 'Only professionals can request payouts.');

        return $request->user();
    }

    private function currency(User $user): string
    {
        return $user->professionalProfile?->currency ?: config('akilil.currency');
    }

    private function present(?PayoutAccount $account): ?array
    {
        return $account ? [
            'bank_slug' => $account->bank_slug, 'bank_name' => $account->bank_name,
            'account_name' => $account->account_name, 'account_number' => $account->masked(),
        ] : null;
    }
}
