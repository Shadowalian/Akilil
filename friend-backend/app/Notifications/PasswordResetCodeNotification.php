<?php

namespace App\Notifications;

use App\Services\PasswordResets;
use Illuminate\Contracts\Queue\ShouldBeEncrypted;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/** A button that finishes the reset on the web, and a short code to type into the app. */
class PasswordResetCodeNotification extends AkililNotification implements ShouldBeEncrypted
{
    public function __construct(public string $code, public string $url) {}

    public function via($notifiable): array
    {
        return ['mail'];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject(__('Reset your Akilil password'))
            ->title(__("Let's get you back in"))
            ->scene('dusk')
            ->line(__('Tap the button to choose a new password. It takes less than a minute.'))
            ->action(__('Choose a new password'), $this->url)
            ->code(__('Or type this code in the app'), $this->code)
            ->note(__('The button and the code work once, for :minutes minutes.', ['minutes' => PasswordResets::TTL_MINUTES]))
            ->aside(__("Didn't ask for this?"), __('You can ignore this email. Your password has not changed.'));
    }
}
