<?php

namespace App\Filament\Pages\Auth;

use App\Models\User;
use App\Services\TwoFactorService;
use DanHarrin\LivewireRateLimiting\Exceptions\TooManyRequestsException;
use Filament\Facades\Filament;
use Filament\Forms;
use Filament\Forms\Form;
use Filament\Http\Responses\Auth\Contracts\LoginResponse;
use Filament\Pages\Auth\Login as BaseLogin;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

/**
 * Staff sign-in. Anyone who has two-step sign-in on must also give the
 * 6-digit code from their authenticator app (or a recovery code) before
 * the session starts. A password alone never opens the panel for them.
 */
class Login extends BaseLogin
{
    protected function getForms(): array
    {
        return [
            'form' => $this->form(
                $this->makeForm()
                    ->schema([
                        $this->getEmailFormComponent(),
                        $this->getPasswordFormComponent(),
                        Forms\Components\TextInput::make('code')
                            ->label('Authenticator code')
                            ->placeholder('6-digit code or a recovery code')
                            ->autocomplete('one-time-code')
                            ->extraInputAttributes(['inputmode' => 'text', 'spellcheck' => 'false'])
                            ->helperText('From your authenticator app. Leave empty only if you have not set up two-step sign-in yet.')
                            ->maxLength(32),
                        $this->getRememberFormComponent(),
                    ])
                    ->statePath('data'),
            ),
        ];
    }

    public function authenticate(): ?LoginResponse
    {
        try {
            $this->rateLimit(5);
        } catch (TooManyRequestsException $exception) {
            $this->getRateLimitedNotification($exception)?->send();

            return null;
        }

        $data = $this->form->getState();
        $credentials = $this->getCredentialsFromFormData($data);

        $provider = Filament::auth()->getProvider();
        /** @var User|null $user */
        $user = $provider->retrieveByCredentials($credentials);
        if (! $user || ! $provider->validateCredentials($user, $credentials)) {
            $this->throwFailureValidationException();
        }
        if (! $user->canAccessPanel(Filament::getCurrentPanel())) {
            $this->throwFailureValidationException();
        }

        // Skip authenticator unless ADMIN_REQUIRE_2FA is on and the account has TOTP.
        $require2fa = (bool) config('akilil.admin.require_2fa');
        if ($require2fa && $user->totp_enabled) {
            $this->verifySecondFactor($user, (string) ($data['code'] ?? ''));
        }

        Filament::auth()->login($user, $data['remember'] ?? false);
        session()->regenerate();

        return app(LoginResponse::class);
    }

    private function verifySecondFactor(User $user, string $input): void
    {
        $code = strtoupper(preg_replace('/\s+/', '', $input));
        if ($code === '') {
            throw ValidationException::withMessages(['data.code' => 'Enter the code from your authenticator app.']);
        }

        try {
            if (ctype_digit($code) && app(TwoFactorService::class)->verifyCode((string) $user->totp_secret, $code)) {
                return;
            }
        } catch (\InvalidArgumentException) {
            // A damaged secret: fall through to recovery codes, then refuse.
        }

        foreach ((array) $user->totp_recovery_codes as $i => $hash) {
            if (is_string($hash) && Hash::check($code, $hash)) {
                $codes = (array) $user->totp_recovery_codes;
                unset($codes[$i]);   // each recovery code works once
                $user->forceFill(['totp_recovery_codes' => array_values($codes)])->save();

                return;
            }
        }

        throw ValidationException::withMessages(['data.code' => 'That code is not right. Codes change every 30 seconds.']);
    }
}
