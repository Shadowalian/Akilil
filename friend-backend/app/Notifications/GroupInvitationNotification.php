<?php

namespace App\Notifications;

use App\Models\TherapyGroup;
use App\Notifications\Channels\PushChannel;

/** To a client: the professional they booked asks them into a private group. */
class GroupInvitationNotification extends AkililNotification
{
    public function __construct(public TherapyGroup $group) {}

    public function via($notifiable): array
    {
        return ['database', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return ['type' => 'group_invitation', 'group_id' => $this->group->id];
    }

    /** The lock screen never says what kind of group it is. */
    public function toPush($notifiable): array
    {
        return [
            'title' => __('You have an invitation'),
            'body'  => __('Open Akilil to see it.'),
            'data'  => ['type' => 'group_invitation', 'group_id' => $this->group->id],
        ];
    }
}
