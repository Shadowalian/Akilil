<?php

namespace App\Notifications;

use App\Models\Appointment;
use App\Notifications\Channels\PushChannel;
use App\Support\SessionTime;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/** A session is off: a free request was declined, or the other side cancelled. */
class BookingCancelledNotification extends AkililNotification
{
    public function __construct(public Appointment $appointment, public bool $declined = false) {}

    public function via($notifiable): array
    {
        return ['database', 'mail', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'           => $this->type(),
            'appointment_id' => $this->appointment->id,
            'scheduled_at'   => $this->appointment->scheduled_at?->toIso8601String(),
            'professional'   => $this->appointment->professional?->name,
            'client'         => $this->appointment->client?->name,
            'refunded_cents' => $this->refundFor($notifiable),
            'currency'       => $this->appointment->currency,
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        $isClient = $this->isClient($notifiable);
        $other = $isClient ? $this->appointment->professional?->name : $this->appointment->client?->name;
        $when = SessionTime::for($this->appointment, $notifiable);

        if ($this->declined) {
            return (new AkililMail($notifiable))
                ->subject('Your session request was declined')
                ->title("Let's find another time")
                ->scene('dusk')
                ->line("{$other} cannot take the free session you asked for on {$when}.")
                ->line('You can pick another time or another professional.')
                ->action('Find another session', AkililMail::site('/#/'));
        }

        $mail = (new AkililMail($notifiable))
            ->subject('Your Akilil session was cancelled')
            ->title('Your session was cancelled')
            ->scene('dusk')
            ->line("Your session with {$other} on {$when} was cancelled.")
            ->action(
                $isClient ? 'Book another session' : 'See my sessions',
                AkililMail::site($isClient ? '/#/' : '/pro/#/sessions'),
            );
        $refund = $this->refundFor($notifiable);

        return $refund > 0
            ? $mail->card('Back in your Akilil wallet', number_format($refund / 100, 2)." {$this->appointment->currency}")
            : $mail;
    }

    public function toPush($notifiable): array
    {
        return [
            'title' => $this->declined ? __('Your session request was declined') : __('A session was cancelled'),
            'body'  => $this->refundFor($notifiable) > 0
                ? __('Your money is back in your wallet.')
                : __('Open Akilil for the details.'),
            'data'  => ['type' => $this->type(), 'appointment_id' => $this->appointment->id],
        ];
    }

    private function type(): string
    {
        return $this->declined ? 'booking_declined' : 'booking_cancelled';
    }

    private function isClient($notifiable): bool
    {
        return (int) $notifiable->id === (int) $this->appointment->user_id;
    }

    private function refundFor($notifiable): int
    {
        return $this->isClient($notifiable) ? (int) $this->appointment->refunded_cents : 0;
    }
}
