<?php

namespace App\Services;

use App\Models\User;
use App\Notifications\PasswordResetCodeNotification;
use Illuminate\Auth\Events\PasswordReset;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

/**
 * One email, two ways to finish: a 6-digit code to type into the app, and a
 * button that opens a web page. Using either one, or asking again, ends both.
 */
class PasswordResets
{
    public const TTL_MINUTES = 15;

    private const MAX_ATTEMPTS = 5;

    /** Emails the person if they have an account. Says nothing either way. */
    public function send(string $email): void
    {
        $email = strtolower($email);
        if (! $user = User::where('email', $email)->first()) {
            return;
        }

        $code = (string) random_int(100000, 999999);
        $link = Str::random(48);
        $until = now()->addMinutes(self::TTL_MINUTES);
        Cache::put($this->key($email), ['hash' => Hash::make($code), 'link' => hash('sha256', $link), 'attempts' => 0], $until);
        Cache::put($this->linkKey($link), $email, $until);

        $locale = app()->getLocale();
        $url = rtrim(config('app.url'), '/').'/reset-password?'.http_build_query(['t' => $link, 'lang' => $locale]);
        $user->notify((new PasswordResetCodeNotification($code, $url))->locale($locale));
    }

    /** Whose code this is, or null. Counts wrong tries. */
    public function userForCode(string $email, string $code): ?User
    {
        $email = strtolower($email);
        $entry = Cache::get($this->key($email));
        $user = User::where('email', $email)->first();

        if (! $entry || ! $user) {
            return null;
        }
        if ($entry['attempts'] >= self::MAX_ATTEMPTS) {
            Cache::forget($this->key($email));

            return null;
        }
        if (! Hash::check(preg_replace('/\D/', '', $code), $entry['hash'])) {
            Cache::put($this->key($email), [...$entry, 'attempts' => $entry['attempts'] + 1], now()->addMinutes(self::TTL_MINUTES));

            return null;
        }

        return $user;
    }

    /** Whose link this is, or null. Looking does not use it up: mail scanners open links too. */
    public function userForLink(string $link): ?User
    {
        $email = $link === '' ? null : Cache::get($this->linkKey($link));
        $entry = $email ? Cache::get($this->key($email)) : null;

        return $entry && hash_equals($entry['link'] ?? '', hash('sha256', $link))
            ? User::where('email', $email)->first()
            : null;
    }

    public function finish(User $user, #[\SensitiveParameter] string $password): void
    {
        Cache::forget($this->key(strtolower($user->email)));
        $user->forceFill([
            'password'       => Hash::make($password),
            'remember_token' => Str::random(60),
        ])->save();
        // Sign out every device: whoever had the old password is out.
        $user->tokens()->delete();
        $user->devices()->delete();
        event(new PasswordReset($user));
    }

    private function key(string $email): string
    {
        return 'pw-reset:'.sha1($email);
    }

    private function linkKey(string $link): string
    {
        return 'pw-reset-link:'.hash('sha256', $link);
    }
}
