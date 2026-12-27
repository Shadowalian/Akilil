<?php

namespace App\Services;

/**
 * Translates between "9 to 6, with a break at 1" and the bookable windows
 * (availability_slot_rules) the slot finder works with. Times are "HH:MM",
 * which sorts correctly as text.
 */
class WeeklySchedule
{
    /**
     * @param  array<int, array{day:int, start:string, end:string}>  $hours
     * @param  array<int, array{start:string, end:string}>  $breaks
     * @return array<int, array{weekday:int, start_time:string, end_time:string}>
     */
    public static function toWindows(array $hours, array $breaks): array
    {
        $breaks = self::merge($breaks);
        $windows = [];
        foreach ($hours as $h) {
            $from = $h['start'];
            foreach ($breaks as $b) {
                if ($b['end'] <= $from || $b['start'] >= $h['end']) {
                    continue;
                }
                if ($b['start'] > $from) {
                    $windows[] = ['weekday' => (int) $h['day'], 'start_time' => $from, 'end_time' => $b['start']];
                }
                $from = $b['end'];
            }
            if ($from < $h['end']) {
                $windows[] = ['weekday' => (int) $h['day'], 'start_time' => $from, 'end_time' => $h['end']];
            }
        }

        return $windows;
    }

    /**
     * @param  iterable<\App\Models\AvailabilitySlotRule>  $rules
     * @return array{hours: array<int, array{day:int, start:string, end:string}>, breaks: array<int, array{start:string, end:string}>}
     */
    public static function fromRules(iterable $rules): array
    {
        $hours = $breaks = [];
        foreach (collect($rules)->groupBy('weekday')->sortKeys() as $day => $ofDay) {
            $open = self::merge($ofDay->map(fn ($r) => [
                'start' => substr((string) $r->start_time, 0, 5),
                'end'   => substr((string) $r->end_time, 0, 5),
            ])->all());
            $hours[] = ['day' => (int) $day, 'start' => $open[0]['start'], 'end' => $open[count($open) - 1]['end']];
            for ($i = 1; $i < count($open); $i++) {
                $breaks[] = ['start' => $open[$i - 1]['end'], 'end' => $open[$i]['start']];
            }
        }

        return ['hours' => $hours, 'breaks' => self::merge($breaks)];
    }

    /** Sorted, with overlapping and touching ranges joined. */
    private static function merge(array $ranges): array
    {
        usort($ranges, fn ($a, $b) => $a['start'] <=> $b['start']);
        $out = [];
        foreach ($ranges as $r) {
            $last = count($out) - 1;
            if ($last >= 0 && $r['start'] <= $out[$last]['end']) {
                $out[$last]['end'] = max($out[$last]['end'], $r['end']);
            } else {
                $out[] = ['start' => $r['start'], 'end' => $r['end']];
            }
        }

        return $out;
    }
}
