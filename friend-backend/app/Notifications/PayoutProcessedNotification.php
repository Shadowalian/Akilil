<?php

namespace App\Notifications;

use App\Models\Payout;
use App\Notifications\Channels\PushChannel;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

class PayoutProcessedNotification extends AkililNotification
{
    public function __construct(public Payout $payout) {}

    public function via($notifiable): array
    {
        return ['database', 'mail', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'         => 'payout_processed',
            'payout_id'    => $this->payout->id,
            'amount_cents' => $this->payout->amount_cents,
            'currency'     => $this->payout->currency,
        ];
    }

    public function toPush($notifiable): array
    {
        return [
            'title' => __('Your payout was sent'),
            'body'  => __('Open Akilil for the details.'),
            'data'  => ['type' => 'payout_processed'],
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject('Your Akilil payout was sent')
            ->title('Your money is on its way')
            ->scene('day')
            ->line('We sent your payout. Thank you for the care you give.')
            ->card('Payout', number_format($this->payout->amount_cents / 100, 2)." {$this->payout->currency}")
            ->action('See my earnings', AkililMail::site('/pro/#/earnings'));
    }
}