<?php

namespace App\Http\Controllers\Api\Community;

use App\Http\Controllers\Controller;
use App\Http\Resources\CommunityPostResource;
use App\Jobs\ProcessContentForCrisisFlagsJob;
use App\Models\CommunityComment;
use App\Models\CommunityPost;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Answers under a circle post. */
class CommentController extends Controller
{
    /** GET /api/community/posts/{id}/comments — oldest first, like a conversation. */
    public function index(Request $request, int $id): JsonResponse
    {
        $post = $this->visiblePost($id);
        $page = $post->comments()->where('moderation_status', 'visible')->with('author:id,name')
            ->orderBy('id')->paginate((int) $request->query('per_page', 50));

        return response()->json([
            'data' => collect($page->items())->map(fn ($c) => $this->present($c, $request)),
            'meta' => ['current_page' => $page->currentPage(), 'last_page' => $page->lastPage(), 'total' => $page->total()],
        ]);
    }

    /** POST /api/community/posts/{id}/comments { content } */
    public function store(Request $request, int $id): JsonResponse
    {
        $data = $request->validate(['content' => ['required', 'string', 'max:2000']]);
        $post = $this->visiblePost($id);
        $post->channel->joinMember($request->user()->id);
        $comment = $post->comments()->create(['author_id' => $request->user()->id, 'content' => $data['content']]);
        ProcessContentForCrisisFlagsJob::dispatch('community_comment', $comment->id, $comment->content, $request->user()->id);

        return response()->json($this->present($comment->load('author:id,name'), $request), 201);
    }

    /** DELETE /api/community/comments/{id} — your own. */
    public function destroy(Request $request, int $id): JsonResponse
    {
        CommunityComment::where('author_id', $request->user()->id)->findOrFail($id)->delete();

        return response()->json(['message' => 'Comment deleted.']);
    }

    private function visiblePost(int $id): CommunityPost
    {
        return CommunityPost::where('moderation_status', 'visible')
            ->whereHas('channel', fn ($q) => $q->where('is_archived', false))->findOrFail($id);
    }

    private function present(CommunityComment $c, Request $request): array
    {
        return [
            'id'         => $c->id,
            'post_id'    => $c->post_id,
            'content'    => $c->content,
            'author'     => CommunityPostResource::author($c->author),
            'is_mine'    => $c->author_id === $request->user()->id,
            'created_at' => $c->created_at?->toIso8601String(),
        ];
    }
}
