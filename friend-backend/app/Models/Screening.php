<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** One finished anxiety (GAD-7) or depression (PHQ-9) check. Only its owner can read it. */
class Screening extends Model
{
    /** Number of questions in each test; every answer is 0 to 3. */
    public const QUESTIONS = ['gad7' => 7, 'phq9' => 9];

    protected $fillable = ['user_id', 'client_uuid', 'type', 'score', 'answers', 'taken_at'];

    protected function casts(): array
    {
        return [
            'score'    => 'encrypted',
            'answers'  => 'encrypted:array',
            'taken_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo { return $this->belongsTo(User::class); }

    /** minimal | mild | moderate | moderately_severe | severe */
    public function severity(): string
    {
        $score = (int) $this->score;

        return match (true) {
            $score <= 4 => 'minimal',
            $score <= 9 => 'mild',
            $score <= 14 => 'moderate',
            $this->type === 'phq9' && $score <= 19 => 'moderately_severe',
            default => 'severe',
        };
    }
}
