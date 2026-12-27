<?php

namespace App\Support;

use App\Models\Appointment;
use Carbon\CarbonInterface;

/**
 * Writes a session time on the reader's own clock, always with the offset
 * spelled out, so an email can never be read as the wrong hour.
 */
class SessionTime
{
    public static function for(Appointment $appointment, ?object $reader = null): string
    {
        if (! $appointment->scheduled_at) {
            return 'soon';
        }
        $readerId = $reader->id ?? null;
        $zone = match (true) {
            $readerId !== null && (int) $readerId === (int) $appointment->professional_user_id => $appointment->professional_timezone,
            $readerId !== null && (int) $readerId === (int) $appointment->user_id => $appointment->user_timezone,
            default => $reader->timezone ?? $appointment->user_timezone,
        };

        return self::format($appointment->scheduled_at, $zone);
    }

    /** For a push: "Thu 17 Dec, 3:00 PM", in the language of that phone. */
    public static function short(Appointment $appointment, ?string $zone): string
    {
        $zone = ! $zone || $zone === 'UTC' ? (string) config('akilil.default_timezone') : $zone;

        return $appointment->scheduled_at->copy()->setTimezone($zone)
            ->locale(app()->getLocale())->translatedFormat('D j M, g:i A');
    }

    /** "Thursday 17 December 2026, 3:00 PM (GMT+03:00)" */
    public static function format(CarbonInterface $at, ?string $zone): string
    {
        // 'UTC' is the column default, meaning "never told us": assume Ethiopia.
        if (! $zone || $zone === 'UTC') {
            $zone = (string) config('akilil.default_timezone');
        }
        try {
            $local = $at->copy()->setTimezone($zone);
        } catch (\Throwable) {
            $local = $at->copy()->setTimezone((string) config('akilil.default_timezone'));
        }

        return $local->format('l j F Y, g:i A').' (GMT'.$local->format('P').')';
    }
}
