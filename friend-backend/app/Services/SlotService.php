<?php

namespace App\Services;

use App\Models\Appointment;
use App\Models\AvailabilityBlock;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;

/**
 * SlotService — turns a professional's recurring rules + one-off blocks
 * + existing bookings into the concrete list of bookable slot starts.
 *
 * Timezone model:
 *   - Each rule has its own timezone (rule.timezone); wall times are on the
 *     calendar date the client selected, interpreted in that rule timezone.
 *   - appointments.scheduled_at is UTC at rest
 *   - start_local is returned in the requesting user's timezone
 */
class SlotService
{
    /**
     * @return array<int, array{start_at:string, start_local:string, duration_minutes:int, timezone:string}>
     */
    public function forDay(User $professional, CarbonImmutable $dayInUserTz, string $userTimezone, ?int $durationOverride = null): array
    {
        return $this->forDays($professional, $dayInUserTz, 1, $userTimezone, $durationOverride)[$dayInUserTz->toDateString()];
    }

    /**
     * The free times of several days in a row, read from the database once.
     * Stops looking after $enough times; the days after that are left out.
     *
     * @return array<string, array<int, array>> date => slots
     */
    public function forDays(User $professional, CarbonImmutable $firstDay, int $days, string $userTimezone, ?int $durationOverride = null, int $enough = PHP_INT_MAX): array
    {
        $from = $firstDay->utc()->subDays(2);
        $to = $firstDay->utc()->addDays($days + 2);
        $rules = $professional->availabilitySlotRules()->where('is_active', true)->get();
        $blocks = $booked = collect();
        if ($rules->isNotEmpty()) {
            $blocks = AvailabilityBlock::where('user_id', $professional->id)
                ->where('start_at', '<', $to)->where('end_at', '>', $from)
                ->get(['start_at', 'end_at']);
            $booked = Appointment::where('professional_user_id', $professional->id)
                ->whereIn('status', ['pending', 'confirmed', 'in_progress'])
                ->whereBetween('scheduled_at', [$from, $to])
                ->get(['scheduled_at', 'duration_minutes']);
        }

        $found = [];
        $total = 0;
        for ($i = 0; $i < $days && $total < $enough; $i++) {
            $day = $firstDay->addDays($i);
            $slots = $this->day($rules, $blocks, $booked, $day, $userTimezone, $durationOverride);
            $found[$day->toDateString()] = $slots;
            $total += count($slots);
        }

        return $found;
    }

    private function day(Collection $allRules, Collection $blocks, Collection $existing, CarbonImmutable $dayInUserTz, string $userTimezone, ?int $durationOverride): array
    {
        // Weekday of the calendar day the client picked (1=Mon … 7=Sun).
        $weekday = (int) $dayInUserTz->isoFormat('E');
        $dateStr = $dayInUserTz->toDateString();

        $date = fn ($value) => $value === null ? null : substr((string) $value, 0, 10);
        $rules = $allRules->filter(fn ($rule) => (int) $rule->weekday === $weekday
            && ($date($rule->effective_from) ?? $dateStr) <= $dateStr
            && ($date($rule->effective_until) ?? $dateStr) >= $dateStr);

        if ($rules->isEmpty()) {
            return [];
        }

        $now = CarbonImmutable::now('UTC');
        $candidates = [];
        foreach ($rules as $rule) {
            $duration = $durationOverride ?: ($rule->slot_duration_minutes ?: 45);
            $buffer   = $rule->buffer_minutes ?: 0;
            $ruleTz   = $rule->timezone ?: 'UTC';

            $startHm = substr((string) $rule->start_time, 0, 5);
            $endHm   = substr((string) $rule->end_time, 0, 5);

            try {
                $cursor = CarbonImmutable::createFromFormat('Y-m-d H:i', "$dateStr $startHm", $ruleTz);
                $end    = CarbonImmutable::createFromFormat('Y-m-d H:i', "$dateStr $endHm", $ruleTz);
            } catch (\Throwable) {
                continue;
            }

            if ($end->lte($cursor)) {
                continue;
            }

            foreach ($this->starts($cursor, $end->subMinutes($duration), $now) as $slotStart) {
                $slotStartUtc = $slotStart->setTimezone('UTC');
                $candidates[] = [
                    'utc_start' => $slotStartUtc,
                    'utc_end'   => $slotStartUtc->addMinutes($duration),
                    'duration'  => $duration,
                    'buffer'    => $buffer,
                ];
            }
        }

        if ($candidates === []) {
            return [];
        }

        // Subtract one-off blocks and bookings.
        $candidates = array_values(array_filter($candidates, function ($c) use ($blocks) {
            foreach ($blocks as $b) {
                if ($c['utc_start']->lt($b->end_at) && $c['utc_end']->gt($b->start_at)) {
                    return false;
                }
            }
            return true;
        }));

        $candidates = array_values(array_filter($candidates, function ($c) use ($existing) {
            foreach ($existing as $a) {
                $aStart = CarbonImmutable::parse($a->scheduled_at)->utc();
                $aEnd   = $aStart->addMinutes((int) $a->duration_minutes);
                if ($c['utc_start']->lt($aEnd->addMinutes($c['buffer'])) && $c['utc_end']->gt($aStart->subMinutes($c['buffer']))) {
                    return false;
                }
            }
            return true;
        }));

        usort($candidates, fn ($a, $b) => $a['utc_start'] <=> $b['utc_start']);

        // Deduplicate identical starts (stacked duplicate rules).
        $seen = [];
        $unique = [];
        foreach ($candidates as $c) {
            $key = $c['utc_start']->toIso8601String().'|'.$c['duration'];
            if (isset($seen[$key])) {
                continue;
            }
            $seen[$key] = true;
            $unique[] = $c;
        }

        $userTz = $userTimezone ?: 'UTC';
        return array_map(function ($c) use ($userTz) {
            $local = $c['utc_start']->setTimezone($userTz);
            return [
                'start_at'         => $c['utc_start']->toIso8601String(),
                'start_local'      => $local->toIso8601String(),
                'timezone'         => $userTz,
                'duration_minutes' => $c['duration'],
            ];
        }, $unique);
    }

    public function isSlotBookable(User $professional, CarbonImmutable $startUtc, int $durationMinutes): bool
    {
        $endUtc = $startUtc->addMinutes($durationMinutes);

        $rules = $professional->availabilitySlotRules()
            ->where('is_active', true)
            ->get();
        if ($rules->isEmpty()) {
            return false;
        }

        $timeOk = false;
        $buffer = PHP_INT_MAX;
        foreach ($rules as $rule) {
            $ruleTz = $rule->timezone ?: 'UTC';
            $startInRule = $startUtc->setTimezone($ruleTz);
            $weekday = (int) $startInRule->isoFormat('E');
            if ((int) $rule->weekday !== $weekday) {
                continue;
            }

            $dateStr = $startInRule->toDateString();
            $startHm = substr((string) $rule->start_time, 0, 5);
            $endHm   = substr((string) $rule->end_time, 0, 5);

            try {
                $ruleStart = CarbonImmutable::createFromFormat('Y-m-d H:i', "$dateStr $startHm", $ruleTz);
                $ruleEnd   = CarbonImmutable::createFromFormat('Y-m-d H:i', "$dateStr $endHm", $ruleTz);
            } catch (\Throwable) {
                continue;
            }

            $slotEnd = $startInRule->addMinutes($durationMinutes);
            if ($startInRule->gte($ruleStart) && $slotEnd->lte($ruleEnd)) {
                $timeOk = true;
                $buffer = min($buffer, (int) $rule->buffer_minutes);
            }
        }
        if (! $timeOk) {
            return false;
        }

        $overlappingBlock = AvailabilityBlock::where('user_id', $professional->id)
            ->where('start_at', '<', $endUtc)
            ->where('end_at',   '>', $startUtc)
            ->exists();
        if ($overlappingBlock) {
            return false;
        }

        $endExpr = $this->appointmentEndSql();
        $overlappingAppt = Appointment::where('professional_user_id', $professional->id)
            ->whereIn('status', ['pending', 'confirmed', 'in_progress'])
            ->where('scheduled_at', '<', $endUtc->addMinutes($buffer))
            ->whereRaw("$endExpr > ?", [$startUtc->subMinutes($buffer)->toDateTimeString()])
            ->exists();

        return ! $overlappingAppt;
    }

    /**
     * When a session may begin: at opening time, then every full and half
     * hour. If the professional is open right now, also at the next quarter
     * hour, so a client never waits long for someone who is free.
     *
     * @return list<CarbonImmutable>
     */
    private function starts(CarbonImmutable $open, CarbonImmutable $last, CarbonImmutable $now): array
    {
        $next = fn (CarbonImmutable $t, int $every) => $t->startOfHour()->addMinutes(intdiv($t->minute, $every) * $every + $every);
        $starts = [$open];
        for ($t = $next($open, 30); $t->lte($last); $t = $next($t, 30)) {
            $starts[] = $t;
        }
        $soonest = $next($now->setTimezone($open->getTimezone()), 15);
        if ($soonest->gt($open)) {
            $starts[] = $soonest;
        }

        return array_values(array_filter($starts, fn ($t) => $t->gt($now) && $t->lte($last)));
    }

    private function appointmentEndSql(): string
    {
        $driver = Appointment::query()->getConnection()->getDriverName();
        return $driver === 'sqlite'
            ? "datetime(scheduled_at, '+' || duration_minutes || ' minutes')"
            : 'DATE_ADD(scheduled_at, INTERVAL duration_minutes MINUTE)';
    }
}
