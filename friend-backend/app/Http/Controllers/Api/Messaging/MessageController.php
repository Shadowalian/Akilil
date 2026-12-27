<?php

namespace App\Http\Controllers\Api\Messaging;

use App\Events\MessageSent;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\Messaging\SendMessageRequest;
use App\Http\Resources\MessageResource;
use App\Models\Conversation;
use App\Models\ConversationParticipant;
use App\Models\Message;
use App\Models\User;
use App\Notifications\NewMessageNotification;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class MessageController extends Controller
{
    /**
     * GET /api/conversations/{id}/messages
     * Cursor pagination by id descending. Mark the user's read pointer
     * to last_message_at on the way out.
     */
    public function index(Request $request, int $conversationId): JsonResponse
    {
        $user = $request->user();
        $conv = Conversation::findOrFail($conversationId);
        abort_unless($conv->participants->contains('user_id', $user->id), 403, 'Not a participant.');

        $after = (int) $request->query('after', 0);
        $page = Message::with('sender')
            ->where('conversation_id', $conv->id)
            // An open chat asks only for what is new since the last message it has.
            ->when($after > 0, fn ($q) => $q->where('id', '>', $after))
            ->whereNull('parent_message_id')   // top-level only; replies fetched separately if needed
            ->orderByDesc('id')
            ->cursorPaginate(max(1, min(100, (int) $request->query('per_page', 50))));

        // mark as read up to latest
        // A new conversation has no messages yet.
        $latestId = ($page->items()[0] ?? null)?->id;
        if ($latestId) {
            $p = ConversationParticipant::where('conversation_id', $conv->id)->where('user_id', $user->id)->first();
            if ($p && $latestId > (int) $p->last_read_message_id) {
                $p->update(['last_read_message_id' => $latestId, 'last_read_at' => now()]);
            }
        }

        return response()->json([
            'data' => MessageResource::collection($page->items())->resolve($request),
            'next_cursor' => $page->nextCursor()?->encode(),
        ]);
    }

    /**
     * POST /api/conversations/{id}/messages
     * Body (multipart):
     *   - message_type: text|voice|image
     *   - content: text body (when message_type=text)
     *   - file: voice or image (when message_type != text)
     *   - parent_message_id: optional (thread reply)
     *   - client_uuid: optional, for offline de-dup
     */
    public function store(SendMessageRequest $request, int $conversationId): JsonResponse
    {
        $user = $request->user();
        $conv = Conversation::findOrFail($conversationId);
        abort_unless($conv->participants->contains('user_id', $user->id), 403, 'Not a participant.');

        // Sent again after a lost answer: it is already here.
        if ($uuid = $request->input('client_uuid')) {
            $already = Message::with('sender')->where('client_uuid', $uuid)
                ->where('conversation_id', $conv->id)->where('sender_id', $user->id)->first();
            if ($already) {
                return response()->json((new MessageResource($already))->toArray($request));
            }
        }

        $message = DB::transaction(function () use ($request, $conv, $user) {
            $type = $request->input('message_type', 'text');
            $data = [
                'conversation_id' => $conv->id,
                'sender_id'       => $user->id,
                'parent_message_id' => $request->input('parent_message_id'),
                'client_uuid'     => $request->input('client_uuid'),
                'message_type'    => $type,
            ];
            if ($type === 'text') {
                $data['content_encrypted'] = $request->input('content');
            } else {
                $file = $request->file('file');
                $path = $file->store("messages/{$conv->id}", ['disk' => config('filesystems.private_disk', 'local')]);
                $data['media_path']  = $path;
                $data['media_size_bytes'] = $file->getSize();
                if ($type === 'voice') {
                    $data['media_duration_seconds'] = $request->input('duration_seconds');
                }
                $data['content_encrypted'] = $request->input('caption');   // optional caption
            }
            $msg = Message::create($data);
            $conv->update([
                'last_message_id'  => $msg->id,
                'last_message_at'  => $msg->created_at,
            ]);
            return $msg;
        });

        broadcast(new MessageSent($message));
        $this->tellTheOthers($message, $conv);

        return response()->json((new MessageResource($message->load('sender')))->toArray($request), 201);
    }

    /** In-app notice and push for everyone else who has not muted the chat. */
    private function tellTheOthers(Message $message, Conversation $conv): void
    {
        $ids = $conv->participants
            ->where('user_id', '!=', $message->sender_id)
            ->where('is_muted', false)
            ->pluck('user_id');

        foreach (User::whereIn('id', $ids)->get() as $person) {
            // One unread notice per conversation, however many messages arrive.
            $person->notifications()->whereNull('read_at')
                ->where('type', NewMessageNotification::class)
                ->where('data->conversation_id', $conv->id)
                ->delete();
            $person->notify(new NewMessageNotification($message, $conv));
        }
    }
}