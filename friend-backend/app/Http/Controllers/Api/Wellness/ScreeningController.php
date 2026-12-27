<?php

namespace App\Http\Controllers\Api\Wellness;

use App\Http\Controllers\Controller;
use App\Models\Screening;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/** Anxiety and depression checks: take one any day, keep every result. */
class ScreeningController extends Controller
{
    /** GET /api/screenings — newest first, at most a year of daily checks of both tests. */
    public function index(Request $request): JsonResponse
    {
        $rows = Screening::where('user_id', $request->user()->id)
            ->when($request->query('type'), fn ($q, $type) => $q->where('type', $type))
            ->orderByDesc('taken_at')->orderByDesc('id')
            ->limit(750)->get(['id', 'type', 'score', 'taken_at']);

        return response()->json(['data' => $rows->map(fn ($s) => $this->present($s))]);
    }

    /**
     * POST /api/screenings { type, answers: [0-3, …], taken_at?, client_uuid? }
     * Results from before the server kept them come with a score instead of answers.
     */
    public function store(Request $request): JsonResponse
    {
        $count = Screening::QUESTIONS[$request->input('type')] ?? 0;
        $data = $request->validate([
            'type'        => ['required', Rule::in(array_keys(Screening::QUESTIONS))],
            'answers'     => ['required_without:score', 'array', 'size:'.$count],
            'answers.*'   => ['integer', 'between:0,3'],
            'score'       => ['required_without:answers', 'integer', 'min:0', 'max:'.($count * 3)],
            'taken_at'    => ['nullable', 'date', 'before_or_equal:'.now()->addMinutes(10)->toDateTimeString()],
            'client_uuid' => ['nullable', 'uuid'],
        ]);

        $values = [
            'type'     => $data['type'],
            'answers'  => $data['answers'] ?? null,
            'score'    => (string) (isset($data['answers']) ? array_sum($data['answers']) : $data['score']),
            'taken_at' => $data['taken_at'] ?? now(),
        ];
        $mine = $request->user()->id;
        // A retry after a lost connection returns the first copy.
        $screening = isset($data['client_uuid'])
            ? Screening::firstOrCreate(['user_id' => $mine, 'client_uuid' => $data['client_uuid']], $values)
            : Screening::create(['user_id' => $mine] + $values);

        return response()->json($this->present($screening), 201);
    }

    public function destroy(Request $request, int $id): JsonResponse
    {
        Screening::where('user_id', $request->user()->id)->findOrFail($id)->delete();

        return response()->json(['message' => 'Result removed.']);
    }

    private function present(Screening $s): array
    {
        return [
            'id'       => $s->id,
            'type'     => $s->type,
            'score'    => (int) $s->score,
            'max'      => Screening::QUESTIONS[$s->type] * 3,
            'severity' => $s->severity(),
            'taken_at' => $s->taken_at->toIso8601String(),
        ];
    }
}
