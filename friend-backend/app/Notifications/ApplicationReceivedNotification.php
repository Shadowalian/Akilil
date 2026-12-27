<?php

namespace App\Notifications;

use App\Models\ProfessionalProfile;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

/** To the team: someone applied. Carries no personal details; those stay in the panel. */
class ApplicationReceivedNotification extends AkililNotification
{
    public function __construct(public ProfessionalProfile $profile) {}

    public function via($notifiable): array
    {
        return ['mail', 'database'];
    }

    public function toArray($notifiable): array
    {
        return ['type' => 'professional_application', 'profile_id' => $this->profile->id];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject('A new professional is waiting for your decision')
            ->title('Someone applied to be a professional')
            ->scene('dawn')
            ->line('They sent their experience and papers for '.($this->profile->category?->name ?? 'Akilil').'. Clients cannot see them until you approve.')
            ->action('Read the application', url("/admin/professional-profiles/{$this->profile->id}"));
    }
}
