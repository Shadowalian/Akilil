<?php

namespace App\Filament\Support;

use Filament\Notifications\Notification;

class Money
{
    public static function format(int|string|null $cents, ?string $currency = null): string
    {
        $cents = (int) $cents;
        $sign = $cents < 0 ? '−' : '';

        return $sign.number_format(abs($cents) / 100, 2).' '.($currency ?: config('akilil.currency'));
    }

    /** Run an admin operation and turn its rule failures into a toast. */
    public static function attempt(callable $operation, string $success): void
    {
        try {
            $operation();
            Notification::make()->title($success)->success()->send();
        } catch (\DomainException|\App\Services\Payments\GatewayException $e) {
            Notification::make()->title('Not done')->body($e->getMessage())->danger()->send();
        }
    }
}
