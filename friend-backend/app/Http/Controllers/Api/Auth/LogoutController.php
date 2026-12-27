<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class LogoutController extends Controller
{
    /**
     * POST /api/auth/logout
     * Revokes the current access token and, when the app sends its
     * `push_token`, stops notifications on this phone. Use POST /api/auth/logout-all
     * to revoke every device token for the user.
     */
    public function current(Request $request): JsonResponse
    {
        if ($token = $request->input('push_token')) {
            $request->user()->devices()->where('push_token', (string) $token)->delete();
        }
        $request->user()->currentAccessToken()->delete();
        return response()->json(['message' => 'Logged out.']);
    }

    public function everywhere(Request $request): JsonResponse
    {
        $request->user()->devices()->delete();
        $request->user()->tokens()->delete();
        return response()->json(['message' => 'All sessions terminated.']);
    }
}