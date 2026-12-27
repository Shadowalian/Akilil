<?php

namespace App\Http\Resources;

use Illuminate\Http\Resources\Json\JsonResource;

class AppointmentResource extends JsonResource
{
    public function toArray($request): array
    {
        return [
            'id'                        => $this->id,
            'user_id'                   => $this->user_id,
            'professional_user_id'      => $this->professional_user_id,
            'professional_profile_id'   => $this->professional_profile_id,
            'scheduled_at'              => optional($this->scheduled_at)?->toIso8601String(),
            'duration_minutes'          => $this->duration_minutes,
            'session_type'              => $this->session_type,
            'kind'                      => $this->kind ?? 'scheduled',
            'care_format'               => $this->care_format ?? 'individual',
            'status'                    => $this->status,
            // A free booking the professional has not answered yet.
            'awaiting_professional'     => $this->resource->awaitsProfessional(),
            'price_cents'               => $this->price_cents,
            'currency'                  => $this->currency,
            'user_timezone'             => $this->user_timezone,
            'professional_timezone'     => $this->professional_timezone,
            'refunded_cents'            => $this->refunded_cents ?? 0,
            'client_note'               => $this->client_note,
            // The apps lock the Join button from this; the server enforces it.
            'join_state'                => $this->resource->joinState(),
            'join_opens_at'             => optional($this->resource->joinWindow()[0] ?? null)?->toIso8601String(),
            'join_closes_at'            => optional($this->resource->joinWindow()[1] ?? null)?->toIso8601String(),
            'dependent' => $this->whenLoaded('dependent', fn () => $this->dependent ? [
                'id'   => $this->dependent->id,
                'name' => $this->dependent->name,
                'age'  => $this->dependent->age(),
            ] : null),
            'participants' => $this->whenLoaded('participants', fn () => $this->participants->map(fn ($p) => [
                'id'     => $p->id,
                'name'   => $p->name,
                'role'   => $p->role,
                'status' => $p->status,
            ])->values()),
            // Cooking sessions: what to buy, and whether the client says they have it.
            'recipe' => $this->whenLoaded('recipe', fn () => $this->recipe ? [
                'id'    => $this->recipe->id,
                'title' => $this->recipe->title,
            ] : null),
            'requires_ingredients'      => (bool) $this->recipe_id,
            'ingredients_confirmed_at'  => optional($this->ingredients_confirmed_at)?->toIso8601String(),
            'confirmed_at'              => optional($this->confirmed_at)?->toIso8601String(),
            'started_at'                => optional($this->started_at)?->toIso8601String(),
            'ended_at'                  => optional($this->ended_at)?->toIso8601String(),
            'cancelled_at'              => optional($this->cancelled_at)?->toIso8601String(),
            'cancellation_reason'       => $this->cancellation_reason,
            'cancelled_by_professional' => $this->cancelled_by !== null && (int) $this->cancelled_by === (int) $this->professional_user_id,
            'client'   => $this->whenLoaded('client',   fn () => $this->client?->only(['id','name','avatar_path'])),
            'professional' => $this->whenLoaded('professional', fn () => $this->professional ? [
                ...$this->professional->only(['id', 'name', 'avatar_path']),
                // Lets the client offer "Book again" straight to their profile.
                'profile_id' => $this->professional_profile_id ?? $this->professional->professionalProfile()->value('id'),
            ] : null),
            'call_session' => $this->whenLoaded('callSession'),
            'review' => $this->whenLoaded('review', fn () => $this->review ? [
                'id'     => $this->review->id,
                'rating' => $this->review->rating,
            ] : null),
            'created_at' => optional($this->created_at)?->toIso8601String(),
        ];
    }
}