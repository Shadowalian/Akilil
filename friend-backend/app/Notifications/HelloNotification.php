<?php

namespace App\Notifications;

use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/** A hello to see that email works and how it looks: php artisan akilil:check --mail=you@example.com */
class HelloNotification extends AkililNotification
{
    public function via($notifiable): array
    {
        return ['mail'];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject('Hello from Akilil')
            ->title('Hello from Akilil')
            ->scene('day')
            ->line('This is a test. If you can read it, email from Akilil works, and this is how it looks.')
            ->action('Open Akilil', AkililMail::site('/'))
            ->aside('Did it land in spam?', 'Mark it as "not spam" so the next ones reach your inbox.');
    }
}
