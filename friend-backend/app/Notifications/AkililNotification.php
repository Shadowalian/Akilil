<?php

namespace App\Notifications;

use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Notifications\Notification;

/**
 * Base for everything Akilil sends. Always queued: a slow or broken mail
 * server must never fail a booking, a payout or a call for help that has
 * already been saved. Each channel is its own job, so email failing does
 * not stop the in-app notice or the push.
 */
abstract class AkililNotification extends Notification implements ShouldQueue
{
    use Queueable;

    public int $tries = 5;

    /** The thing it was about is gone (deleted account, cancelled record): drop it. */
    public bool $deleteWhenMissingModels = true;

    /** @return array<int, int> seconds between attempts */
    public function backoff(): array
    {
        return [30, 120, 600, 1800];
    }
}
