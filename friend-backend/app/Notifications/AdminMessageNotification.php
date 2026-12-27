<?php

namespace App\Notifications;

use App\Notifications\Channels\PushChannel;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/**
 * Generic admin message notification — used for ad-hoc admin→user
 * comms (verification rejection, suspension notice, etc.) until we
 * build a proper messaging thread between admin and user in a future task.
 */
class AdminMessageNotification extends AkililNotification
{
    public function __construct(public string $subject, public string $body) {}

    public function via($notifiable): array { return ['mail', 'database', PushChannel::class]; }

    public function toArray($notifiable): array
    {
        return ['subject' => $this->subject, 'body' => $this->body];
    }

    public function toPush($notifiable): array
    {
        return [
            'title' => __('Message from Akilil'),
            'body'  => __('Open the app to read it.'),
            'data'  => ['type' => 'admin_message'],
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject($this->subject)
            ->title($this->subject)
            ->scene('day')
            ->line($this->body)
            ->action('Open Akilil', AkililMail::site(($notifiable->role ?? null) === 'professional' ? '/pro/' : '/'));
    }
}