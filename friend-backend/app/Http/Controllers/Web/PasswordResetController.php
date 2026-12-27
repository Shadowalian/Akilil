<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Services\PasswordResets;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Validator;
use Illuminate\Validation\Rules\Password;

/**
 * Where the button in the reset email lands. Works on any phone, with or
 * without the app. Needs no cookies: the link itself is the proof.
 */
class PasswordResetController extends Controller
{
    public function __construct(private readonly PasswordResets $resets, Request $request)
    {
        app()->setLocale($request->input('lang') === 'am' ? 'am' : 'en');
    }

    public function show(Request $request): Response
    {
        $user = $this->resets->userForLink($request->string('t')->toString());

        return $this->page($user ? 'form' : 'expired', ['email' => $user?->email]);
    }

    public function save(Request $request): Response
    {
        $user = $this->resets->userForLink($request->string('t')->toString());
        if (! $user) {
            return $this->page('expired', status: 422);
        }

        $rules = ['password' => ['required', 'string', Password::min(8)->mixedCase()->numbers()]];
        if (Validator::make($request->only('password'), $rules)->fails()) {
            return $this->page('form', ['email' => $user->email, 'error' => true], 422);
        }

        $this->resets->finish($user, $request->string('password')->toString());

        return $this->page('done', ['signIn' => $user->isProfessional() ? '/pro/' : '/']);
    }

    /** The link ran out: email a fresh one from here. */
    public function again(Request $request): Response
    {
        if (Validator::make($request->only('email'), ['email' => ['required', 'email:rfc']])->fails()) {
            return $this->page('expired', ['error' => true], 422);
        }
        $this->resets->send($request->string('email')->toString());

        return $this->page('sent');
    }

    private function page(string $step, array $data = [], int $status = 200): Response
    {
        return response()
            ->view('auth.reset-password', ['step' => $step, 'email' => null, 'error' => false, 'signIn' => '/', ...$data], $status)
            ->withHeaders(['Cache-Control' => 'no-store', 'Referrer-Policy' => 'no-referrer', 'X-Frame-Options' => 'DENY']);
    }
}
