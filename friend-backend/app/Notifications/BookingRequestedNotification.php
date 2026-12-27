<?php

namespace App\Notifications;

use App\Models\Appointment;
use App\Notifications\Channels\PushChannel;
use App\Support\SessionTime;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/** To the professional: a free session waits for their yes or no. */
class BookingRequestedNotification extends AkililNotification
{
    public function __construct(public Appointment $appointment) {}

    public function via($notifiable): array
    {
        return ['database', 'mail', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'           => 'booking_requested',
            'appointment_id' => $this->appointment->id,
            'scheduled_at'   => $this->appointment->scheduled_at?->toIso8601String(),
            'client'         => $this->appointment->client?->name,
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject('A free session is waiting for your answer')
            ->title(($this->appointment->client?->name ?? 'Someone').' wants to '.($this->walkIn() ? 'talk now' : 'book with you'))
            ->scene('dawn')
            ->line($this->walkIn() ? 'They are waiting for you in the app.' : 'They asked for a free session with you.')
            ->at($this->walkIn() ? 'Now' : SessionTime::for($this->appointment, $notifiable))
            ->action('Accept or decline', AkililMail::site('/pro/#/sessions'))
            ->note('It only goes ahead if you accept.');
    }

    public function toPush($notifiable): array
    {
        $name = $this->appointment->client?->name ?? __('A client');

        return [
            'title' => $this->walkIn()
                ? __(':name wants to talk now', ['name' => $name])
                : __(':name wants to book with you', ['name' => $name]),
            'body'  => $this->walkIn()
                ? __('Open Akilil to accept or decline.')
                : SessionTime::short($this->appointment, $this->appointment->professional_timezone).'. '.__('Open Akilil to accept or decline.'),
            'data'  => ['type' => 'booking_requested', 'appointment_id' => $this->appointment->id],
        ];
    }

    /** "Talk now": there is no booked time. */
    private function walkIn(): bool
    {
        return $this->appointment->kind === 'listening_request';
    }
}
