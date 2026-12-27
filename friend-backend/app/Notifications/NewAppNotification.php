<?php

namespace App\Notifications;

use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/** The launch of the new Akilil, to people who already use it. */
class NewAppNotification extends AkililNotification
{
    public function via($notifiable): array
    {
        return ['mail'];
    }

    public function toMail($notifiable): MailMessage
    {
        $pro = ($notifiable->role ?? null) === 'professional';

        $mail = (new AkililMail($notifiable))
            ->subject('Congratulations, the new Akilil is here')
            ->title('Congratulations, the new Akilil is here')
            ->scene('dawn')
            ->line("You are one of the first people to see it. You were with us early, and we're grateful.");

        $pro
            ? $mail->line('You can now set your working hours on one simple page, and accept or decline free session requests yourself.')
            : $mail->line('Booking is simpler, and the new phone app can tell you when a session is booked or about to start.');

        return $mail
            ->action($pro ? 'Open Akilil Pro' : 'Open the new Akilil', AkililMail::site($pro ? '/pro/' : '/'))
            ->note('Sign in with the same email and password as before.')
            ->aside('Have the old app on your phone?', 'The new Android app is a separate install. When you get it, delete the old one and sign in again. Your account stays the same.');
    }
}
