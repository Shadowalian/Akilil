<?php

namespace App\Http\Controllers\Api\Community;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\Community\StoreReportRequest;
use App\Models\CommunityComment;
use App\Models\CommunityPost;
use Illuminate\Http\JsonResponse;

class ReportController extends Controller
{
    /**
     * POST /api/community/posts/{id}/report
     * Flags a post for the admin moderation queue. Reporting does not hide
     * the post — a moderator decides that.
     */
    public function store(StoreReportRequest $request, int $id): JsonResponse
    {
        return $this->report($request, CommunityPost::findOrFail($id));
    }

    /** POST /api/community/comments/{id}/report */
    public function comment(StoreReportRequest $request, int $id): JsonResponse
    {
        return $this->report($request, CommunityComment::findOrFail($id));
    }

    private function report(StoreReportRequest $request, CommunityPost|CommunityComment $subject): JsonResponse
    {
        $data = $request->validated();

        $report = $subject->reports()->updateOrCreate(['reporter_id' => $request->user()->id, 'status' => 'pending'], [
            'reason'      => $data['reason'],
            'description' => $data['description'] ?? null,
        ])->fresh();

        return response()->json([
            'id'         => $report->id,
            'post_id'    => $subject instanceof CommunityPost ? $subject->id : $subject->post_id,
            'reason'     => $report->reason,
            'status'     => $report->status,
            'created_at' => optional($report->created_at)?->toIso8601String(),
        ], 201);
    }
}
