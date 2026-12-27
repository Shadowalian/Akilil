<?php

namespace App\Notifications\Channels;

use App\Models\Device;
use App\Models\User;
use App\Services\Push\FcmClient;
use App\Services\Push\PushFailed;
use Illuminate\Notifications\Notification;
use Illuminate\Support\Facades\App;
use Illuminate\Support\Facades\Log;

/**
 * Sends a notification to the person's phones through Firebase (which also
 * delivers to iPhones). Does nothing until Firebase is configured.
 *
 * Push text can show on a locked screen that other people see, so toPush()
 * must never carry message text or the kind of care. The one name allowed is
 * the client's, to the professional they booked (the owner asked for it); it
 * is sent as private, so phones set to hide private notices keep it hidden.
 */
class PushChannel
{
    public function __construct(private readonly FcmClient $fcm) {}

    public function send(object $notifiable, Notification $notification): void
    {
        if (! $notifiable instanceof User || ! $this->fcm->isConfigured() || ! method_exists($notification, 'toPush')) {
            return;
        }

        $sent = 0;
        $failure = null;
        foreach ($notifiable->devices()->where('is_active', true)->get() as $device) {
            /** @var Device $device */
            $push = $this->inLanguage($device->locale, fn () => $notification->toPush($notifiable));
            try {
                if ($this->fcm->send($device->push_token, $push['title'], $push['body'], $push['data'] ?? [])) {
                    $sent++;
                } else {
                    // App removed or the token was replaced: stop using it.
                    $device->update(['is_active' => false]);
                }
            } catch (PushFailed $e) {
                $failure = $e;
                Log::warning('Push not delivered', ['device_id' => $device->id, 'reason' => $e->getMessage()]);
            }
        }

        // Retry only when no phone got it, so nobody is notified twice.
        if ($failure && $sent === 0) {
            throw $failure;
        }
    }

    /** @param callable(): array{title:string, body:string, data?:array<string, mixed>} $make */
    private function inLanguage(?string $locale, callable $make): array
    {
        $before = App::getLocale();
        App::setLocale($locale === 'am' ? 'am' : 'en');
        try {
            return $make();
        } finally {
            App::setLocale($before);
        }
    }
}
