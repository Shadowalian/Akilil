<?php

namespace App\Notifications;

use App\Models\Appointment;
use App\Notifications\Channels\PushChannel;
use App\Support\SessionTime;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

class BookingConfirmedNotification extends AkililNotification
{
    public function __construct(public Appointment $appointment) {}

    public function via($notifiable): array
    {
        return ['database', 'mail', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'            => 'booking_confirmed',
            'appointment_id'  => $this->appointment->id,
            'scheduled_at'    => $this->appointment->scheduled_at?->toIso8601String(),
            'professional'    => $this->appointment->professional?->name,
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        $mail = (new AkililMail($notifiable))->scene('day')->at(SessionTime::for($this->appointment, $notifiable));

        if ($this->isHost($notifiable)) {
            return $mail
                ->subject('New Akilil session booked with you')
                ->title('You have a new session')
                ->line("{$this->appointment->client?->name} booked a session with you.")
                ->action('See my sessions', AkililMail::site('/pro/#/sessions'))
                ->note('You will also find it under Sessions in Akilil Pro.');
        }

        return $mail
            ->subject('Your Akilil session is confirmed')
            ->title("You're booked")
            ->line("Your session with {$this->appointment->professional?->name} is confirmed.")
            ->action('See my session', AkililMail::site('/#/appointments'))
            ->note('The room opens in the app 15 minutes before the start.');
    }

    public function toPush($notifiable): array
    {
        if ($this->isHost($notifiable)) {
            return [
                'title' => __(':name booked a session with you', ['name' => $this->appointment->client?->name ?? __('A client')]),
                'body'  => SessionTime::short($this->appointment, $this->appointment->professional_timezone),
                'data'  => ['type' => 'booking_confirmed', 'appointment_id' => $this->appointment->id],
            ];
        }

        return [
            'title' => __('Your session is booked'),
            'body'  => __('Open Akilil to see the time.'),
            'data'  => ['type' => 'booking_confirmed', 'appointment_id' => $this->appointment->id],
        ];
    }

    private function isHost($notifiable): bool
    {
        return (int) $notifiable->id === (int) $this->appointment->professional_user_id;
    }
}