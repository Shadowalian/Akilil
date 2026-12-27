<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\Auth\ForgotPasswordRequest;
use App\Http\Requests\Api\Auth\ResetPasswordRequest;
use App\Services\PasswordResets;
use Illuminate\Http\JsonResponse;
use Illuminate\Validation\ValidationException;

/**
 * Password reset for the mobile apps: a 6-digit code by email, typed into
 * the app. The same email has a button for finishing on the web instead
 * (see Web\PasswordResetController).
 */
class PasswordController extends Controller
{
    public function __construct(private readonly PasswordResets $resets) {}

    /** POST /api/auth/forgot-password  { email } */
    public function sendLink(ForgotPasswordRequest $request): JsonResponse
    {
        $this->resets->send($request->string('email')->toString());

        // Same answer either way, so nobody can probe which emails have accounts.
        return response()->json(['message' => 'If that email has an account, we sent a 6-digit code to it.']);
    }

    /** POST /api/auth/reset-password  { email, token (the code), password, password_confirmation } */
    public function reset(ResetPasswordRequest $request): JsonResponse
    {
        $user = $this->resets->userForCode($request->string('email')->toString(), $request->string('token')->toString())
            ?? throw ValidationException::withMessages(['token' => ['That code is wrong or has expired. Ask for a new one.']]);

        $this->resets->finish($user, $request->string('password')->toString());

        return response()->json(['message' => 'Password changed. Sign in with your new password.']);
    }
}
