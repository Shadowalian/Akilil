<?php

namespace Tests\Feature\Api\Session;

use App\Models\Appointment;
use App\Models\CallSession;
use App\Models\Category;
use App\Models\Earning;
use App\Models\ProfessionalProfile;
use App\Models\User;
use App\Models\Wallet;
use App\Notifications\BookingCancelledNotification;
use App\Services\SessionCloser;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class SessionCloserTest extends TestCase
{
    use RefreshDatabase;

    private User $client;
    private User $pro;
    private ProfessionalProfile $profile;

    protected function setUp(): void
    {
        parent::setUp();
        Notification::fake();
        $this->client = User::factory()->create(['role' => 'user', 'name' => 'Hana Bekele']);
        $this->pro = User::factory()->create(['role' => 'professional']);
        $this->profile = ProfessionalProfile::factory()->approved()->create([
            'user_id' => $this->pro->id, 'category_id' => Category::factory()->create()->id, 'sessions_completed' => 0,
        ]);
    }

    private function booked(array $call = [], int $price = 5000, string $status = 'in_progress', int $hoursAgo = 3): Appointment
    {
        $appt = Appointment::create([
            'user_id' => $this->client->id, 'professional_user_id' => $this->pro->id,
            'professional_profile_id' => $this->profile->id,
            'scheduled_at' => now()->subHours($hoursAgo), 'duration_minutes' => 45, 'session_type' => 'video',
            'status' => $status, 'price_cents' => $price, 'currency' => 'ETB',
            'user_timezone' => 'UTC', 'professional_timezone' => 'UTC',
        ]);
        if ($call) {
            CallSession::create(['appointment_id' => $appt->id, 'provider' => 'jitsi', 'room_name' => 'r'.$appt->id,
                'status' => 'active', 'started_at' => $appt->scheduled_at, ...$call]);
        }

        return $appt;
    }

    public function test_a_session_nobody_ended_is_finished_and_paid_once(): void
    {
        $appt = $this->booked(['host_joined_at' => now(), 'client_joined_at' => now()]);

        $this->assertSame(1, app(SessionCloser::class)->closeForgotten());
        $this->assertSame(0, app(SessionCloser::class)->closeForgotten());

        $this->assertSame('completed', $appt->fresh()->status);
        $this->assertSame(1, Earning::count());
        $this->assertSame(1, $this->profile->fresh()->sessions_completed);

        // Now the client can say how it was; other people only see a first name.
        $token = $this->client->createToken('t')->plainTextToken;
        $this->withToken($token)->postJson("/api/appointments/{$appt->id}/reviews", ['rating' => 5, 'comment' => 'Kind'])->assertCreated();
        $this->withToken($token)->getJson('/api/appointments')->assertJsonPath('data.0.review.rating', 5);
        $this->withToken($token)->getJson("/api/professionals/{$this->profile->id}/reviews")
            ->assertOk()->assertJsonPath('data.0.client', ['name' => 'Hana']);
    }

    public function test_the_client_did_not_come_so_the_session_counts_as_used(): void
    {
        $appt = $this->booked(['host_joined_at' => now()]);
        app(SessionCloser::class)->closeForgotten();

        $this->assertSame('no_show', $appt->fresh()->status);
        $this->assertSame(1, Earning::count());
    }

    public function test_the_professional_did_not_come_so_the_client_is_refunded(): void
    {
        $appt = $this->booked(['client_joined_at' => now()]);
        $never = $this->booked([], 3000, 'confirmed', 6);
        app(SessionCloser::class)->closeForgotten();
        app(SessionCloser::class)->closeForgotten();

        $this->assertSame('cancelled', $appt->fresh()->status);
        $this->assertSame(5000, $appt->fresh()->refunded_cents);
        $this->assertSame('cancelled', $never->fresh()->status);
        $this->assertSame(8000, (int) Wallet::where('user_id', $this->client->id)->value('balance_cents'));
        $this->assertSame(0, Earning::count());
        Notification::assertSentToTimes($this->client, BookingCancelledNotification::class, 2);
    }

    public function test_sessions_still_running_or_waiting_are_left_alone(): void
    {
        $running = $this->booked(['host_joined_at' => now()], hoursAgo: 0);
        $asked = $this->booked([], 0, 'pending', 5);
        app(SessionCloser::class)->closeForgotten();

        $this->assertSame('in_progress', $running->fresh()->status);
        $this->assertSame('pending', $asked->fresh()->status);
    }

    public function test_joining_is_remembered_for_each_side(): void
    {
        $appt = $this->booked([], status: 'confirmed', hoursAgo: 0);
        $this->withToken($this->client->createToken('t')->plainTextToken)->postJson("/api/appointments/{$appt->id}/session/start")->assertOk();

        $call = $appt->callSession()->first();
        $this->assertNotNull($call->client_joined_at);
        $this->assertNull($call->host_joined_at);
    }

    public function test_a_walk_in_nobody_answered_does_not_block_the_next_one(): void
    {
        $this->profile->update(['offers_free_listening' => true, 'is_accepting_clients' => true]);
        $token = $this->client->createToken('t')->plainTextToken;
        $ask = fn () => $this->withToken($token)->postJson('/api/appointments/listening-request', ['professional_user_id' => $this->pro->id]);

        $id = $ask()->assertCreated()->json('appointment.id');
        $this->travel(5)->minutes();
        $ask()->assertStatus(422);
        $this->travel(2)->hours();
        $ask()->assertCreated();

        $this->app['auth']->forgetGuards();
        $this->withToken($this->pro->createToken('t')->plainTextToken)->postJson("/api/appointments/$id/accept")->assertStatus(422);
    }
}
