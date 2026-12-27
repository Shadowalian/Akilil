<?php

namespace App\Notifications;

use App\Models\Appointment;
use App\Notifications\Channels\PushChannel;
use App\Support\SessionTime;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

class AppointmentReminderNotification extends AkililNotification
{
    public function __construct(public Appointment $appointment, public string $kind) {}

    public function via($notifiable): array
    {
        // An email minutes before the start arrives too late to help.
        return in_array($this->kind, ['reminder_10m', 'session_started'], true)
            ? ['database', PushChannel::class]
            : ['mail', 'database', PushChannel::class];
    }

    public function toMail($notifiable): MailMessage
    {
        $isHost = (int) $notifiable->id === (int) $this->appointment->professional_user_id;
        $other = $isHost ? $this->appointment->client : $this->appointment->professional;
        $soon = $this->kind === 'reminder_1h';

        return (new AkililMail($notifiable))
            ->subject($soon ? 'Your Akilil session starts soon' : 'Your Akilil session is tomorrow')
            ->title($soon ? 'Your session starts soon' : 'See you tomorrow')
            ->scene($soon ? 'dawn' : 'night')
            ->line('Your session'.($other ? " with {$other->name}" : '').' is coming up.')
            ->at(SessionTime::for($this->appointment, $notifiable))
            ->action('See my session', AkililMail::site($isHost ? '/pro/#/sessions' : '/#/appointments'))
            ->note('The room opens in the app 15 minutes before the start.');
    }

    public function toPush($notifiable): array
    {
        return [
            'title' => match ($this->kind) {
                'session_started' => __('Your session is starting'),
                'reminder_10m' => __('Your session starts in 10 minutes'),
                'reminder_1h' => __('Your session starts soon'),
                default => __('You have a session tomorrow'),
            },
            'body'  => in_array($this->kind, ['reminder_10m', 'session_started'], true)
                ? __('Tap to join the video call.')
                : __('Open Akilil to see the time.'),
            'data'  => ['type' => $this->kind, 'appointment_id' => $this->appointment->id],
        ];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'           => $this->kind,
            'appointment_id' => $this->appointment->id,
            'scheduled_at'   => $this->appointment->scheduled_at?->toIso8601String(),
        ];
    }
}