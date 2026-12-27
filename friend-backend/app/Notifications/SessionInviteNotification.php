<?php

namespace App\Notifications;

use App\Models\Appointment;
use App\Models\AppointmentParticipant;
use App\Support\SessionTime;
use Illuminate\Contracts\Queue\ShouldBeEncrypted;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/**
 * Emailed to the partner / family member named on a couples or family
 * booking. They accept with the code from inside the Akilil app.
 */
class SessionInviteNotification extends AkililNotification implements ShouldBeEncrypted
{
    public function __construct(
        public Appointment $appointment,
        public AppointmentParticipant $participant,
        public string $invitedBy,
    ) {}

    public function via($notifiable): array
    {
        return ['mail'];
    }

    public function toMail($notifiable): MailMessage
    {
        $kind = $this->appointment->care_format === 'couples' ? 'couples session' : 'family session';

        return (new AkililMail($this->participant))
            ->subject("{$this->invitedBy} invited you to an Akilil {$kind}")
            ->title("You're invited to a {$kind}")
            ->scene('dusk')
            ->line("{$this->invitedBy} booked a {$kind} on Akilil and would like you to join.")
            ->line('Open Akilil and sign in, or create an account with this email address. The invitation will be waiting under Sessions.')
            ->at(SessionTime::for($this->appointment))
            ->action('Open Akilil', AkililMail::site('/#/appointments'))
            ->code('If you are asked for an invitation code', $this->participant->invite_token)
            ->note('You join from your own device. There is nothing for you to pay.');
    }
}
