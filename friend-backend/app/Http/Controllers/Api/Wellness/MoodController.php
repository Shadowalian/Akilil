<?php

namespace App\Http\Controllers\Api\Wellness;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\Wellness\StoreMoodLogRequest;
use App\Http\Resources\MoodLogResource;
use App\Models\JournalEntry;
use App\Models\MoodLog;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class MoodController extends Controller
{
    /**
     * POST /api/mood-logs
     */
    public function store(StoreMoodLogRequest $request): JsonResponse
    {
        $user = $request->user();
        $log = MoodLog::create(array_merge(
            ['user_id' => $user->id, 'logged_at' => $request->input('logged_at', now())],
            $request->validated()
        ));
        return response()->json((new MoodLogResource($log))->toArray($request), 201);
    }

    public function index(Request $request): JsonResponse
    {
        $page = MoodLog::where('user_id', $request->user()->id)
            ->orderByDesc('logged_at')
            ->cursorPaginate((int) $request->query('per_page', 60));
        return response()->json([
            'data' => MoodLogResource::collection($page->items())->resolve($request),
            'next_cursor' => $page->nextCursor()?->encode(),
        ]);
    }

    /**
     * GET /api/mood-logs/analytics?group_by=day|week|month&days= (or from=&to=)
     * Average mood per day, week or month, on the person's own calendar.
     * Counts the check-ins and the moods given with journal entries.
     */
    public function analytics(Request $request): JsonResponse
    {
        $request->validate([
            'group_by' => ['required', 'in:day,week,month'],
            'days'     => ['nullable', 'integer', 'min:1', 'max:366'],
            'from'     => ['nullable', 'date'],
            'to'       => ['nullable', 'date', 'after_or_equal:from'],
        ]);

        $user = $request->user();
        $zone = $user->calendarZone();
        $groupBy = $request->input('group_by', 'day');
        $to = $request->input('to') ? CarbonImmutable::parse($request->input('to')) : CarbonImmutable::now();
        $from = match (true) {
            (bool) $request->input('from') => CarbonImmutable::parse($request->input('from')),
            (bool) $request->input('days') => $to->setTimezone($zone)->startOfDay()->subDays((int) $request->input('days') - 1)->utc(),
            default => $to->subMonths(3),
        };

        $moods = MoodLog::where('user_id', $user->id)->whereBetween('logged_at', [$from, $to])
            ->get(['mood_score', 'logged_at'])->toBase()->map(fn ($m) => [(int) $m->mood_score, $m->logged_at])
            ->concat(JournalEntry::where('user_id', $user->id)->whereNotNull('mood_score')->whereBetween('created_at', [$from, $to])
                ->get(['mood_score', 'created_at'])->toBase()->map(fn ($m) => [(int) $m->mood_score, $m->created_at]))
            ->map(fn ($m) => [$m[0], CarbonImmutable::parse($m[1])->setTimezone($zone)]);

        $format = ['day' => 'Y-m-d', 'week' => 'o-\\WW', 'month' => 'Y-m'][$groupBy];
        $series = $moods->groupBy(fn ($m) => $m[1]->format($format))->sortKeys()->map(fn ($group, $bucket) => [
            'bucket'    => (string) $bucket,
            'date'      => $group->min(fn ($m) => $m[1]->toDateString()),
            'avg_score' => $avg = round($group->avg(fn ($m) => $m[0]), 2),
            'avg'       => $avg,
            'samples'   => $group->count(),
            'count'     => $group->count(),
        ])->values();

        return response()->json([
            'group_by' => $groupBy,
            'from'     => $from->setTimezone($zone)->toDateString(),
            'to'       => $to->setTimezone($zone)->toDateString(),
            'avg'      => $moods->isEmpty() ? null : round($moods->avg(fn ($m) => $m[0]), 2),
            'streak'   => $this->streak($moods->map(fn ($m) => $m[1]->toDateString())->flip()->all(), CarbonImmutable::now($zone)),
            'series'   => $series,
        ]);
    }

    /** Days in a row with a mood, up to today (or yesterday, if today is still open). */
    private function streak(array $days, CarbonImmutable $day): int
    {
        if (! isset($days[$day->toDateString()])) {
            $day = $day->subDay();
        }
        for ($n = 0; isset($days[$day->toDateString()]); $n++) {
            $day = $day->subDay();
        }

        return $n;
    }
}
