<?php

namespace App\Providers;

use App\Models\ApiToken;
use App\Models\JournalEntry;
use App\Models\Message;
use App\Models\Vent;
use App\Observers\JournalEntryObserver;
use App\Observers\MessageObserver;
use App\Observers\VentObserver;
use Filament\Facades\Filament;
use Illuminate\Auth\Notifications\ResetPassword;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\Facades\URL;
use Illuminate\Support\ServiceProvider;
use Laravel\Sanctum\Sanctum;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        //
    }

    public function boot(): void
    {
        \Illuminate\Http\Resources\Json\JsonResource::withoutWrapping();

        \Illuminate\Support\Facades\Mail::extend('brevo', fn () => new \App\Services\Mail\BrevoTransport((string) config('services.brevo.key')));

        // A word where a number belongs is "not found", not a server error.
        \Illuminate\Support\Facades\Route::pattern('id', '[0-9]+');

        // Fees, age limits and switches the admin team changed at runtime.
        \App\Models\PlatformSetting::applyToConfig();

        // Only force https when APP_URL is already https (TLS proxy / domain).
        // An HTTP-only IP deploy must not redirect /admin to a dead https:// URL.
        if ($this->app->environment('production')
            && str_starts_with((string) config('app.url'), 'https://')) {
            URL::forceScheme('https');
        }

        // Only staff get emailed links (the apps use 6-digit codes), and the
        // page they open is the admin panel's.
        ResetPassword::createUrlUsing(
            fn ($user, string $token) => Filament::getPanel('admin')->getResetPasswordUrl($token, $user)
        );
        ResetPassword::toMailUsing(fn ($user, string $token) => (new \App\Notifications\Messages\AkililMail($user))
            ->subject('Choose your Akilil admin password')
            ->title('Choose your admin password')
            ->line('Use this button to choose the password for your Akilil admin account.')
            ->action('Choose my password', Filament::getPanel('admin')->getResetPasswordUrl($token, $user))
            ->note('The button works for '.config('auth.passwords.'.config('auth.defaults.passwords').'.expire').' minutes.')
            ->aside("Didn't ask for this?", 'You can ignore this email. Your password has not changed.'));

        // Slows password guessing against one account without locking out a
        // whole office that shares an IP.
        RateLimiter::for('login', function (Request $request) {
            $email = mb_strtolower((string) $request->input('email'));
            return Limit::perMinute(5)->by($email.'|'.$request->ip());
        });

        // A generous ceiling per person, so one broken or hostile app cannot
        // slow Akilil down for everybody else. Guests share an address on
        // many mobile networks, so theirs is much higher.
        RateLimiter::for('api', fn (Request $request) => $request->user('sanctum')
            ? Limit::perMinute(300)->by('user:'.$request->user('sanctum')->id)
            : Limit::perMinute(3000)->by('ip:'.$request->ip()));

        Sanctum::usePersonalAccessTokenModel(ApiToken::class);

        // Crisis-detection pipeline observers (Task 5).
        JournalEntry::observe(JournalEntryObserver::class);
        Vent::observe(VentObserver::class);
        Message::observe(MessageObserver::class);
    }
}
