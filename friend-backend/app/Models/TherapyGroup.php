<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class TherapyGroup extends Model
{
    use SoftDeletes;

    protected $fillable = [
        'professional_user_id', 'category_id', 'title', 'description', 'max_members', 'min_age',
        'is_open', 'price_cents', 'currency', 'status',
    ];

    protected function casts(): array
    {
        return [
            'max_members' => 'integer',
            'min_age' => 'integer',
            'is_open' => 'boolean',
            'price_cents' => 'integer',
        ];
    }

    public function professional(): BelongsTo
    {
        return $this->belongsTo(User::class, 'professional_user_id');
    }

    public function category(): BelongsTo
    {
        return $this->belongsTo(Category::class);
    }

    public function isCookingClass(): bool
    {
        return $this->category?->slug === config('akilil.cooking.pillar');
    }

    public function members(): HasMany
    {
        return $this->hasMany(TherapyGroupMember::class);
    }

    public function activeMembers(): HasMany
    {
        return $this->hasMany(TherapyGroupMember::class)->where('status', 'active');
    }

    public function meetings(): HasMany
    {
        return $this->hasMany(TherapyGroupMeeting::class);
    }

    /** Asked in by the host, not answered yet. */
    public function isInvited(User $user): bool
    {
        return $this->members()->where('user_id', $user->id)->where('status', 'invited')->exists();
    }

    /** What a client may see: open groups, and private ones they belong to or were invited to. */
    public function scopeVisibleToClient($q, User $user)
    {
        return $q->where('status', 'active')->where(fn ($w) => $w
            ->where('is_open', true)
            ->orWhereHas('members', fn ($m) => $m->where('user_id', $user->id)->whereIn('status', ['active', 'invited'])));
    }

    public function scopeActive($q)
    {
        return $q->where('status', 'active');
    }

    public function scopeOpen($q)
    {
        return $q->where('is_open', true)->where('status', 'active');
    }
}
