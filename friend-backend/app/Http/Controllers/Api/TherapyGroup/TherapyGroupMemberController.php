<?php

namespace App\Http\Controllers\Api\TherapyGroup;

use App\Http\Controllers\Controller;
use App\Http\Resources\TherapyGroupResource;
use App\Models\Appointment;
use App\Models\TherapyGroup;
use App\Models\TherapyGroupMember;
use App\Models\User;
use App\Notifications\GroupInvitationNotification;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class TherapyGroupMemberController extends Controller
{
    /**
     * GET /api/therapy-groups/{id}/members — host only: who is in, who was
     * invited, and which of their clients could still be invited.
     */
    public function index(Request $request, int $id): JsonResponse
    {
        $group = $this->hosted($request, $id);
        $members = $group->members()->with('user:id,name')->whereIn('status', ['active', 'invited'])->orderBy('id')->get();
        $clients = User::whereIn('id', $this->clientIds($request->user()))
            ->whereNotIn('id', $members->pluck('user_id'))
            ->orderBy('name')->get(['id', 'name']);

        return response()->json([
            'data' => $members->map(fn ($m) => ['user_id' => $m->user_id, 'name' => $m->user?->name, 'status' => $m->status])->values(),
            'can_invite' => $clients->map(fn ($c) => ['user_id' => $c->id, 'name' => $c->name])->values(),
        ]);
    }

    /** POST /api/therapy-groups/{id}/members { user_id } — ask one of your clients in. They decide. */
    public function invite(Request $request, int $id): JsonResponse
    {
        $group = $this->hosted($request, $id);
        abort_unless($group->status === 'active', 422, 'Group is archived.');
        $data = $request->validate(['user_id' => ['required', 'integer']]);
        abort_unless($this->clientIds($request->user())->contains((int) $data['user_id']), 403, 'You can invite people who have booked with you.');

        $member = TherapyGroupMember::firstOrNew(['therapy_group_id' => $group->id, 'user_id' => $data['user_id']]);
        if (! in_array($member->status, ['active', 'invited'], true) || ! $member->exists) {
            $member->fill(['status' => 'invited', 'joined_at' => now()])->save();
            User::find($data['user_id'])?->notify(new GroupInvitationNotification($group));
        }

        return $this->index($request, $id);
    }

    /** DELETE /api/therapy-groups/{id}/members/{userId} — host takes someone out. */
    public function remove(Request $request, int $id, int $userId): JsonResponse
    {
        $group = $this->hosted($request, $id);
        $group->members()->where('user_id', $userId)->update(['status' => 'left']);

        return $this->index($request, $id);
    }

    private function hosted(Request $request, int $id): TherapyGroup
    {
        $group = TherapyGroup::findOrFail($id);
        abort_unless((int) $request->user()->id === (int) $group->professional_user_id, 403, 'Only the host can do this.');

        return $group;
    }

    /** Everyone who has booked with this professional. @return \Illuminate\Support\Collection<int,int> */
    private function clientIds(User $host): \Illuminate\Support\Collection
    {
        return Appointment::where('professional_user_id', $host->id)->distinct()->pluck('user_id')->map(fn ($v) => (int) $v);
    }

    /**
     * POST /api/therapy-groups/{id}/join
     */
    public function join(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        abort_unless($user->role === 'user', 403, 'Only clients can join groups.');

        $group = TherapyGroup::withCount('activeMembers')->findOrFail($id);
        // Groups are age-banded: adults-only unless the host set a teen group.
        \App\Support\AgeGate::requireMinAge($user, (int) $group->min_age, 'join this group');
        abort_unless($group->status === 'active' && ($group->is_open || $group->isInvited($user)), 422, 'This group is not open for joining.');
        abort_unless(
            $group->active_members_count < $group->max_members,
            422,
            'This group is full.'
        );

        $member = TherapyGroupMember::firstOrNew([
            'therapy_group_id' => $group->id,
            'user_id' => $user->id,
        ]);
        if ($member->exists && $member->status === 'active') {
            throw ValidationException::withMessages([
                'group' => ['You are already a member of this group.'],
            ]);
        }
        $member->status = 'active';
        $member->joined_at = now();
        $member->save();

        $group->load(['professional', 'category'])->loadCount('activeMembers');
        $group->is_member = true;

        return response()->json([
            'message' => 'Joined group.',
            'group' => (new TherapyGroupResource($group))->toArray($request),
        ]);
    }

    /**
     * POST /api/therapy-groups/{id}/leave
     */
    public function leave(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $group = TherapyGroup::findOrFail($id);
        $member = TherapyGroupMember::where('therapy_group_id', $group->id)
            ->where('user_id', $user->id)
            ->whereIn('status', ['active', 'invited'])
            ->first();
        abort_unless($member, 422, 'You are not an active member.');

        $member->update(['status' => 'left']);

        return response()->json(['message' => 'Left group.']);
    }
}
