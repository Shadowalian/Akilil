<?php

namespace App\Models;

use Carbon\CarbonImmutable;
use Carbon\CarbonInterface;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Habit extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id', 'title', 'description', 'cadence',
        'days_of_week', 'icon', 'color_token', 'is_archived',
    ];

    protected function casts(): array
    {
        return [
            'days_of_week' => 'array',
            'is_archived'  => 'boolean',
        ];
    }

    public function isDoneOn(CarbonInterface $day): bool
    {
        return $this->logs->contains(fn ($l) => $l->completed && $l->log_date->toDateString() === $day->toDateString());
    }

    /** Days in a row it was done, up to today (or yesterday, while today is still open). */
    public function streak(CarbonImmutable $day): int
    {
        $done = $this->logs->where('completed', true)->keyBy(fn ($l) => $l->log_date->toDateString());
        if (! $done->has($day->toDateString())) {
            $day = $day->subDay();
        }
        for ($n = 0; $done->has($day->toDateString()); $n++) {
            $day = $day->subDay();
        }

        return $n;
    }

    public function user(): BelongsTo       { return $this->belongsTo(User::class); }
    public function logs(): HasMany         { return $this->hasMany(HabitLog::class); }
}