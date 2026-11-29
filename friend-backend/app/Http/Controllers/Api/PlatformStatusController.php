<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;

/**
 * GET /api/platform-status — public. What the apps need to know before
 * sign-in: whether sign-ups are open and any notice the team has posted.
 */
class PlatformStatusController extends Controller
{
    public function __invoke(): JsonResponse
    {
        $notice = config('akilil.notice.enabled') ? trim((string) config('akilil.notice.text')) : '';

        return response()->json([
            'registrations_open'        => (bool) config('akilil.registrations_open'),
            'professional_signups_open' => (bool) config('akilil.professional_signups_open'),
            'notice'                    => $notice !== '' ? $notice : null,
            'currency'                  => config('akilil.currency'),
            'max_session_cents'         => (int) config('akilil.pricing.max_session_cents'),
            'max_group_seat_cents'      => (int) config('akilil.pricing.max_group_seat_cents'),
        ]);
    }
}
