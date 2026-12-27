<?php

namespace App\Notifications;

use App\Models\ProfessionalProfile;
use App\Notifications\Channels\PushChannel;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

class ProfessionalVerifiedNotification extends AkililNotification
{
    public function __construct(public ProfessionalProfile $profile) {}

    public function via($notifiable): array
    {
        return ['database', 'mail', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'         => 'professional_verified',
            'profile_id'   => $this->profile->id,
            'category_id'  => $this->profile->category_id,
        ];
    }

    public function toPush($notifiable): array
    {
        return [
            'title' => __('Your account is approved'),
            'body'  => __('Open Akilil for the details.'),
            'data'  => ['type' => 'professional_verified'],
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject("You're verified on Akilil!")
            ->title("You're verified")
            ->scene('dawn')
            ->line('Your account has been approved and your verified badge is now active.')
            ->line('Next, set your price and the hours you take sessions, so people can book you.')
            ->action('Set my hours', AkililMail::site('/pro/#/availability'));
    }
}