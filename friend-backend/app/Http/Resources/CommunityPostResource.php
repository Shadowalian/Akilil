<?php

namespace App\Http\Resources;

use App\Models\User;
use Illuminate\Http\Resources\Json\JsonResource;

class CommunityPostResource extends JsonResource
{
    public function toArray($request): array
    {
        return [
            'id'                => $this->id,
            'channel_id'        => $this->channel_id,
            'content'           => $this->content,
            'media'             => $this->media,
            'client_uuid'       => $this->client_uuid,
            'likes_count'       => (int) ($this->likes_total ?? 0),
            'comments_count'    => (int) ($this->comments_total ?? 0),
            'liked'             => (bool) ($this->liked ?? false),
            'is_mine'           => $this->author_id === $request->user()?->id,
            'moderation_status' => $this->moderation_status,
            // First name only: circles are open to everyone on Akilil.
            'author'            => $this->whenLoaded('author', fn () => self::author($this->author)),
            'created_at'        => optional($this->created_at)?->toIso8601String(),
        ];
    }

    public static function author(?User $author): ?array
    {
        return $author ? ['id' => $author->id, 'name' => strtok(trim((string) $author->name), ' ') ?: 'Member'] : null;
    }
}
