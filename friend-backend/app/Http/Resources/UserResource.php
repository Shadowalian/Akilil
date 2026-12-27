<?php

namespace App\Http\Resources;

use Illuminate\Http\Resources\Json\JsonResource;

class UserResource extends JsonResource
{
    public function toArray($request): array
    {
        return [
            'id'              => $this->id,
            'name'            => $this->name,
            'email'           => $this->email,
            'role'            => $this->role,
            'locale'          => $this->locale,
            'timezone'        => $this->timezone,
            'avatar_url'      => $this->avatar_path,
            'gender'          => $this->gender,
            'date_of_birth'   => optional($this->date_of_birth)?->toDateString(),
            'age'             => $this->age(),
            'is_minor'        => $this->isMinor(),
            'needs_date_of_birth' => $this->date_of_birth === null,
            'seeking_care_for' => $this->seeking_care_for ?? 'self',
            'phone'           => $this->phone,
            'guardian_user_id' => $this->guardian_user_id,
            'email_verified_at' => optional($this->email_verified_at)?->toIso8601String(),
            'two_factor_enabled' => (bool) $this->totp_enabled,
            // Apps from before December 2026 wait for this one before letting people in.
            'totp_confirmed_at' => optional($this->totp_confirmed_at)?->toIso8601String(),
            'has_recovery_codes' => ! empty($this->totp_recovery_codes),
            'is_professional'    => $this->role === 'professional',
            // pending (nothing sent yet) | in_review | approved | rejected | revoked
            'professional_status' => $this->role === 'professional' ? $this->professionalProfile?->verification_status : null,
            'is_admin'           => method_exists($this->resource, 'hasAnyRole') && $this->hasAnyRole(['admin', 'support', 'moderator']),
            'created_at'         => optional($this->created_at)?->toIso8601String(),
        ];
    }
}