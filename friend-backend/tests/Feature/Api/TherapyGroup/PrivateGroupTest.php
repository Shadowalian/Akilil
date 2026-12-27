<?php

namespace Tests\Feature\Api\TherapyGroup;

use App\Models\Appointment;
use App\Models\Earning;
use App\Models\TherapyGroupMeeting;
use App\Models\User;
use App\Notifications\GroupInvitationNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\Support\BuildsWorld;
use Tests\TestCase;

/** A therapy group is private: people come in by invitation, unless the host opens it. */
class PrivateGroupTest extends TestCase
{
    use BuildsWorld, RefreshDatabase;

    private User $host;
    private User $client;
    private User $stranger;
    private int $group;

    protected function setUp(): void
    {
        parent::setUp();
        $this->host = $this->pro('psychiatry');
        [$this->client, $this->stranger] = [$this->adult(), $this->adult()];
        Appointment::factory()->create(['user_id' => $this->client->id, 'professional_user_id' => $this->host->id]);
        $this->group = $this->actingAs($this->host)->postJson('/api/therapy-groups', ['title' => 'Grief circle'])
            ->assertCreated()->assertJsonPath('group.is_open', false)->json('group.id');
    }

    private function sees(User $who): bool
    {
        return in_array($this->group, $this->actingAs($who)->getJson('/api/therapy-groups?discover=true')->assertOk()->json('data.*.id'), true);
    }

    public function test_nobody_finds_or_joins_a_private_group_uninvited(): void
    {
        $this->assertFalse($this->sees($this->client));
        $this->actingAs($this->client)->getJson("/api/therapy-groups/{$this->group}")->assertForbidden();
        $this->actingAs($this->client)->getJson("/api/therapy-groups/{$this->group}/meetings")->assertForbidden();
        $this->actingAs($this->client)->postJson("/api/therapy-groups/{$this->group}/join")->assertStatus(422);
    }

    public function test_the_host_invites_a_client_who_decides(): void
    {
        Notification::fake();
        $this->actingAs($this->host)->getJson("/api/therapy-groups/{$this->group}/members")
            ->assertOk()->assertJsonPath('can_invite.0.user_id', $this->client->id)->assertJsonCount(1, 'can_invite');
        foreach ([1, 2] as $ignored) {
            $this->actingAs($this->host)->postJson("/api/therapy-groups/{$this->group}/members", ['user_id' => $this->client->id])
                ->assertOk()->assertJsonPath('data.0.status', 'invited')->assertJsonCount(0, 'can_invite');
        }
        Notification::assertSentToTimes($this->client, GroupInvitationNotification::class, 1);

        $this->assertTrue($this->sees($this->client));
        $this->assertFalse($this->sees($this->stranger));
        $this->actingAs($this->client)->postJson("/api/therapy-groups/{$this->group}/join")->assertOk()->assertJsonPath('group.is_member', true);
        $this->assertTrue($this->sees($this->client));

        $this->actingAs($this->host)->deleteJson("/api/therapy-groups/{$this->group}/members/{$this->client->id}")->assertOk()->assertJsonCount(0, 'data');
        $this->assertFalse($this->sees($this->client));
    }

    public function test_only_the_host_manages_members_and_only_their_own_clients(): void
    {
        $this->actingAs($this->host)->postJson("/api/therapy-groups/{$this->group}/members", ['user_id' => $this->stranger->id])->assertForbidden();
        $this->actingAs($this->client)->getJson("/api/therapy-groups/{$this->group}/members")->assertForbidden();
        $this->actingAs($this->pro('psychiatry'))->getJson("/api/therapy-groups/{$this->group}/members")->assertForbidden();
    }

    public function test_a_host_can_open_the_group_to_everyone(): void
    {
        $this->actingAs($this->host)->putJson("/api/therapy-groups/{$this->group}", ['is_open' => true])->assertOk();
        $this->assertTrue($this->sees($this->stranger));
        $this->actingAs($this->stranger)->postJson("/api/therapy-groups/{$this->group}/join")->assertOk();
    }

    public function test_a_call_nobody_closed_ends_by_itself_and_still_pays_the_host(): void
    {
        $id = $this->actingAs($this->host)->postJson("/api/therapy-groups/{$this->group}/meetings", [
            'scheduled_at' => now()->addMinutes(5)->toIso8601String(), 'duration_minutes' => 60, 'price_cents' => 2000,
        ])->assertCreated()->json('meeting.id');
        $this->actingAs($this->host)->postJson("/api/therapy-group-meetings/{$id}/start")->assertOk();
        TherapyGroupMeeting::find($id)->seats()->create(['user_id' => $this->client->id, 'status' => 'reserved', 'price_cents' => 2000, 'currency' => 'USD']);

        $this->travel(90)->minutes();
        $this->artisan('schedule:test', ['--name' => 'close-forgotten-calls']);
        $this->actingAs($this->host)->getJson("/api/therapy-group-meetings/{$id}")->assertJsonPath('meeting.status', 'live');

        $this->travel(40)->minutes();
        $this->artisan('schedule:test', ['--name' => 'close-forgotten-calls']);
        $this->actingAs($this->host)->getJson("/api/therapy-group-meetings/{$id}")->assertJsonPath('meeting.status', 'ended');
        $this->assertSame(1, Earning::where('professional_user_id', $this->host->id)->count());
        // Pressing End afterwards changes nothing and pays nothing twice.
        $this->actingAs($this->host)->postJson("/api/therapy-group-meetings/{$id}/end")->assertOk();
        $this->assertSame(1, Earning::where('professional_user_id', $this->host->id)->count());
    }
}
