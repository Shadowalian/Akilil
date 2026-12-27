<?php

namespace App\Models;

use App\Services\EarningsService;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\DB;

class TherapyGroupMeeting extends Model
{
    protected $fillable = [
        'therapy_group_id', 'title', 'scheduled_at', 'duration_minutes',
        'status', 'room_name', 'started_at', 'ended_at',
        'price_cents', 'currency', 'recipe_id',
    ];

    protected function casts(): array
    {
        return [
            'scheduled_at' => 'datetime',
            'started_at' => 'datetime',
            'ended_at' => 'datetime',
            'duration_minutes' => 'integer',
            'price_cents' => 'integer',
        ];
    }

    public function recipe(): BelongsTo
    {
        return $this->belongsTo(Recipe::class)->withTrashed();
    }

    public function seats(): \Illuminate\Database\Eloquent\Relations\HasMany
    {
        return $this->hasMany(TherapyGroupMeetingSeat::class);
    }

    public function reservedSeats(): \Illuminate\Database\Eloquent\Relations\HasMany
    {
        return $this->seats()->where('status', 'reserved');
    }

    /** The planned end, counted from when it really started. */
    public function plannedEnd(): ?\Carbon\CarbonInterface
    {
        $from = collect([$this->scheduled_at, $this->started_at])->filter()->max();

        return $from?->copy()->addMinutes($this->duration_minutes ?: 60);
    }

    /** Still marked live long after it should be over: the host never closed it. */
    public function isForgotten(): bool
    {
        return $this->status === 'live' && $this->plannedEnd()?->copy()->addHour()->isPast();
    }

    /** Closes the meeting and books every paid seat as income for the host. */
    public function close(): void
    {
        DB::transaction(function () {
            $this->update(['status' => 'ended', 'ended_at' => $this->ended_at ?? now()]);
            foreach ($this->reservedSeats()->where('price_cents', '>', 0)->get() as $seat) {
                app(EarningsService::class)->record($this->group->professional, 'group_seat', $seat->price_cents, $seat, $seat->currency);
            }
        });
    }

    public function group(): BelongsTo
    {
        return $this->belongsTo(TherapyGroup::class, 'therapy_group_id');
    }
}
