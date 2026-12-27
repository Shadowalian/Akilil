<?php

namespace App\Providers;

use App\Services\Payments\ChapaGateway;
use App\Services\Payments\FakeGateway;
use App\Services\Payments\PaymentGateway;
use App\Services\Payments\StripeGateway;
use App\Services\Payments\UnconfiguredGateway;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\ServiceProvider;

class PaymentsServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(PaymentGateway::class, function () {
            // Production only runs in test mode when someone says so.
            $mode = config('akilil.payments_mode')
                ?: ($this->app->environment(['local', 'testing']) ? 'test' : 'live');

            return match ($mode) {
                'test'  => $this->testGateway(),
                'live'  => $this->liveGateway(),
                default => $this->refuse("Unknown PAYMENTS_MODE '{$mode}'"),
            };
        });
    }

    /**
     * Never touches real money: a live key is ignored here. Simulated by
     * default, so every test payment succeeds; Chapa's own test pages only
     * when asked for.
     */
    private function testGateway(): PaymentGateway
    {
        $key = (string) config('services.chapa.secret');
        if (ChapaGateway::isTestKey($key) && config('akilil.chapa_test_pages')) {
            return new ChapaGateway($key, (string) config('services.chapa.webhook_secret'));
        }

        return new FakeGateway();
    }

    /** Never simulates: a test key or missing keys fail closed. */
    private function liveGateway(): PaymentGateway
    {
        $key = (string) config('services.chapa.secret');
        if ($key !== '') {
            return ChapaGateway::isLiveKey($key)
                ? new ChapaGateway($key, (string) config('services.chapa.webhook_secret'))
                : $this->refuse('PAYMENTS_MODE is live but CHAPA_SECRET_KEY is not a CHAPA_LIVE_ key');
        }

        $secret = (string) config('services.stripe.secret');
        $webhook = (string) config('services.stripe.webhook_secret');

        return $secret !== '' && $webhook !== ''
            ? new StripeGateway($secret, $webhook)
            : new UnconfiguredGateway();
    }

    private function refuse(string $why): PaymentGateway
    {
        Log::critical("Payments are off: {$why}");

        return new UnconfiguredGateway();
    }
}
