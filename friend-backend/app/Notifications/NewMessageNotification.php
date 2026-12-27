<?php

namespace App\Notifications;

use App\Models\Conversation;
use App\Models\Message;
use App\Notifications\Channels\PushChannel;
use App\Notifications\Messages\AkililMail;
use Illuminate\Notifications\Messages\MailMessage;

class NewMessageNotification extends AkililNotification
{
    public function __construct(public Message $message, public Conversation $conversation) {}

    public function via($notifiable): array
    {
        return ['database', PushChannel::class];
    }

    public function toArray($notifiable): array
    {
        return [
            'type'             => 'new_message',
            'conversation_id'  => $this->conversation->id,
            'message_id'       => $this->message->id,
            'sender_id'        => $this->message->sender_id,
            'message_type'     => $this->message->message_type,
            // No preview: message text is encrypted at rest and must not be
            // copied in plain text into the notifications table.
        ];
    }

    public function toPush($notifiable): array
    {
        return [
            'title' => __('New message'),
            'body'  => __('Open Akilil to read it.'),
            'data'  => ['type' => 'new_message', 'conversation_id' => $this->conversation->id],
        ];
    }

    public function toMail($notifiable): MailMessage
    {
        return (new AkililMail($notifiable))
            ->subject('New message on Akilil')
            ->title('You have a new message')
            ->line('It is from '.($this->message->sender?->name ?? 'a friend').'.')
            ->action('Read it', AkililMail::site(($notifiable->role ?? null) === 'professional' ? '/pro/#/messages' : '/#/messages'));
    }
}